part of '../export_import_service.dart';

class _BackupCommit {
  const _BackupCommit({
    required this.diary,
    required this.days,
    required this.moods,
    required this.settings,
    required this.storage,
  });

  final DiaryRepository diary;
  final DayDataRepository days;
  final MoodRepository moods;
  final SettingsRepository settings;
  final StorageService storage;

  Future<int> apply(
    _ImportPlan plan, {
    required bool replaceExisting,
    ExportImportProgressCallback? onProgress,
  }) async {
    final currentEntries = await diary.load();
    final previousMoods = await moods.load();
    final previousDays = await days.getAll();
    final previousSettings = await settings.load();
    final previousPreferences = await _readPreferences();
    final committedEntries = replaceExisting
        ? _sortEntries(plan.entries.toList())
        : _mergeEntries(currentEntries, plan.entries);
    final importedMoods = {
      if (!replaceExisting)
        for (final mood in previousMoods) mood.id: mood,
      for (final mood in plan.moods) mood.id: mood,
      for (final entry in plan.entries)
        for (final mood in entry.moods ?? const <Mood>[]) mood.id: mood,
    };

    final installed = <String>[];
    final rollbacks = <Future<void> Function()>[];
    try {
      onProgress?.call(0.74, 'Placing media files...');
      for (final asset in plan.assets) {
        final destination = File(asset.destinationPath);
        await destination.parent.create(recursive: true);
        if (await FileSystemEntity.type(destination.path) !=
            FileSystemEntityType.notFound) {
          throw FileSystemException(
            'Backup asset destination is occupied',
            destination.path,
          );
        }
        await asset.stagedFile.rename(destination.path);
        installed.add(destination.path);
      }

      onProgress?.call(0.84, 'Updating diary data...');
      rollbacks.add(() => moods.save(previousMoods));
      await moods.save(importedMoods.values.toList());
      rollbacks.add(() => days.restore(previousDays, replace: true));
      await days.restore(plan.dayData, replace: replaceExisting);

      if (replaceExisting) {
        if (plan.settings case final importedSettings?) {
          rollbacks.add(() => settings.save(previousSettings));
          await settings.save(importedSettings.withoutStorageDirectory());
        }
        if (plan.preferences case final preferences?) {
          rollbacks.add(
            () => _restorePreferences(previousPreferences, clearMissing: true),
          );
          await _restorePreferences(preferences);
        }
      }

      await diary.save(committedEntries);
    } catch (_) {
      for (final rollback in rollbacks.reversed) {
        try {
          await rollback();
        } catch (error) {
          debugPrint('Could not restore data after a failed import: $error');
        }
      }
      for (final path in installed) {
        await storage.deleteMediaFile(path);
      }
      rethrow;
    }

    final obsoleteFiles = _mediaPaths(currentEntries)
        .difference(_mediaPaths(committedEntries));
    for (final path in obsoleteFiles) {
      await storage.deleteMediaFile(path);
    }
    onProgress?.call(1.0, 'Import completed successfully.');
    return plan.entries.length;
  }

  List<DiaryEntry> _mergeEntries(
    List<DiaryEntry> current,
    List<DiaryEntry> imported,
  ) {
    final entriesById = <String, DiaryEntry>{
      for (final entry in current) entry.id: entry,
    };
    for (final entry in imported) {
      final existing = entriesById[entry.id];
      entriesById[entry.id] = existing == null
          ? entry
          : _mergeEntry(existing, entry);
    }
    return _sortEntries(entriesById.values.toList());
  }

  DiaryEntry _mergeEntry(DiaryEntry current, DiaryEntry imported) {
    return DiaryEntry(
      id: imported.id,
      path: imported.path.isNotEmpty ? imported.path : current.path,
      date: imported.date,
      thumbnailPath: imported.thumbnailPath ?? current.thumbnailPath,
      durationMs: imported.durationMs,
      fileBytes: imported.fileBytes,
      title: imported.title,
      description: imported.description,
      rating: imported.rating,
      moods: imported.moods,
      lensDirection: imported.lensDirection,
    );
  }

  List<DiaryEntry> _sortEntries(List<DiaryEntry> entries) {
    entries.sort((left, right) => right.date.compareTo(left.date));
    return entries;
  }

  Set<String> _mediaPaths(Iterable<DiaryEntry> entries) {
    return {
      for (final entry in entries)
        if (entry.path.isNotEmpty) entry.path,
      for (final entry in entries)
        if (entry.thumbnailPath != null && entry.thumbnailPath!.isNotEmpty)
          entry.thumbnailPath!,
    };
  }
}

Future<Map<String, dynamic>> _readPreferences() async {
  final preferences = await SharedPreferences.getInstance();
  return {
    _prefCameraLensKey: preferences.getString(_prefCameraLensKey),
    _prefRecordedVideoCountKey: preferences.getInt(_prefRecordedVideoCountKey),
    _prefReviewCompletedKey: preferences.getBool(_prefReviewCompletedKey),
  };
}

Future<void> _restorePreferences(
  Map<String, dynamic> data, {
  bool clearMissing = false,
}) async {
  final preferences = await SharedPreferences.getInstance();
  for (final key in [
    _prefCameraLensKey,
    _prefRecordedVideoCountKey,
    _prefReviewCompletedKey,
  ]) {
    final result = switch (data[key]) {
      final String value when key == _prefCameraLensKey =>
        preferences.setString(key, value),
      final int value when key == _prefRecordedVideoCountKey =>
        preferences.setInt(key, value),
      final bool value when key == _prefReviewCompletedKey =>
        preferences.setBool(key, value),
      _ when clearMissing => preferences.remove(key),
      _ => null,
    };
    if (result != null && !await result) {
      throw StateError('Could not restore diary preference: $key');
    }
  }
}
