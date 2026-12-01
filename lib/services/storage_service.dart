import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class StorageService {
  static const videosFolder = 'videos';
  static const thumbnailsFolder = 'thumbnails';

  Future<Directory> getInternalDiaryFolder() async {
    final documents = await getApplicationDocumentsDirectory();
    return ensureDiaryFolder(p.join(documents.path, 'video_diary_data'));
  }

  Future<Directory> ensureDiaryFolder(String baseDir) async {
    await Directory(p.join(baseDir, videosFolder)).create(recursive: true);
    await Directory(p.join(baseDir, thumbnailsFolder)).create(recursive: true);
    return Directory(baseDir);
  }

  Future<String> availableMediaPath(String path) async {
    var candidate = path;
    var suffix = 2;
    while (await FileSystemEntity.type(candidate) !=
        FileSystemEntityType.notFound) {
      candidate = '${p.withoutExtension(path)}_${suffix++}${p.extension(path)}';
    }
    return candidate;
  }

  Future<void> deleteMediaFile(String path) async {
    if (path.isEmpty) return;
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } on FileSystemException catch (error) {
      debugPrint('Could not delete diary media: $error');
    }
  }
}
