import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:video_thumbnail/video_thumbnail.dart' as vt;

import '../../../services/storage_service.dart';
import '../../../services/video_service.dart';

typedef RecordingMediaProbe = Future<RecordingMediaMetadata> Function(
  String videoPath,
);

class RecordingMediaMetadata {
  const RecordingMediaMetadata({
    required this.thumbnailPath,
    required this.durationMs,
    required this.fileBytes,
  });

  final String? thumbnailPath;
  final int durationMs;
  final int fileBytes;
}

class RecordingMediaReader {
  const RecordingMediaReader(this._storage, this._video);

  final StorageService _storage;
  final VideoService _video;

  Future<RecordingMediaMetadata> readMetadata(String path) async {
    final root = await _storage.getInternalDiaryFolder();
    final thumbnailPath = await vt.VideoThumbnail.thumbnailFile(
      video: path,
      thumbnailPath: p.join(root.path, StorageService.thumbnailsFolder),
      imageFormat: vt.ImageFormat.PNG,
      maxHeight: 200,
      quality: 70,
    );
    return RecordingMediaMetadata(
      thumbnailPath: thumbnailPath,
      durationMs: await readDuration(path),
      fileBytes: await File(path).length(),
    );
  }

  Future<int> readDuration(String path) async {
    try {
      final player = await _video.createPlayer(path);
      try {
        return player.value.duration.inMilliseconds;
      } finally {
        await player.dispose();
      }
    } catch (_) {
      return 0;
    }
  }
}
