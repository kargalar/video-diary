part of '../export_import_service.dart';

class _BackupReader {
  const _BackupReader(this._storage);

  final StorageService _storage;

  Future<_ImportPlan> read(
    InputFileStream input,
    Directory stagingDirectory,
    Directory restoreDirectory,
    ExportImportProgressCallback? onProgress,
  ) {
    final files = _indexArchiveFiles(ZipDecoder().decodeStream(input));
    if (files.containsKey(_manifestPath)) {
      return _readV3Plan(files, stagingDirectory, restoreDirectory, onProgress);
    }
    if (files.containsKey(_legacyMetaPath)) {
      return _readLegacyV2Plan(
        files,
        stagingDirectory,
        restoreDirectory,
        onProgress,
      );
    }
    throw FormatException(
      'Invalid backup: missing $_manifestPath or $_legacyMetaPath',
    );
  }

  Future<_ImportPlan> _readV3Plan(
    Map<String, ArchiveFile> archiveFiles,
    Directory stagingDirectory,
    Directory restoreDirectory,
    ExportImportProgressCallback? onProgress,
  ) async {
    final manifest = _readArchiveJson(archiveFiles, _manifestPath);
    if (manifest['format'] != _backupFormat) {
      throw FormatException('Unsupported backup format.');
    }

    final schemaVersion = (manifest['schemaVersion'] as num?)?.toInt();
    if (schemaVersion != _currentSchemaVersion) {
      throw FormatException(
        'Unsupported backup schema version: $schemaVersion',
      );
    }

    final data = Map<String, dynamic>.from(manifest['data'] as Map);
    final entriesData = _readArchiveJson(
      archiveFiles,
      _requiredRelativePath(data, 'entries'),
    );
    final dayDataData = _readArchiveJson(
      archiveFiles,
      _requiredRelativePath(data, 'dayData'),
    );
    final moodsData = _readArchiveJson(
      archiveFiles,
      _requiredRelativePath(data, 'moods'),
    );
    final settingsData = _readArchiveJson(
      archiveFiles,
      _requiredRelativePath(data, 'settings'),
    );
    final preferencesPath = data['preferences'] as String?;
    final preferencesData = preferencesPath == null
        ? null
        : _readArchiveJson(archiveFiles, _normalizeRelative(preferencesPath));

    final assets = <String, _StagedAsset>{};
    final assetPaths = <String, String>{};
    final usedArchivePaths = <String>{};
    final referencedAssetKeys = <String>{};
    final assetRecords = manifest['files'];
    if (assetRecords is! List) {
      throw FormatException('Invalid backup manifest: files must be a list.');
    }

    for (var index = 0; index < assetRecords.length; index++) {
      final asset = Map<String, dynamic>.from(assetRecords[index] as Map);
      final entryId = asset['entryId'] as String?;
      final kind = asset['kind'] as String?;
      final archivePath = _normalizeRelative(asset['path'] as String? ?? '');
      final expectedSize = (asset['sizeBytes'] as num?)?.toInt();
      final expectedSha256 = asset['sha256'] as String?;

      if (entryId == null ||
          entryId.isEmpty ||
          (kind != 'video' && kind != 'thumbnail') ||
          expectedSize == null ||
          expectedSize < 0 ||
          expectedSha256 == null ||
          expectedSha256.isEmpty) {
        throw FormatException('Invalid asset record in backup manifest.');
      }

      final key = '$entryId::$kind';
      if (assets.containsKey(key)) {
        throw FormatException('Duplicate asset record: $key');
      }
      if (!usedArchivePaths.add(archivePath)) {
        throw FormatException('Duplicate asset path: $archivePath');
      }

      final archiveFile = archiveFiles[archivePath];
      if (archiveFile == null) {
        throw FormatException('Missing asset in backup: $archivePath');
      }

      final stagedFile = await _extractAndVerify(
        archiveFile,
        archivePath,
        stagingDirectory,
        expectedSize: expectedSize,
        expectedSha256: expectedSha256,
      );
      final extension = _safeExtension(
        archivePath,
        kind == 'video' ? '.mp4' : '.jpg',
      );
      final destinationRelative = kind == 'video'
          ? '${StorageService.videosFolder}/${_safeAssetStem(entryId)}$extension'
          : '${StorageService.thumbnailsFolder}/${_safeAssetStem(entryId)}$extension';
      final destinationPath = await _storage.availableMediaPath(
        _resolveInside(restoreDirectory.path, destinationRelative),
      );
      assets[key] = _StagedAsset(
        stagedFile: stagedFile,
        destinationPath: destinationPath,
      );
      assetPaths[key] = archivePath;
      final progress = 0.10 + (0.58 * ((index + 1) / assetRecords.length));
      onProgress?.call(
        progress,
        'Validating media (${index + 1}/${assetRecords.length})...',
      );
    }

    final rawEntries = entriesData['entries'];
    if (rawEntries is! List) {
      throw FormatException('Invalid backup data: entries must be a list.');
    }
    final entries = <DiaryEntry>[];
    final entryIds = <String>{};
    for (final rawEntry in rawEntries) {
      final entryJson = Map<String, dynamic>.from(rawEntry as Map);
      final entryId = entryJson['id'] as String?;
      if (entryId == null || entryId.isEmpty || !entryIds.add(entryId)) {
        throw FormatException('Invalid or duplicate diary entry id.');
      }

      final videoAssetPath = entryJson.remove('videoAssetPath') as String?;
      final thumbnailAssetPath =
          entryJson.remove('thumbnailAssetPath') as String?;
      _StagedAsset? referencedAsset(String kind, String? path) {
        if (path == null) return null;
        final key = '$entryId::$kind';
        final asset = assets[key];
        if (asset == null || assetPaths[key] != _normalizeRelative(path)) {
          throw FormatException(
            'Diary entry references a missing media asset.',
          );
        }
        referencedAssetKeys.add(key);
        return asset;
      }

      final videoAsset = referencedAsset('video', videoAssetPath);
      final thumbnailAsset = referencedAsset('thumbnail', thumbnailAssetPath);

      entryJson['path'] = '';
      entryJson['thumbnailPath'] = null;
      final sourceEntry = DiaryEntry.fromJson(entryJson);
      entries.add(
        sourceEntry.copyWith(
          path: videoAsset?.destinationPath ?? '',
          thumbnailPath: () => thumbnailAsset?.destinationPath,
        ),
      );
    }
    if (assets.keys.any((key) => !referencedAssetKeys.contains(key))) {
      throw FormatException('Backup contains an unreferenced media asset.');
    }

    return _ImportPlan(
      entries: entries,
      dayData: _parseDayData(dayDataData),
      moods: _parseMoods(moodsData['moods']),
      settings: SettingsModel.fromJson(settingsData),
      preferences: preferencesData,
      assets: assets.values.toList(),
    );
  }

