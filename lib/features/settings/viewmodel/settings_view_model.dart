import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../services/notification_service.dart';
import '../data/settings_repository.dart';
import '../model/settings.dart';

class SettingsViewModel extends ChangeNotifier {
  final SettingsRepository _repo;
  final NotificationService _notifier;

  SettingsModel _state = SettingsModel.def;
  SettingsModel get state => _state;
  late final StreamSubscription<SettingsModel> _settingsChanges;
  bool _disposed = false;

  SettingsViewModel(this._repo, this._notifier) {
    _settingsChanges = _repo.onSettingsChanged.listen(_publish);
  }

  Future<void> load() async => _publish(await _repo.load());

  void _publish(SettingsModel settings) {
    if (_disposed) return;
    _state = settings;
    notifyListeners();
  }

  Future<bool> markNotificationPromptShown() async {
    if (_state.hasShownNotificationPrompt) return false;
    await _repo.save(_state.copyWith(hasShownNotificationPrompt: true));
    return true;
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_settingsChanges.cancel());
    super.dispose();
  }

  Future<void> setReminder(int hour, int minute) async {
    _state = _state.copyWith(reminderHour: hour, reminderMinute: minute);
    await _repo.save(_state);

    // Only schedule if enabled
    if (_state.reminderEnabled) {
      await _requestNotificationPermission();
      await _notifier.init();
      await _notifier.scheduleWeeklyNotifications(hour, minute);
    }
  }

  Future<bool> setReminderEnabled(bool enabled) async {
    // Check permission when enabling
    if (enabled) {
      final hasPermission = await _requestNotificationPermission();
      if (!hasPermission) {
        // Permission denied, open settings
        await openAppSettings();
        return false;
      }

      // Schedule notification
      await _notifier.init();
      await _notifier.scheduleWeeklyNotifications(
        _state.reminderHour,
        _state.reminderMinute,
      );
    } else {
      // Disable notifications
      await _notifier.cancelAll();
    }

    _state = _state.copyWith(reminderEnabled: enabled);
    await _repo.save(_state);
    return true;
  }

  Future<bool> _requestNotificationPermission() async {
    final p = await Permission.notification.request();
    return p.isGranted || p.isLimited;
  }

  /// Test method for debug mode - sends a test notification immediately
  Future<void> sendTestNotification() async {
    try {
      await _notifier.init();
      await _notifier.sendTestNotification();
    } catch (e) {
      debugPrint('Error sending test notification: $e');
    }
  }

  /// Test method for debug mode - schedules a test notification for 5 seconds from now
  Future<void> scheduleTestNotificationIn5Seconds() async {
    try {
      await _notifier.init();
      await _notifier.scheduleTestNotificationIn5Seconds();
    } catch (e) {
      debugPrint('Error scheduling test notification: $e');
    }
  }

  /// Get diagnostic information about notifications
  Future<Map<String, dynamic>> getDiagnostics() async {
    return await _notifier.diagnostics();
  }
}
