import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../features/diary/data/diary_repository.dart';
import '../features/diary/model/diary_entry.dart';
import '../features/settings/data/settings_repository.dart';
import 'storage_service.dart';

class MigrationService {
  MigrationService(
    this._diaryRepository,
    this._settingsRepository,
    this._storage,
  );

  final DiaryRepository _diaryRepository;
  final SettingsRepository _settingsRepository;
  final StorageService _storage;

  Future<void> runSilentMigration() async {
    final migratedPaths = <String, String>{};
    var committed = false;
    try {
      final settings = await _settingsRepository.load();
      final oldPath = settings.storageDirectory;
      if (oldPath == null || oldPath.isEmpty) return;

      final directory = await _storage.getInternalDiaryFolder();
      final oldRoot = p.normalize(p.absolute(oldPath));
      final newRoot = p.normalize(p.absolute(directory.path));
      if (p.equals(oldRoot, newRoot)) return;

      final updatedEntries = <DiaryEntry>[];
      for (final entry in await _diaryRepository.load()) {
        final videoPath = await _copyMedia(
          entry.path,
          oldRoot: oldRoot,
          newRoot: newRoot,
          folder: StorageService.videosFolder,
          migratedPaths: migratedPaths,
        );
        final thumbnail = entry.thumbnailPath;
        final thumbnailPath = thumbnail == null
            ? null
            : await _copyMedia(
                thumbnail,
                oldRoot: oldRoot,
                newRoot: newRoot,
                folder: StorageService.thumbnailsFolder,
                migratedPaths: migratedPaths,
              );
        updatedEntries.add(
          entry.copyWith(path: videoPath, thumbnailPath: () => thumbnailPath),
        );
      }

      if (migratedPaths.isNotEmpty) {
        await _diaryRepository.save(updatedEntries);
        committed = true;
        for (final source in migratedPaths.keys) {
          await _storage.deleteMediaFile(source);
        }
      }
      await _settingsRepository.save(settings.withoutStorageDirectory());
    } catch (error) {
      if (!committed) {
        for (final destination in migratedPaths.values) {
          await _storage.deleteMediaFile(destination);
        }
      }
      debugPrint('Could not migrate diary media: $error');
    }
  }

  Future<String> _copyMedia(
    String path, {
    required String oldRoot,
    required String newRoot,
    required String folder,
    required Map<String, String> migratedPaths,
  }) async {
    if (path.isEmpty ||
        !p.isWithin(oldRoot, path) ||
        p.isWithin(newRoot, path)) {
      return path;
    }
    final alreadyMigrated = migratedPaths[path];
    if (alreadyMigrated != null) return alreadyMigrated;

    final source = File(path);
    if (!await source.exists()) return path;

    final destination = await _storage.availableMediaPath(
      p.join(newRoot, folder, p.basename(path)),
    );
    try {
      await source.copy(destination);
    } catch (_) {
      await _storage.deleteMediaFile(destination);
      rethrow;
    }
    migratedPaths[path] = destination;
    return destination;
  }
}
