import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:archive/archive_io.dart';
import 'package:convert/convert.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../features/diary/data/day_data_repository.dart';
import '../features/diary/data/diary_repository.dart';
import '../features/diary/data/mood_repository.dart';
import '../features/diary/model/day_data.dart';
import '../features/diary/model/diary_entry.dart';
import '../features/diary/model/mood.dart';
import '../features/settings/data/settings_repository.dart';
import '../features/settings/model/settings.dart';
import 'storage_service.dart';

part 'backup/backup_commit.dart';
part 'backup/backup_files.dart';
part 'backup/backup_format.dart';
part 'backup/backup_reader.dart';
part 'backup/backup_writer.dart';

typedef ExportImportProgressCallback = void Function(
  double progress,
  String status,
);

class ExportImportService {
  ExportImportService({
    DiaryRepository? diaryRepository,
    DayDataRepository? dayDataRepository,
    MoodRepository? moodRepository,
    SettingsRepository? settingsRepository,
    StorageService? storageService,
  }) : _diaryRepo = diaryRepository ?? DiaryRepository(),
       _dayRepo = dayDataRepository ?? DayDataRepository(),
       _moodRepo = moodRepository ?? MoodRepository(),
       _settingsRepo = settingsRepository ?? SettingsRepository(),
       _storage = storageService ?? StorageService();

  final DiaryRepository _diaryRepo;
  final DayDataRepository _dayRepo;
  final MoodRepository _moodRepo;
  final SettingsRepository _settingsRepo;
  final StorageService _storage;
  Future<void> _pendingBackup = Future.value();

  Future<String> exportData(
    String savePath, {
    ExportImportProgressCallback? onProgress,
  }) => _runInOrder(
    () async => const _BackupWriter().write(
      savePath,
      entries: await _diaryRepo.load(),
      dayData: await _dayRepo.getAll(),
      moods: await _moodRepo.load(),
      settings: await _settingsRepo.load(),
      preferences: await _readPreferences(),
      onProgress: onProgress,
    ),
  );

  /// Imports the current manifest-based package and legacy v2 ZIP files.
  /// All archive content is staged and verified before existing data changes.
  Future<int> importData(
    File backupFile,
    String restoreToDirectory, {
    bool replaceExisting = true,
    ExportImportProgressCallback? onProgress,
  }) => _runInOrder(() async {
    InputFileStream? input;
    Directory? stagingDirectory;

    try {
      onProgress?.call(0.03, 'Validating backup file...');
      if (!await backupFile.exists()) {
        throw Exception('Backup file not found: ${backupFile.path}');
      }

      final restoreDirectory = Directory(restoreToDirectory);
      await restoreDirectory.create(recursive: true);
      stagingDirectory = await restoreDirectory.createTemp('.import-');

      input = InputFileStream(backupFile.path);
      final plan = await _BackupReader(_storage)
          .read(input, stagingDirectory, restoreDirectory, onProgress);

      return await _BackupCommit(
        diary: _diaryRepo,
        days: _dayRepo,
        moods: _moodRepo,
        settings: _settingsRepo,
        storage: _storage,
      ).apply(plan, replaceExisting: replaceExisting, onProgress: onProgress);
    } catch (error) {
      debugPrint('Import error: $error');
      rethrow;
    } finally {
      try {
        await input?.close();
      } finally {
        if (stagingDirectory != null) {
          try {
            await stagingDirectory.delete(recursive: true);
          } on FileSystemException catch (error) {
            debugPrint('Could not remove import staging directory: $error');
          }
        }
      }
    }
  });

  Future<T> _runInOrder<T>(Future<T> Function() operation) {
    final result = _pendingBackup.then((_) => operation());
    _pendingBackup = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return result;
  }

  /// Legacy helper, kept for backwards compatibility with version 1 JSON.
  bool validateJsonFormat(String jsonString) {
    try {
      final data = jsonDecode(jsonString) as Map<String, dynamic>;
      final version = data['version'] as int?;
      final videos = data['videos'] as List<dynamic>?;
      return version == 1 && videos != null && videos.isNotEmpty;
    } catch (_) {
      return false;
    }
  }
}