  Future<_ImportPlan> _readLegacyV2Plan(
    Map<String, ArchiveFile> archiveFiles,
    Directory stagingDirectory,
    Directory restoreDirectory,
    ExportImportProgressCallback? onProgress,
  ) async {
    final meta = _readArchiveJson(archiveFiles, _legacyMetaPath);
    final version = (meta['version'] as num?)?.toInt();
    if (version != _legacyExportVersion) {
      throw FormatException('Unsupported legacy backup version: $version');
    }

    final rawVideos = meta['videos'];
    if (rawVideos is! List) {
      throw FormatException('Invalid legacy backup: videos must be a list.');
    }

    final entries = <DiaryEntry>[];
    final assets = <_StagedAsset>[];
    final entryIds = <String>{};
    for (var index = 0; index < rawVideos.length; index++) {
      final sourceEntry = DiaryEntry.fromJson(
        Map<String, dynamic>.from(rawVideos[index] as Map),
      );
      if (!entryIds.add(sourceEntry.id)) {
        throw FormatException(
          'Duplicate legacy diary entry id: ${sourceEntry.id}',
        );
      }
      final videoPath = await _extractLegacyAsset(
        archiveFiles,
        sourceEntry.path,
        stagingDirectory,
        restoreDirectory,
        entryId: sourceEntry.id,
        kind: 'video',
        assets: assets,
      );
      final thumbnailPath = await _extractLegacyAsset(
        archiveFiles,
        sourceEntry.thumbnailPath,
        stagingDirectory,
        restoreDirectory,
        entryId: sourceEntry.id,
        kind: 'thumbnail',
        assets: assets,
      );
      entries.add(
        sourceEntry.copyWith(
          path: videoPath ?? '',
          thumbnailPath: () => thumbnailPath,
        ),
      );
      final progress = 0.10 + (0.58 * ((index + 1) / rawVideos.length));
      onProgress?.call(
        progress,
        'Importing legacy backup (${index + 1}/${rawVideos.length})...',
      );
    }

    final settingsRaw = meta['settings'];
    final settings = settingsRaw is Map
        ? SettingsModel.fromJson(Map<String, dynamic>.from(settingsRaw))
        : null;
    final prefsRaw = meta['prefs'];

    return _ImportPlan(
      entries: entries,
      dayData: _parseDayData(meta['dayData']),
      moods: _parseMoods(meta['moodCatalog']),
      settings: settings,
      preferences: prefsRaw is Map ? Map<String, dynamic>.from(prefsRaw) : null,
      assets: assets,
    );
  }

