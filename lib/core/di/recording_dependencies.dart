import 'dart:io';

import 'package:path/path.dart' as p;

import '../../features/diary/data/diary_repository.dart';
import '../../features/diary/recording/camera_lens_gateway.dart';
import '../../features/diary/recording/permission_gateway.dart';
import '../../features/diary/recording/recording_consolidator.dart';
import '../../features/diary/recording/recording_diagnostics.dart';
import '../../features/diary/recording/recording_media_reader.dart';
import '../../features/diary/recording/recording_recovery_service.dart';
import '../../features/diary/recording/recording_session_store.dart';
import '../../features/diary/recording/video_segment_merger.dart';
import '../../features/diary/viewmodel/record_view_model.dart';
import '../../services/storage_service.dart';
import '../../services/video_service.dart';

class RecordingDependencies {
  const RecordingDependencies({
    required this.sessionStore,
    required this.consolidator,
    required this.recoveryService,
    required this.recordViewModel,
    required this.diagnostics,
  });

  final RecordingSessionStore sessionStore;
  final RecordingConsolidator consolidator;
  final RecordingRecoveryService recoveryService;
  final RecordViewModel recordViewModel;
  final RecordingDiagnostics diagnostics;
}

Future<RecordingDependencies> buildRecordingDependencies({
  required StorageService storageService,
  required DiaryRepository diaryRepository,
  required VideoService videoService,
  VideoSegmentMerger? merger,
  PermissionGateway? permissionGateway,
  CameraLensGateway? cameraLensGateway,
  RecordingDiagnostics? diagnostics,
  RecordingMediaProbe? mediaProbe,
}) async {
  final resolvedMerger = merger ?? const MethodChannelVideoSegmentMerger();
  final resolvedPermissions = permissionGateway ?? PermissionGateway();
  final resolvedLenses = cameraLensGateway ?? CameraLensGateway();
  final resolvedDiagnostics =
      diagnostics ?? await RecordingDiagnostics.createDefault();
  final resolvedProbe =
      mediaProbe ??
      RecordingMediaReader(storageService, videoService).readMetadata;
  final sessionStore = RecordingSessionStore(
    rootProvider: () async {
      final root = await storageService.getInternalDiaryFolder();
      return Directory(p.join(root.path, RecordingSessionStore.folderName));
    },
  );
  final consolidator = RecordingConsolidator(
    store: sessionStore,
    merger: resolvedMerger,
  );
  final recoveryService = RecordingRecoveryService(
    store: sessionStore,
    consolidator: consolidator,
    diaryRepository: diaryRepository,
    mediaProbe: resolvedProbe,
  );
  final recordViewModel = RecordViewModel(
    videoService,
    storageService,
    permissionGateway: resolvedPermissions,
    cameraLensGateway: resolvedLenses,
    sessionStore: sessionStore,
    consolidator: consolidator,
    diagnostics: resolvedDiagnostics,
    mediaProbe: resolvedProbe,
  );

  return RecordingDependencies(
    sessionStore: sessionStore,
    consolidator: consolidator,
    recoveryService: recoveryService,
    recordViewModel: recordViewModel,
    diagnostics: resolvedDiagnostics,
  );
}
