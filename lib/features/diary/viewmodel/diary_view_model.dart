import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;

import '../../../services/notification_service.dart';
import '../../../services/storage_service.dart';
import '../../settings/data/settings_repository.dart';
import '../data/day_data_repository.dart';
import '../data/diary_repository.dart';
import '../data/mood_repository.dart';
import '../model/day_data.dart';
import '../model/diary_day.dart';
import '../model/diary_entry.dart';
import '../model/diary_entry_edit.dart';
import '../model/diary_streak.dart';
import '../model/mood.dart';
import '../model/mood_catalog.dart';
import 'diary_state.dart';

class DiaryViewModel extends ChangeNotifier {
  DiaryViewModel(
    this._diaryRepository,
    this._settingsRepository,
    this._dayDataRepository,
    this._moodRepository,
    this._notifications,
    this._storage,
  );

  final DiaryRepository _diaryRepository;
  final SettingsRepository _settingsRepository;
  final DayDataRepository _dayDataRepository;
  final MoodRepository _moodRepository;
  final NotificationService _notifications;
  final StorageService _storage;

  Future<void> _pendingOperation = Future.value();
  bool _disposed = false;
  DiaryState _state = const DiaryState();

  DiaryState get state => _state;
  List<DiaryEntry> get entries => state.entries;
  List<Mood> get availableMoods => state.availableMoods;
  int get currentStreak => state.streak.current;
  int get maxStreak => state.streak.longest;

  int? getDailyAverageRating(DateTime day) =>
      state.dailyRatings[diaryDayKey(day)];
  List<Mood> getMoodsForDay(DateTime day) =>
      state.dailyMoods[diaryDayKey(day)] ?? const [];

  Future<void> load() => _runInOrder(() async {
    _publish(state.copyWith(status: DiaryStatus.loading));
    try {
      final entries = await _diaryRepository.load();
      final days = await _dayDataRepository.getAll();
      final storedMoods = await _moodRepository.load();
      final catalog = MoodCatalog(storedMoods)
        ..includeLegacyMoods(entries, days.values);
      final moods = catalog.moods;
      if (moods.length != storedMoods.length) await _moodRepository.save(moods);

      final streak = DiaryStreak.calculate(entries, DateTime.now());
      _publish(
        state.copyWith(
          status: DiaryStatus.success,
          entries: entries.map(catalog.resolveEntry).toList(),
          availableMoods: moods,
          dailyRatings: {
            for (final day in days.entries)
              if (day.value.rating case final int rating) day.key: rating,
          },
          dailyMoods: {
            for (final day in days.entries)
              day.key: catalog.resolve(day.value.moods),
          },
          streak: streak,
        ),
      );
    } catch (error) {
      _publish(
        state.copyWith(
          status: DiaryStatus.error,
          errorMessage: error.toString(),
        ),
      );
      return;
    }

    await _updateReminders(reschedule: true);
  });

  Future<void> upsertEntry(DiaryEntry entry) => _runInOrder(() async {
    final editedEntry = MoodCatalog(availableMoods).resolveEntry(entry);
    final index = entries.indexWhere((item) => item.path == entry.path);
    final previousDate = index == -1 ? entry.date : entries[index].date;
    final updatedEntries = entries.toList();
    if (index == -1) {
      updatedEntries.add(editedEntry);
    } else {
      updatedEntries[index] = editedEntry.copyWith(id: entries[index].id);
    }

    await _saveEntries(updatedEntries);
    try {
      await _refreshDays({diaryDay(previousDate), diaryDay(entry.date)});
    } catch (error) {
      debugPrint('Could not update recording day summary: $error');
    }
    await _updateReminders(cancelToday: true);
  });