  Future<String?> _extractLegacyAsset(
    Map<String, ArchiveFile> archiveFiles,
    String? relativePath,
    Directory stagingDirectory,
    Directory restoreDirectory, {
    required String entryId,
    required String kind,
    required List<_StagedAsset> assets,
  }) async {
    if (relativePath == null || relativePath.isEmpty) return null;
    final archivePath = _normalizeRelative(relativePath);
    final archiveFile = archiveFiles[archivePath];
    if (archiveFile == null) return null;

    final stagedFile = await _extractAndVerify(
      archiveFile,
      archivePath,
      stagingDirectory,
    );
    final extension = _safeExtension(
      archivePath,
      kind == 'video' ? '.mp4' : '.jpg',
    );
    final destinationRelative = kind == 'video'
        ? '${StorageService.videosFolder}/${_safeAssetStem(entryId)}$extension'
        : '${StorageService.thumbnailsFolder}/${_safeAssetStem(entryId)}$extension';
    final destinationPath = await _storage.availableMediaPath(
      _resolveInside(restoreDirectory.path, destinationRelative),
    );
    assets.add(
      _StagedAsset(stagedFile: stagedFile, destinationPath: destinationPath),
    );
    return destinationPath;
  }

  Future<File> _extractAndVerify(
    ArchiveFile archiveFile,
    String archivePath,
    Directory stagingDirectory, {
    int? expectedSize,
    String? expectedSha256,
  }) async {
    final outputPath = _resolveInside(stagingDirectory.path, archivePath);
    final outputFile = File(outputPath);
    await outputFile.parent.create(recursive: true);
    final output = OutputFileStream(outputFile.path);
    try {
      archiveFile.writeContent(output);
    } finally {
      await output.close();
    }

    final actualSize = await outputFile.length();
    if (expectedSize != null && actualSize != expectedSize) {
      throw FormatException('Asset size mismatch: $archivePath');
    }
    final actualSha256 = await _sha256File(outputFile);
    if (expectedSha256 != null &&
        actualSha256.toLowerCase() != expectedSha256.toLowerCase()) {
      throw FormatException('Asset checksum mismatch: $archivePath');
    }
    return outputFile;
  }

  Map<String, ArchiveFile> _indexArchiveFiles(Archive archive) {
    final files = <String, ArchiveFile>{};
    for (final archiveFile in archive.files.where((file) => file.isFile)) {
      final path = _normalizeRelative(archiveFile.name);
      if (files.containsKey(path)) {
        throw FormatException('Duplicate file in backup: $path');
      }
      files[path] = archiveFile;
    }
    return files;
  }

  Map<String, dynamic> _readArchiveJson(
    Map<String, ArchiveFile> archiveFiles,
    String path,
  ) {
    final archiveFile = archiveFiles[path];
    if (archiveFile == null) {
      throw FormatException('Missing backup metadata: $path');
    }
    final content = archiveFile.content;
    final value = jsonDecode(utf8.decode(content));
    if (value is! Map) {
      throw FormatException('Backup metadata must be a JSON object: $path');
    }
    return Map<String, dynamic>.from(value);
  }

  String _requiredRelativePath(Map<String, dynamic> data, String key) {
    final value = data[key];
    if (value is! String || value.isEmpty) {
      throw FormatException('Backup manifest is missing data.$key.');
    }
    return _normalizeRelative(value);
  }

  Map<String, DayData> _parseDayData(Object? raw) {
    if (raw is! Map) return {};
    return {
      for (final entry in raw.entries)
        if (entry.value case final Map<Object?, Object?> data)
          entry.key.toString(): DayData.fromJson(data),
    };
  }

  List<Mood> _parseMoods(Object? raw) {
    if (raw is! List) return [];
    return raw.map(Mood.fromDynamic).whereType<Mood>().toList();
  }
}
