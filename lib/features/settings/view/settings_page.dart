import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/navigation/app_routes.dart';
import '../../diary/viewmodel/diary_view_model.dart';
import 'privacy_policy_webview_page.dart';
import 'widgets/mood_management_bottom_sheet.dart';
import 'widgets/export_import_dialog.dart';
import 'widgets/reminder_settings_tile.dart';
import 'widgets/settings_section.dart';

class SettingsPage extends StatelessWidget {
  static const route = '/settings';
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final moodCount = context.select(
      (DiaryViewModel diary) => diary.availableMoods.length,
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Settings',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          SettingsSection(
            title: 'Preferences',
            children: [
              const ReminderSettingsTile(),
              SettingsTile(
                icon: Icons.emoji_emotions_rounded,
                iconColor: Colors.tealAccent,
                title: 'Mood Library',
                subtitle: '$moodCount moods available',
                onTap: () {
                  showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (context) => const MoodManagementBottomSheet(),
                  );
                },
              ),
            ],
          ),

          SettingsSection(
            title: 'Data & Privacy',
            children: [
              SettingsTile(
                icon: Icons.cloud_sync_rounded,
                iconColor: Colors.greenAccent,
                title: 'Export & Import Data',
                subtitle: 'Backup your data or restore from another device',
                onTap: () {
                  showDialog(
                    context: context,
                    barrierDismissible: false,
                    builder: (context) => const ExportImportDialog(),
                  );
                },
              ),
              SettingsTile(
                icon: Icons.privacy_tip_rounded,
                iconColor: Colors.purpleAccent,
                title: 'Privacy Policy',
                subtitle: 'View our privacy policy',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => const PrivacyPolicyWebViewPage(),
                    ),
                  );
                },
              ),
            ],
          ),

          SettingsSection(
            title: 'About',
            children: [
              SettingsTile(
                icon: Icons.code_rounded,
                iconColor: Colors.grey,
                title: 'GitHub',
                subtitle: 'View source code on GitHub',
                trailing: const Icon(
                  Icons.open_in_new_rounded,
                  color: Colors.grey,
                  size: 20,
                ),
                onTap: () async {
                  final uri = Uri.parse(
                    'https://github.com/kargalar/video_diary',
                  );
                  if (await canLaunchUrl(uri)) {
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  }
                },
              ),
              if (kDebugMode)
                SettingsTile(
                  icon: Icons.bug_report_rounded,
                  iconColor: Colors.redAccent,
                  title: 'Debug',
                  subtitle: 'Test notifications and diagnostics',
                  onTap: () {
                    AppRoutes.goToDebug(context);
                  },
                ),
            ],
          ),
          const SizedBox(height: 16),
          const Center(
            child: Text(
              'Version 1.2.6+22',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ),
        ],
      ),
    );
  }
}
