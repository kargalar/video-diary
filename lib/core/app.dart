import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../features/diary/viewmodel/diary_view_model.dart';
import '../features/settings/viewmodel/settings_view_model.dart';
import 'app_theme.dart';
import 'di/app_dependencies.dart';
import 'navigation/app_routes.dart';

class VideoDiaryApp extends StatelessWidget {
  const VideoDiaryApp({super.key, required this.dependencies});

  final AppDependencies dependencies;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider.value(value: dependencies.backupService),
        Provider.value(value: dependencies.storageService),
        Provider.value(value: dependencies.videoService),
        ChangeNotifierProvider(
          create: (_) => SettingsViewModel(
            dependencies.settingsRepository,
            dependencies.notificationService,
          )..load(),
        ),
        ChangeNotifierProvider(
          create: (_) => DiaryViewModel(
            dependencies.diaryRepository,
            dependencies.settingsRepository,
            dependencies.dayDataRepository,
            dependencies.moodRepository,
            dependencies.notificationService,
            dependencies.storageService,
          )..load(),
        ),
        ChangeNotifierProvider.value(
          value: dependencies.recording.recordViewModel,
        ),
      ],
      child: MaterialApp(
        title: 'Video Diary',
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: ThemeMode.dark,
        routes: AppRoutes.routes,
        onGenerateRoute: AppRoutes.onGenerateRoute,
      ),
    );
  }
}
