import 'day_data.dart';
import 'diary_entry.dart';
import 'mood.dart';

class MoodCatalog {
  MoodCatalog(Iterable<Mood> moods)
    : _byId = {for (final mood in moods) mood.id: mood};

  final Map<String, Mood> _byId;

  List<Mood> get moods => _byId.values.toList();

  void includeLegacyMoods(
    Iterable<DiaryEntry> entries,
    Iterable<DayData> days,
  ) {
    for (final mood in [
      for (final entry in entries) ...?entry.moods,
      for (final day in days) ...day.moods,
    ]) {
      _byId.putIfAbsent(mood.id, () => mood);
    }
  }

  List<Mood> resolve(Iterable<Mood> moods) =>
      {for (final mood in moods) mood.id: _byId[mood.id] ?? mood}.values
          .toList();

  DiaryEntry resolveEntry(DiaryEntry entry) =>
      entry.copyWith(moods: resolve(entry.moods ?? const []));
}
