import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../viewmodel/settings_view_model.dart';
import 'settings_section.dart';

class ReminderSettingsTile extends StatelessWidget {
  const ReminderSettingsTile({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsViewModel>().state;
    final time = TimeOfDay(
      hour: settings.reminderHour,
      minute: settings.reminderMinute,
    );
    final dark = Theme.of(context).brightness == Brightness.dark;

    return SettingsTile(
      icon: Icons.notifications_active_rounded,
      iconColor: Colors.orangeAccent,
      title: 'Daily Reminder',
      subtitle: settings.reminderEnabled
          ? 'Daily notifications at ${time.format(context)}'
          : 'Daily notifications are off',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (settings.reminderEnabled) ...[
            ElevatedButton(
              onPressed: () => _pickTime(context, time),
              style: ElevatedButton.styleFrom(
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                minimumSize: const Size(50, 32),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                backgroundColor: dark ? Colors.white12 : Colors.black12,
                foregroundColor: dark ? Colors.white : Colors.black,
              ),
              child: Text(
                time.format(context),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
          Transform.scale(
            scale: 0.9,
            child: CupertinoSwitch(
              activeTrackColor: Colors.orangeAccent,
              value: settings.reminderEnabled,
              onChanged: (enabled) => _toggleReminder(context, enabled),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickTime(BuildContext context, TimeOfDay initialTime) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: initialTime,
      builder: (context, child) {
        final theme = Theme.of(context);
        return Theme(
          data: theme.copyWith(
            timePickerTheme: TimePickerThemeData(
              backgroundColor: theme.brightness == Brightness.dark
                  ? const Color(0xFF242424)
                  : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked == null || !context.mounted) return;
    await context.read<SettingsViewModel>().setReminder(
      picked.hour,
      picked.minute,
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Reminder time updated')));
    }
  }

  Future<void> _toggleReminder(BuildContext context, bool enabled) async {
    final changed = await context.read<SettingsViewModel>().setReminderEnabled(
      enabled,
    );
    if (!changed && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Notification permission required. Please grant permission in app settings.',
          ),
        ),
      );
    }
  }
}
