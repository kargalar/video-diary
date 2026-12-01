import '../../features/diary/data/day_data_repository.dart';
import '../../features/diary/data/diary_repository.dart';
import '../../features/diary/data/mood_repository.dart';
import '../../features/settings/data/settings_repository.dart';
import '../../services/export_import_service.dart';
import '../../services/migration_service.dart';
import '../../services/notification_service.dart';
import '../../services/storage_service.dart';
import '../../services/video_service.dart';
import 'recording_dependencies.dart';

class AppDependencies {
  const AppDependencies._({
    required this.diaryRepository,
    required this.dayDataRepository,
    required this.moodRepository,
    required this.settingsRepository,
    required this.storageService,
    required this.videoService,
    required this.notificationService,
    required this.backupService,
    required this.recording,
  });

  final DiaryRepository diaryRepository;
  final DayDataRepository dayDataRepository;
  final MoodRepository moodRepository;
  final SettingsRepository settingsRepository;
  final StorageService storageService;
  final VideoService videoService;
  final NotificationService notificationService;
  final ExportImportService backupService;
  final RecordingDependencies recording;

  static Future<AppDependencies> initialize() async {
    final diaryRepository = DiaryRepository();
    final dayDataRepository = DayDataRepository();
    final moodRepository = MoodRepository();
    final settingsRepository = SettingsRepository();
    final storageService = StorageService();
    final videoService = VideoService();
    final notificationService = NotificationService();

    await diaryRepository.init();
    await dayDataRepository.init();
    await moodRepository.init();
    await settingsRepository.init();
    await notificationService.init();

    final recording = await buildRecordingDependencies(
      storageService: storageService,
      diaryRepository: diaryRepository,
      videoService: videoService,
    );
    await recording.recoveryService.recover();
    await MigrationService(
      diaryRepository,
      settingsRepository,
      storageService,
    ).runSilentMigration();

    return AppDependencies._(
      diaryRepository: diaryRepository,
      dayDataRepository: dayDataRepository,
      moodRepository: moodRepository,
      settingsRepository: settingsRepository,
      storageService: storageService,
      videoService: videoService,
      notificationService: notificationService,
      backupService: ExportImportService(
        diaryRepository: diaryRepository,
        dayDataRepository: dayDataRepository,
        moodRepository: moodRepository,
        settingsRepository: settingsRepository,
        storageService: storageService,
      ),
      recording: recording,
    );
  }
}
