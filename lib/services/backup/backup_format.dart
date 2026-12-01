part of '../export_import_service.dart';

const int _currentSchemaVersion = 3;
const int _legacyExportVersion = 2;
const String _backupFormat = 'video_diary_backup';

const String _manifestPath = 'manifest.json';
const String _legacyMetaPath = 'export.json';
const String _entriesDataPath = 'data/diary.json';
const String _dayDataPath = 'data/day_data.json';
const String _moodsDataPath = 'data/moods.json';
const String _settingsDataPath = 'data/settings.json';
const String _preferencesDataPath = 'data/preferences.json';
const String _archiveVideosDir = 'media/videos';
const String _archiveThumbnailsDir = 'media/thumbnails';

// SharedPreferences keys treated as part of app data.
const String _prefCameraLensKey = 'preferred_camera_lens';
const String _prefRecordedVideoCountKey = 'recorded_video_count';
const String _prefReviewCompletedKey = 'review_completed';

class _ImportPlan {
  const _ImportPlan({
    required this.entries,
    required this.dayData,
    required this.moods,
    required this.settings,
    required this.preferences,
    required this.assets,
  });

  final List<DiaryEntry> entries;
  final Map<String, DayData> dayData;
  final List<Mood> moods;
  final SettingsModel? settings;
  final Map<String, dynamic>? preferences;
  final List<_StagedAsset> assets;
}

class _StagedAsset {
  const _StagedAsset({required this.stagedFile, required this.destinationPath});

  final File stagedFile;
  final String destinationPath;
}
