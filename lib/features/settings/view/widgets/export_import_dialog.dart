import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:file_selector/file_selector.dart'
    show XTypeGroup, getSaveLocation;
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../diary/viewmodel/diary_view_model.dart';
import '../../../../services/export_import_service.dart';
import '../../../../services/storage_service.dart';

class ExportImportDialog extends StatefulWidget {
  const ExportImportDialog({super.key});

  @override
  State<ExportImportDialog> createState() => _ExportImportDialogState();
}

class _ExportImportDialogState extends State<ExportImportDialog> {
  ExportImportService get _service => context.read<ExportImportService>();
  bool _isLoading = false;
  double _progress = 0.0;
  String _statusMessage = '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;

    return PopScope(
      canPop: !_isLoading,
      child: AlertDialog(
        title: const Text('Export & Import'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Text(
                'Export creates a portable backup package containing your videos, thumbnails, and app data. You can restore it at any time.',
                style: textTheme.bodyMedium,
              ),
              _InfoCard(
                icon: Icons.inventory_2_outlined,
                text: 'Backup includes: videos, thumbnails, ratings, moods, daily notes, and app settings.',
                backgroundColor: colorScheme.primaryContainer.withValues(
                  alpha: 0.4,
                ),
                foregroundColor: colorScheme.onPrimaryContainer,
              ),
              _InfoCard(
                icon: Icons.merge_type_rounded,
                text: 'During Import: You can choose to merge backup with existing entries or completely replace them.',
                backgroundColor: colorScheme.secondaryContainer.withValues(
                  alpha: 0.4,
                ),
                foregroundColor: colorScheme.onSecondaryContainer,
              ),
              if (_isLoading)
                _ProgressSection(
                  progress: _progress,
                  statusMessage: _statusMessage,
                )
              else
                _ActionButtonsSection(
                  onExport: _handleExport,
                  onImport: _handleImport,
                  onClearAll: _handleClearAll,
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _isLoading ? null : () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _handleExport() => _runOperation(
    'Preparing backup...',
    'Export error',
    () async {
      final backup = _service;
      final timestamp = DateTime.now()
          .toIso8601String()
          .replaceAll(':', '-')
          .split('.')
          .first;
      final fileName = 'video_diary_backup_$timestamp.vdbackup';
      final directory = await getTemporaryDirectory();
      final path = await backup.exportData(
        p.join(directory.path, fileName),
        onProgress: _reportProgress,
      );
      if (!mounted) return;

      if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
        final location = await getSaveLocation(
          suggestedName: fileName,
          acceptedTypeGroups: const [
            XTypeGroup(label: 'Backup files', extensions: ['vdbackup', 'zip']),
          ],
        );
        if (location != null && location.path.isNotEmpty) {
          await _saveBackup(File(path), File(location.path));
          _complete('? Backup saved: ${location.path}');
          return;
        }
      }

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(path)],
          text: 'Video Diary Backup ($fileName)',
        ),
      );
      _complete('? Backup created and ready to share/save.');
    },
  );

  Future<void> _handleImport() =>
      _runOperation('Reading backup file...', 'Import error', () async {
        final backup = _service;
        final storage = context.read<StorageService>();
        final diary = context.read<DiaryViewModel>();
        final selected = await FilePicker.pickFile(
          type: FileType.custom,
          allowedExtensions: const ['vdbackup', 'zip'],
        );
        if (selected == null || !mounted) return;

        final mode = await showDialog<_ImportChoice>(
          context: context,
          builder: (_) => const _ImportModeDialog(),
        );
        if (mode == null || mode == _ImportChoice.cancel) return;

        final temporary = await (await getTemporaryDirectory()).createTemp(
          'diary-import-',
        );
        try {
          final file = await _selectedBackupFile(selected, temporary);
          final directory = await storage.getInternalDiaryFolder();
          final replace = mode == _ImportChoice.replace;
          final count = await backup.importData(
            file,
            directory.path,
            replaceExisting: replace,
            onProgress: _reportProgress,
          );
          await diary.load();
          _complete(
            replace
                ? '? Old data replaced! $count videos imported.'
                : '? $count videos successfully merged.',
          );
        } finally {
          await _deleteTemporaryDirectory(temporary);
        }
      });

  Future<File> _selectedBackupFile(
    PlatformFile selection,
    Directory temporary,
  ) async {
    final path = selection.path;
    if (path != null && path.isNotEmpty && await File(path).exists()) {
      return File(path);
    }

    final file = File(p.join(temporary.path, 'backup.vdbackup'));
    await _copy(
      selection.readAsByteStream(),
      file,
      total: selection.lengthSync(),
      onProgress: (fraction) =>
          _reportProgress(0.01 + 0.04 * fraction, 'Reading backup file...'),
    );
    return file;
  }

