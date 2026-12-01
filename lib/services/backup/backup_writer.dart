part of '../export_import_service.dart';

class _BackupWriter {
  const _BackupWriter();

  /// Creates a portable backup package. The package is a ZIP container, but
  /// its contents are versioned independently from the transport format.
  Future<String> write(
    String savePath, {
    required List<DiaryEntry> entries,
    required Map<String, DayData> dayData,
    required SettingsModel settings,
    required List<Mood> moods,
    required Map<String, dynamic> preferences,
    ExportImportProgressCallback? onProgress,
  }) async {
    final outputFile = File(savePath);
    File? temporaryFile;
    ZipFileEncoder? encoder;

    try {
      onProgress?.call(0.03, 'Preparing backup...');
      await outputFile.parent.create(recursive: true);
      temporaryFile = File('${outputFile.path}.writing-${_newOperationId()}');
      encoder = ZipFileEncoder();
      encoder.create(temporaryFile.path, level: ZipFileEncoder.store);

      final exportedEntries = <Map<String, dynamic>>[];
      final exportedFiles = <Map<String, dynamic>>[];
      final usedEntryIds = <String>{};

      for (var index = 0; index < entries.length; index++) {
        final entry = entries[index];
        if (!usedEntryIds.add(entry.id)) {
          throw FormatException('Duplicate diary entry id: ${entry.id}');
        }

        final progress = 0.08 + (0.78 * ((index + 1) / entries.length));
        onProgress?.call(
          progress,
          'Preparing media (${index + 1}/${entries.length})...',
        );

        final videoAssetPath = await _exportMedia(
          encoder,
          exportedFiles,
          entry,
          sourcePath: entry.path,
          folder: _archiveVideosDir,
          kind: 'video',
          fallbackExtension: '.mp4',
        );
        final thumbnailAssetPath = await _exportMedia(
          encoder,
          exportedFiles,
          entry,
          sourcePath: entry.thumbnailPath,
          folder: _archiveThumbnailsDir,
          kind: 'thumbnail',
          fallbackExtension: '.jpg',
        );

        final entryJson = Map<String, dynamic>.from(entry.toJson())
          ..remove('path')
          ..remove('thumbnailPath')
          ..['videoAssetPath'] = videoAssetPath
          ..['thumbnailAssetPath'] = thumbnailAssetPath;
        exportedEntries.add(entryJson);
      }

      _addJsonFile(encoder, _entriesDataPath, {'entries': exportedEntries});
      _addJsonFile(encoder, _dayDataPath, {
        for (final item in dayData.entries) item.key: item.value.toJson(),
      });
      _addJsonFile(encoder, _moodsDataPath, {
        'moods': moods.map((mood) => mood.toJson()).toList(),
      });
      _addJsonFile(
        encoder,
        _settingsDataPath,
        settings.withoutStorageDirectory().toJson(),
      );
      _addJsonFile(encoder, _preferencesDataPath, preferences);

      final manifest = <String, dynamic>{
        'format': _backupFormat,
        'schemaVersion': _currentSchemaVersion,
        'exportedAt': DateTime.now().toIso8601String(),
        'totalVideos': entries.length,
        'data': {
          'entries': _entriesDataPath,
          'dayData': _dayDataPath,
          'moods': _moodsDataPath,
          'settings': _settingsDataPath,
          'preferences': _preferencesDataPath,
        },
        'files': exportedFiles,
      };
      _addJsonFile(encoder, _manifestPath, manifest);

      await encoder.close();
      encoder = null;
      await temporaryFile.rename(outputFile.path);
      temporaryFile = null;
      onProgress?.call(1.0, 'Backup completed successfully.');
      debugPrint('Export successful: ${outputFile.path}');
      return outputFile.path;
    } catch (error) {
      debugPrint('Export error: $error');
      if (encoder != null) {
        try {
          await encoder.close();
        } catch (_) {}
      }
      if (temporaryFile != null) await _deleteFile(temporaryFile);
      rethrow;
    }
  }

  Future<String?> _exportMedia(
    ZipFileEncoder encoder,
    List<Map<String, dynamic>> exportedFiles,
    DiaryEntry entry, {
    required String? sourcePath,
    required String folder,
    required String kind,
    required String fallbackExtension,
  }) async {
    if (sourcePath == null || sourcePath.isEmpty) return null;
    final source = File(sourcePath);
    if (!await source.exists()) return null;

    final archivePath =
        '$folder/${_safeAssetStem(entry.id)}${_safeExtension(sourcePath, fallbackExtension)}';
    exportedFiles.add(
      await _addAsset(
        encoder,
        source: source,
        archivePath: archivePath,
        entryId: entry.id,
        kind: kind,
      ),
    );
    return archivePath;
  }

  Future<Map<String, dynamic>> _addAsset(
    ZipFileEncoder encoder, {
    required File source,
    required String archivePath,
    required String entryId,
    required String kind,
  }) async {
    final sizeBytes = await source.length();
    final sha256Hash = await _sha256File(source);
    await encoder.addFile(source, archivePath, ZipFileEncoder.store);
    return {
      'entryId': entryId,
      'kind': kind,
      'path': archivePath,
      'sizeBytes': sizeBytes,
      'sha256': sha256Hash,
    };
  }

  void _addJsonFile(
    ZipFileEncoder encoder,
    String path,
    Map<String, dynamic> data,
  ) {
    final bytes = utf8.encode(jsonEncode(data));
    encoder.addArchiveFile(ArchiveFile(path, bytes.length, bytes));
  }
}