  Future<void> editEntry(String path, DiaryEntryEdit edit) =>
      _runInOrder(() async {
        final index = entries.indexWhere((entry) => entry.path == path);
        if (index == -1) return;

        final entry = entries[index];
        final date = edit.date ?? entry.date;
        final title = edit.title.isEmpty && entry.title == null
            ? null
            : edit.title;
        final description = edit.description.isEmpty ? null : edit.description;
        final rating = edit.rating?.clamp(1, 5);
        final moods = MoodCatalog(availableMoods).resolve(edit.moods);
        final ratingChanged = rating != entry.rating;
        final moodsChanged = !setEquals(moods.toSet(), {...?entry.moods});
        final dayChanged = diaryDay(date) != diaryDay(entry.date);
        final titleChanged = title != entry.title;
        if (!titleChanged &&
            description == entry.description &&
            !ratingChanged &&
            !moodsChanged &&
            date == entry.date) {
          return;
        }

        final newPath = titleChanged
            ? await _renameMedia(entry, title!)
            : entry.path;
        final updatedEntries = entries.toList()
          ..[index] = entry.copyWith(
            path: newPath,
            date: date,
            title: title,
            description: () => description,
            rating: () => rating,
            moods: moods,
          );
        try {
          await _saveEntries(updatedEntries);
        } catch (_) {
          if (newPath != path) await File(newPath).rename(path);
          rethrow;
        }
        if (ratingChanged || moodsChanged || dayChanged) {
          await _refreshDays(
            {diaryDay(entry.date), diaryDay(date)},
            updateRating: ratingChanged || dayChanged,
            updateMoods: moodsChanged || dayChanged,
          );
        }
        if (dayChanged) await _updateReminders();
      });

  Future<String> _renameMedia(DiaryEntry entry, String title) async {
    if (entry.path.isEmpty ||
        entries.any((item) => item.id != entry.id && item.path == entry.path)) {
      return entry.path;
    }
    final file = File(entry.path);
    if (!await file.exists()) return entry.path;

    final stamp = DateFormat('yyyy-MM-dd_HH-mm-ss').format(entry.date);
    final safeTitle = title
        .replaceAll(RegExp(r'[^\w\- ]+'), '')
        .replaceAll(' ', '_');
    final candidate = p.join(
      file.parent.path,
      'diary_${stamp}_$safeTitle${p.extension(entry.path)}',
    );
    if (p.equals(candidate, entry.path)) return entry.path;
    try {
      final destination = await _storage.availableMediaPath(candidate);
      return (await file.rename(destination)).path;
    } on FileSystemException catch (error) {
      debugPrint('Could not rename diary media: $error');
      return entry.path;
    }
  }

  Future<bool> deleteByPath(String path) => _runInOrder(() async {
    final index = entries.indexWhere((entry) => entry.path == path);
    if (index == -1) return false;
    final entry = entries[index];
    try {
      await _saveEntries(entries.toList()..removeAt(index));
      await _removeUnusedMedia([entry]);
      await _refreshDays({diaryDay(entry.date)});
      await _updateReminders();
      return true;
    } catch (error) {
      debugPrint('Could not delete diary entry: $error');
      return false;
    }
  });

  Future<bool> clearAll() => _runInOrder(() async {
    final removedEntries = entries;
    try {
      await _saveEntries([]);
      await _dayDataRepository.clearAll();
      _publish(state.copyWith(dailyRatings: {}, dailyMoods: {}));
      await _removeUnusedMedia(removedEntries);
      await _updateReminders(reschedule: true);
      return true;
    } catch (error) {
      debugPrint('Could not clear diary data: $error');
      return false;
    }
  });

  Future<bool> addMood({required String emoji, required String label}) =>
      _runInOrder(() async {
        final name = label.trim();
        if (name.isEmpty) return false;

        final mood = Mood(
          id: Mood.createUniqueId(name, availableMoods),
          emoji: _normalizeEmoji(emoji),
          label: name,
        );
        final catalog = [...availableMoods, mood];
        await _moodRepository.save(catalog);
        _publish(state.copyWith(availableMoods: catalog));
        return true;
      });

  Future<bool> updateMood({
    required Mood original,
    required String emoji,
    required String label,
  }) => _runInOrder(() async {
    final name = label.trim();
    if (name.isEmpty || !availableMoods.any((mood) => mood.id == original.id)) {
      return false;
    }
    final updated = original.copyWith(
      emoji: _normalizeEmoji(emoji),
      label: name,
    );
    await _changeMood(
      original.id,
      (moods) => [
        for (final mood in moods) mood.id == original.id ? updated : mood,
      ],
    );
    return true;
  });

  Future<bool> deleteMood(String moodId) => _runInOrder(() async {
    if (!availableMoods.any((mood) => mood.id == moodId)) return false;
    await _changeMood(
      moodId,
      (moods) => moods.where((mood) => mood.id != moodId).toList(),
    );
    return true;
  });

  static String _normalizeEmoji(String emoji) =>
      emoji.trim().isEmpty ? '??' : emoji.trim();

