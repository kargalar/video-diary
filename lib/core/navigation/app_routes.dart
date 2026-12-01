import 'package:flutter/material.dart';

import '../../features/diary/view/diary_page.dart';
import '../../features/diary/view/player_page.dart';
import '../../features/diary/view/recording_page.dart';
import '../../features/settings/view/debug_page.dart';
import '../../features/settings/view/settings_page.dart';

abstract final class AppRoutes {
  static final Map<String, WidgetBuilder> routes = {
    '/': (_) => const DiaryPage(),
  };

  static Route<dynamic>? onGenerateRoute(RouteSettings settings) {
    return switch (settings) {
      RouteSettings(
        name: PlayerPage.route,
        arguments: final PlayerPageArgs args,
      ) =>
        _slide<void>(settings, PlayerPage(args: args), const Offset(0, 1)),
      RouteSettings(name: RecordingPage.route) => PageRouteBuilder<String>(
        settings: settings,
        pageBuilder: (_, _, _) => const RecordingPage(),
        transitionsBuilder: (_, animation, _, child) => ScaleTransition(
          scale: animation.drive(CurveTween(curve: Curves.easeInOut)),
          child: child,
        ),
      ),
      RouteSettings(name: SettingsPage.route) => _slide<void>(
        settings,
        const SettingsPage(),
        const Offset(1, 0),
      ),
      RouteSettings(name: DebugPage.route) => _slide<void>(
        settings,
        const DebugPage(),
        const Offset(1, 0),
      ),
      _ => null,
    };
  }

  static Route<T> _slide<T>(RouteSettings settings, Widget page, Offset begin) {
    final position = Tween(
      begin: begin,
      end: Offset.zero,
    ).chain(CurveTween(curve: Curves.easeInOut));
    return PageRouteBuilder<T>(
      settings: settings,
      pageBuilder: (_, _, _) => page,
      transitionsBuilder: (_, animation, _, child) =>
          SlideTransition(position: animation.drive(position), child: child),
    );
  }

  static Future<void> goToSettings(BuildContext context) =>
      Navigator.pushNamed<void>(context, SettingsPage.route);

  static Future<String?> goToRecord(BuildContext context) =>
      Navigator.pushNamed<String>(context, RecordingPage.route);

  static Future<void> goToPlayer(BuildContext context, PlayerPageArgs args) =>
      Navigator.pushNamed<void>(context, PlayerPage.route, arguments: args);

  static Future<void> goToDebug(BuildContext context) =>
      Navigator.pushNamed<void>(context, DebugPage.route);
}