  Future<void> _saveBackup(File source, File destination) async {
    if (p.equals(p.absolute(source.path), p.absolute(destination.path))) return;
    await destination.parent.create(recursive: true);
    final temporary = await destination.parent.createTemp(
      '.video-diary-backup-',
    );
    try {
      final partial = File(p.join(temporary.path, 'backup.vdbackup'));
      await _copy(
        source.openRead(),
        partial,
        total: await source.length(),
        onProgress: (fraction) =>
            _reportProgress(fraction, 'Saving backup file...'),
      );
      await partial.rename(destination.path);
    } finally {
      await _deleteTemporaryDirectory(temporary);
    }
    try {
      await source.delete();
    } on FileSystemException catch (error) {
      debugPrint('Could not remove temporary backup: $error');
    }
  }

  Future<void> _copy(
    Stream<List<int>> bytes,
    File destination, {
    required int? total,
    required ValueChanged<double> onProgress,
  }) async {
    var copied = 0;
    final sink = destination.openWrite();
    try {
      await sink.addStream(
        bytes.map((chunk) {
          copied += chunk.length;
          if (total != null && total > 0) {
            onProgress((copied / total).clamp(0.0, 1.0));
          }
          return chunk;
        }),
      );
    } finally {
      await sink.close();
    }
  }

  Future<void> _deleteTemporaryDirectory(Directory directory) async {
    try {
      await directory.delete(recursive: true);
    } on FileSystemException catch (error) {
      debugPrint('Could not remove temporary backup directory: $error');
    }
  }

  Future<void> _handleClearAll() =>
      _runOperation('Clearing all data...', 'Error', () async {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (BuildContext dialogContext) => AlertDialog(
            title: const Text('⚠️ Clear All Data?'),
            content: const Text(
              'This will permanently DELETE all your recorded videos, thumbnails, ratings, moods, and streak history.\n\nThis action cannot be undone!',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.error,
                  foregroundColor: Theme.of(dialogContext).colorScheme.onError,
                ),
                child: const Text('Clear All'),
              ),
            ],
          ),
        );

        if (confirmed != true || !mounted) return;
        final success = await context.read<DiaryViewModel>().clearAll();
        if (!success) throw StateError('Failed to clear data.');
        _complete('? All data cleared!');
      });

  Future<void> _runOperation(
    String status,
    String errorLabel,
    Future<void> Function() operation,
  ) async {
    if (_isLoading) return;
    setState(() {
      _isLoading = true;
      _progress = 0;
      _statusMessage = status;
    });
    try {
      await operation();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$errorLabel: $error'),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _reportProgress(double progress, String status) {
    if (!mounted) return;
    setState(() {
      _progress = progress.clamp(0.0, 1.0);
      _statusMessage = status;
    });
  }

  void _complete(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    messenger.showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 4)),
    );
  }
}

enum _ImportChoice { replace, merge, cancel }

class _ImportModeDialog extends StatelessWidget {
  const _ImportModeDialog();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;

    return AlertDialog(
      title: const Text('Import Options'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text(
            'How would you like to restore this backup?',
            style: textTheme.bodyMedium,
          ),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).pop(_ImportChoice.merge),
            icon: const Icon(Icons.add_circle_outline_rounded),
            label: const Text('Merge with Existing Data'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(context).pop(_ImportChoice.replace),
            icon: const Icon(Icons.warning_amber_rounded),
            label: const Text('Replace All Existing Data'),
            style: FilledButton.styleFrom(
              backgroundColor: colorScheme.error,
              foregroundColor: colorScheme.onError,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(_ImportChoice.cancel),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}

class _InfoCard extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color backgroundColor;
  final Color foregroundColor;

  const _InfoCard({
    required this.icon,
    required this.text,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Icon(icon, size: 20, color: foregroundColor),
          Expanded(
            child: Text(
              text,
              style: textTheme.bodySmall?.copyWith(color: foregroundColor),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProgressSection extends StatelessWidget {
  final double progress;
  final String statusMessage;

  const _ProgressSection({required this.progress, required this.statusMessage});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        LinearProgressIndicator(
          value: progress.clamp(0.0, 1.0),
          borderRadius: BorderRadius.circular(4),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                statusMessage,
                style: textTheme.bodySmall,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Text(
              '${(progress * 100).toInt()}%',
              style: textTheme.bodySmall?.copyWith(fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ],
    );
  }
}

class _ActionButtonsSection extends StatelessWidget {
  final VoidCallback onExport;
  final VoidCallback onImport;
  final VoidCallback onClearAll;

  const _ActionButtonsSection({
    required this.onExport,
    required this.onImport,
    required this.onClearAll,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        FilledButton.icon(
          onPressed: onExport,
          icon: const Icon(Icons.download_rounded),
          label: const Text('Export Backup'),
        ),
        OutlinedButton.icon(
          onPressed: onImport,
          icon: const Icon(Icons.upload_rounded),
          label: const Text('Import Backup'),
        ),
        TextButton.icon(
          onPressed: onClearAll,
          icon: const Icon(Icons.delete_sweep_rounded),
          label: const Text('Clear All Data'),
          style: TextButton.styleFrom(foregroundColor: colorScheme.error),
        ),
      ],
    );
  }
}