  Future<void> _changeMood(
    String id,
    List<Mood> Function(List<Mood>) transform,
  ) async {
    bool containsMood(List<Mood> moods) => moods.any((mood) => mood.id == id);

    final updatedCatalog = transform(availableMoods);
    final updatedEntries = [
      for (final entry in entries)
        if (entry.moods case final List<Mood> moods when containsMood(moods))
          entry.copyWith(moods: transform(moods))
        else
          entry,
    ];
    final updatedDailyMoods = Map<String, List<Mood>>.of(state.dailyMoods);
    final changedDays = <String, DayData>{};
    final storedDays = await _dayDataRepository.getAll();
    for (final item in state.dailyMoods.entries.where(
      (item) => containsMood(item.value),
    )) {
      final moods = transform(item.value);
      updatedDailyMoods[item.key] = moods;
      final stored = storedDays[item.key];
      changedDays[item.key] = DayData(
        rating: stored?.rating,
        moods: moods,
        inStreak: stored?.inStreak ?? false,
      );
    }

    await _diaryRepository.save(updatedEntries);
    await _dayDataRepository.saveAll(changedDays);
    await _moodRepository.save(updatedCatalog);
    _publish(
      state.copyWith(
        entries: updatedEntries,
        availableMoods: updatedCatalog,
        dailyMoods: updatedDailyMoods,
      ),
    );
  }

  Future<void> _saveEntries(List<DiaryEntry> updatedEntries) async {
    updatedEntries.sort((left, right) => right.date.compareTo(left.date));
    await _diaryRepository.save(updatedEntries);
    _publish(
      state.copyWith(
        entries: updatedEntries,
        streak: DiaryStreak.calculate(updatedEntries, DateTime.now()),
      ),
    );
  }

  Future<void> _refreshDays(
    Set<DateTime> days, {
    bool updateRating = true,
    bool updateMoods = true,
  }) async {
    final dailyRatings = Map<String, int>.of(state.dailyRatings);
    final dailyMoods = Map<String, List<Mood>>.of(state.dailyMoods);

    for (final day in days) {
      final key = diaryDayKey(day);
      final dayEntries = entries.where(
        (entry) => diaryDayKey(entry.date) == key,
      );
      final ratings = dayEntries
          .map((entry) => entry.rating)
          .whereType<int>()
          .toList();
      final rating = ratings.isEmpty
          ? null
          : (ratings.reduce((a, b) => a + b) / ratings.length).round();
      final moods = {
        for (final entry in dayEntries)
          for (final mood in entry.moods ?? const <Mood>[]) mood.id: mood,
      }.values.toList();

      await _dayDataRepository.updateSummary(
        day,
        rating: updateRating ? () => rating : null,
        moods: updateMoods ? moods : null,
      );
      if (updateRating) {
        if (rating == null) {
          dailyRatings.remove(key);
        } else {
          dailyRatings[key] = rating;
        }
      }
      if (updateMoods) dailyMoods[key] = moods;
    }

    _publish(
      state.copyWith(dailyRatings: dailyRatings, dailyMoods: dailyMoods),
    );
  }

  Future<void> _removeUnusedMedia(Iterable<DiaryEntry> removed) async {
    Set<String> mediaPaths(Iterable<DiaryEntry> source) => {
      for (final entry in source) ...[entry.path, ?entry.thumbnailPath],
    };
    for (final path in mediaPaths(removed).difference(mediaPaths(entries))) {
      await _storage.deleteMediaFile(path);
    }
  }

  Future<void> _updateReminders({
    bool reschedule = false,
    bool cancelToday = false,
  }) async {
    try {
      await _notifications.updateLastRecordedDay(state.streak.lastRecordedDay);
      if (reschedule) {
        final settings = await _settingsRepository.load();
        await _notifications.rescheduleIfNeeded(
          settings.reminderEnabled,
          settings.reminderHour,
          settings.reminderMinute,
        );
      }
      if (cancelToday) await _notifications.cancelTodayNotification();
    } catch (error) {
      debugPrint('Could not update diary reminders: $error');
    }
  }

  Future<T> _runInOrder<T>(Future<T> Function() operation) {
    final result = _pendingOperation.then((_) => operation());
    _pendingOperation = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return result;
  }

  void _publish(DiaryState updatedState) {
    _state = updatedState;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
