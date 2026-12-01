import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<Directory> createDiaryTestStorage() async {
  final root = await Directory.systemTemp.createTemp('video_diary_test_');
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(paths, (call) async => root.path);
  SharedPreferences.setMockInitialValues({});

  addTearDown(() async {
    await Hive.close();
    messenger.setMockMethodCallHandler(paths, null);
    await root.delete(recursive: true);
  });
  return root;
}
