import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../features/diary/model/diary_day.dart';

class NotificationService {
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _initialization;
  bool _initialized = false;

  static const _channelId = 'daily_video_diary_v2';
  static const _channelName = 'Daily Reminder';
  static const _channelDescription =
      'Daily reminder to record your video diary';
  static const _lastRecordedDayKey = 'last_recorded_day';
  static const _firstReminderId = 1001;
  static const _daysToSchedule = 7;
  static const _scheduledTestId = 9998;
  static const _immediateTestId = 9999;

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  Future<void> init() => _initialization ??= _initialize().onError((
    Object error,
    StackTrace stackTrace,
  ) {
    _initialization = null;
    Error.throwWithStackTrace(error, stackTrace);
  });

  Future<void> _initialize() async {
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(),
        windows: WindowsInitializationSettings(
          appName: 'Video Diary',
          appUserModelId: 'app.videodiary',
          guid: 'e0e87d60-3b0f-4ff2-8d85-0a9c8ebdb5a9',
        ),
      ),
    );
    await _android?.createNotificationChannel(
      const AndroidNotificationChannel(
        _channelId,
        _channelName,
        description: _channelDescription,
        importance: Importance.max,
      ),
    );

    tz.initializeTimeZones();
    try {
      final timezone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(timezone.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.UTC);
    }
    _initialized = true;
  }

  Future<void> updateLastRecordedDay(DateTime? day) async {
    final preferences = await SharedPreferences.getInstance();
    if (day == null) {
      await preferences.remove(_lastRecordedDayKey);
    } else {
      await preferences.setString(_lastRecordedDayKey, day.toIso8601String());
    }
  }

  Future<void> rescheduleIfNeeded(bool enabled, int hour, int minute) async {
    if (enabled) {
      await scheduleWeeklyNotifications(hour, minute);
    } else {
      await cancelAll();
    }
  }

  Future<void> scheduleWeeklyNotifications(int hour, int minute) async {
    await init();
    await _ensureAndroidPermissions();

    for (var day = 0; day < _daysToSchedule; day++) {
      await _plugin.cancel(id: _firstReminderId + day);
    }

    final now = tz.TZDateTime.now(tz.local);
    final preferences = await SharedPreferences.getInstance();
    final lastRecorded = DateTime.tryParse(
      preferences.getString(_lastRecordedDayKey) ?? '',
    );
    final recordedToday =
        lastRecorded != null && diaryDay(lastRecorded) == diaryDay(now);

    for (var day = 0; day < _daysToSchedule; day++) {
      if (day == 0 && recordedToday) continue;
      final scheduled = tz.TZDateTime(
        tz.local,
        now.year,
        now.month,
        now.day + day,
        hour,
        minute,
      );
      if (!scheduled.isAfter(now)) continue;

      try {
        await _schedule(
          id: _firstReminderId + day,
          title: 'Video Diary',
          body: "Don't forget to record today's video",
          date: scheduled,
        );
      } catch (error) {
        debugPrint('Could not schedule diary reminder: $error');
      }
    }
  }

  Future<void> cancelTodayNotification() =>
      _plugin.cancel(id: _firstReminderId);

  Future<void> cancelAll() async {
    await init();
    await _plugin.cancelAll();
  }

  Future<void> scheduleTestNotificationIn5Seconds() async {
    await init();
    await _ensureAndroidPermissions();
    await _plugin.cancel(id: _scheduledTestId);
    await _schedule(
      id: _scheduledTestId,
      title: 'Video Diary Test (Scheduled)',
      body: 'This notification was scheduled for 5 seconds from now',
      date: tz.TZDateTime.now(tz.local).add(const Duration(seconds: 5)),
    );
  }

  Future<void> sendTestNotification() async {
    await init();
    await _ensureAndroidPermissions();
    await _plugin.show(
      id: _immediateTestId,
      title: 'Video Diary Test',
      body: 'This is a test notification. Your daily reminders are working!',
      notificationDetails: _details(),
    );
  }

  Future<void> _schedule({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime date,
  }) async {
    Future<void> scheduleWith(AndroidScheduleMode mode) =>
        _plugin.zonedSchedule(
          id: id,
          title: title,
          body: body,
          scheduledDate: date,
          notificationDetails: _details(fullScreen: true),
          androidScheduleMode: mode,
        );

    try {
      await scheduleWith(AndroidScheduleMode.exact);
    } catch (_) {
      await scheduleWith(AndroidScheduleMode.inexact);
    }
  }

  NotificationDetails _details({bool fullScreen = false}) =>
      NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDescription,
          importance: Importance.max,
          priority: Priority.high,
          fullScreenIntent: fullScreen,
        ),
        iOS: const DarwinNotificationDetails(),
        windows: const WindowsNotificationDetails(),
      );

  Future<Map<String, dynamic>> diagnostics() async {
    bool? enabled;
    try {
      enabled = await _android?.areNotificationsEnabled();
    } catch (error) {
      debugPrint('Could not read notification permissions: $error');
    }
    return {
      'initialized': _initialized,
      'timezone': tz.local.name,
      'androidNotificationsEnabled': enabled,
      'channelId': _channelId,
    };
  }

  Future<void> _ensureAndroidPermissions() async {
    try {
      await _android?.requestNotificationsPermission();
      await _android?.requestExactAlarmsPermission();
    } catch (error) {
      debugPrint('Could not request notification permissions: $error');
    }
  }
}
