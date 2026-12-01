import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../../../../core/navigation/app_routes.dart';
import '../../model/diary_entry_edit.dart';
import '../../viewmodel/diary_view_model.dart';
import '../../viewmodel/record_view_model.dart';
import '../../../settings/viewmodel/settings_view_model.dart';
import '../../../../services/video_review_service.dart';
import 'video_edit_bottom_sheet.dart';

class RecordFab extends StatelessWidget {
  const RecordFab({super.key});

  Future<void> _record(BuildContext context) async {
    final diary = context.read<DiaryViewModel>();
    final recording = context.read<RecordViewModel>();
    final hasPermissions = await recording.requestAndCheckPermissions();
    if (!context.mounted) return;
    if (!hasPermissions) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Camera and microphone permissions are required to record videos.',
            style: TextStyle(color: Colors.white),
          ),
          backgroundColor: Colors.orange,
          duration: const Duration(seconds: 4),
          action: SnackBarAction(
            label: 'Settings',
            onPressed: openAppSettings,
            textColor: Colors.white,
          ),
        ),
      );
      return;
    }

    final path = await AppRoutes.goToRecord(context);
    if (path == null || !context.mounted) return;

    final result = await showModalBottomSheet<VideoEditResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      isDismissible: true,
      enableDrag: false,
      builder: (context) => SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: const VideoEditBottomSheet(
          currentTitle: '',
          currentMoods: [],
          isNewVideo: true,
        ),
      ),
    );
    if (result == null) return;
    if (result.discard) {
      await diary.deleteByPath(path);
      return;
    }

    final edit = result.edit;
    if (edit != null) {
      await diary.editEntry(
        path,
        DiaryEntryEdit(
          title: edit.title,
          description: edit.description,
          rating: edit.rating,
          moods: edit.moods,
        ),
      );
    }

    if (!context.mounted) return;
    await _offerDailyReminders(context);
    if (context.mounted) {
      await VideoReviewService().incrementVideoCountAndRequestReview();
    }
  }

  Future<void> _offerDailyReminders(BuildContext context) async {
    final settings = context.read<SettingsViewModel>();
    if (!await settings.markNotificationPromptShown() || !context.mounted) {
      return;
    }

    final wantNotifications = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Daily Reminders'),
        content: const Text(
          'Would you like to receive daily reminders to record your video?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not Now'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.blue),
            child: const Text('Enable'),
          ),
        ],
      ),
    );
    if (wantNotifications == true && context.mounted) {
      AppRoutes.goToSettings(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: const ValueKey('record_fab'),
      onTap: () => _record(context),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.primary,
          borderRadius: BorderRadius.circular(30),
          border: Border.all(
            color: Theme.of(context).colorScheme.onPrimary
                .withValues(alpha: 0.08),
          ),
          boxShadow: [
            BoxShadow(
              color: Theme.of(context).colorScheme.primary
                  .withValues(alpha: 0.2),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.videocam_rounded,
              color: Theme.of(context).colorScheme.onPrimary,
              size: 22,
            ),
            const SizedBox(width: 8),
            Text(
              'Record',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onPrimary,
                fontWeight: FontWeight.w600,
                fontSize: 15,
                letterSpacing: 0.3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
