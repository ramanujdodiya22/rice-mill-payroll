import '../../core/utils/date_utils.dart';
import '../widgets/adaptive_layout.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/app_constants.dart';
import '../../core/errors/app_exceptions.dart';
import '../../domain/services/update_checker_service.dart';
import '../providers/app_providers.dart';

class BackupSettingsScreen extends ConsumerStatefulWidget {
  const BackupSettingsScreen({super.key});

  @override
  ConsumerState<BackupSettingsScreen> createState() =>
      _BackupSettingsScreenState();
}

class _BackupSettingsScreenState extends ConsumerState<BackupSettingsScreen> {
  final _millNameCtrl = TextEditingController();
  final _currencyCtrl = TextEditingController();
  bool _initialized = false;
  String? _statusMessage;

  @override
  void dispose() {
    _millNameCtrl.dispose();
    _currencyCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveGeneralSettings() async {
    await ref.read(settingsRepositoryProvider).updateSettings(
          millName: _millNameCtrl.text.trim().isEmpty
              ? 'Sri Lakshmi Rice Mill'
              : _millNameCtrl.text.trim(),
          currencySymbol: _currencyCtrl.text.trim().isEmpty
              ? '₹'
              : _currencyCtrl.text.trim(),
        );
    triggerDataRefresh(ref);
    _showSnack('Settings saved.');
  }

  Future<void> _pickBackupFolder() async {
    final dir = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'Select Backup Destination Folder (Local / External / USB)',
    );
    if (dir == null) return;
    await ref
        .read(settingsRepositoryProvider)
        .updateSettings(backupDirectoryPath: dir);
    triggerDataRefresh(ref);
    _showSnack('Backup folder updated to $dir');
  }

  Future<void> _createManualBackup() async {
    try {
      final path = await ref.read(backupRepositoryProvider).createBackup();
      setState(() => _statusMessage = 'Backup created: $path');
      _showSnack('Backup created successfully.');
    } catch (e) {
      _showSnack('Backup failed: $e', isError: true);
    }
  }

  Future<void> _restoreFromFile() async {
    final result = await FilePicker.platform.pickFiles(
      dialogTitle: 'Select SQLite Backup File to Restore',
      type: FileType.custom,
      allowedExtensions: ['sqlite', 'db'],
    );
    if (result == null || result.files.single.path == null) return;
    final path = result.files.single.path!;

    final backupRepo = ref.read(backupRepositoryProvider);
    final validation = await backupRepo.validateBackupFile(path);
    if (!validation.isValid) {
      _showSnack(
        validation.errorMessage ?? 'Invalid backup file.',
        isError: true,
      );
      return;
    }

    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restore backup?'),
        content: Text(
          'Backup validated successfully!\n'
          '• Schema Version: ${validation.schemaVersion}\n'
          '• Workers: ${validation.workerCount}\n'
          '• Daily Records: ${validation.dailyRecordCount}\n\n'
          'A pre-restore safety backup of your current database will be created automatically before restoring.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Create Safety Backup & Restore'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      final safetyPath = await backupRepo.restoreFromBackup(path);
      triggerDataRefresh(ref);
      setState(
        () => _statusMessage =
            'Restored from $path. Pre-restore safety backup saved at $safetyPath',
      );
      _showSnack('Database restored safely.');
    } on AppException catch (e) {
      _showSnack(e.message, isError: true);
    }
  }

  Future<void> _clearSampleData() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete sample data?'),
        content: const Text(
          'This removes all sample daily work entries, attendance, advances, settlements, and audit logs while keeping your Work Rates and 36 Workers ready for production.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Clear Sample Data'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    await ref.read(settingsRepositoryProvider).clearSampleDataAndStartFresh();
    triggerDataRefresh(ref);
    _showSnack('Sample data cleared. Ready for production!');
  }

  Future<void> _checkForUpdates() async {
    try {
      final updater = ref.read(updateCheckerServiceProvider);
      final info = await updater.checkForUpdates();
      if (!mounted) return;

      var isUpdating = false;
      var progress = 0.0;
      var stageText = 'Preparing update...';
      String? updateError;
      String? manualInstallerPath;

      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            scrollable: true,
            title: Text(
              info.isUpdateAvailable
                  ? 'Update Available: v${info.latestVersion}'
                  : 'You are up to date (v${info.currentVersion})',
            ),
            content: SizedBox(
              width: (MediaQuery.sizeOf(ctx).width * .45).clamp(460.0, 720.0).toDouble(),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    info.isUpdateAvailable
                        ? 'A newer version (v${info.latestVersion}) is ready. The app will back up your SQLite database, verify the installer checksum, and run the silent Inno Setup upgrade.\n\n${info.releaseNotes ?? ''}'
                        : 'Latest GitHub release: v${info.latestVersion}\n${info.releaseNotes ?? ''}',
                  ),
                  if (isUpdating) ...[
                    const SizedBox(height: 16),
                    LinearProgressIndicator(value: progress > 0 ? progress : null),
                    const SizedBox(height: 6),
                    Text(
                      progress > 0 && progress < 1.0
                          ? '$stageText (${(progress * 100).toStringAsFixed(0)}%)'
                          : stageText,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                  if (updateError != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      updateError!,
                      style: const TextStyle(color: Colors.red, fontSize: 12),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: isUpdating ? null : () => Navigator.of(ctx).pop(),
                child: const Text('Close'),
              ),
              if (info.isUpdateAvailable)
                TextButton(
                  onPressed: isUpdating
                      ? null
                      : () async {
                          final url = Uri.parse(
                            info.downloadExeUrl ?? info.releaseUrl,
                          );
                          await launchUrl(url);
                        },
                  child: const Text('Manual Download'),
                ),
              if (manualInstallerPath != null && !isUpdating)
                OutlinedButton.icon(
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Run Installer Manually'),
                  onPressed: () async {
                    await launchUrl(Uri.file(manualInstallerPath!));
                  },
                ),
              if (info.isUpdateAvailable && info.downloadExeUrl != null)
                FilledButton.icon(
                  icon: const Icon(Icons.system_update_alt),
                  label: Text(
                    updateError != null ? 'Retry Update' : 'Update Now & Restart',
                  ),
                  onPressed: isUpdating
                      ? null
                      : () async {
                          setDialogState(() {
                            isUpdating = true;
                            progress = 0.0;
                            stageText = 'Starting update...';
                            updateError = null;
                          });
                          try {
                            final installerFile =
                                await updater.downloadAndVerifyInstaller(
                              info: info,
                              onProgress: (p) {
                                if (ctx.mounted) {
                                  setDialogState(() => progress = p);
                                }
                              },
                              onStageChanged: (s) {
                                if (ctx.mounted) {
                                  setDialogState(() => stageText = s);
                                }
                              },
                            );

                            final holder = ref.read(databaseHolderProvider);
                            final backupRepo = ref.read(backupRepositoryProvider);

                            var closeAttempted = false;
                            await updater.installVerifiedUpdate(
                              verifiedInstaller: installerFile,
                              createBackup: () => backupRepo.createBackup(),
                              prepareDatabaseForUpdate: () async {
                                await holder.db.customStatement(
                                  'PRAGMA wal_checkpoint(TRUNCATE);',
                                );
                                closeAttempted = true;
                                await holder.db.close();
                              },
                              restoreDatabaseAfterFailure: () async {
                                // If checkpointing failed before the close,
                                // the existing DB connection is still open.
                                if (closeAttempted) {
                                  await holder.reopen();
                                  ref.invalidate(activeDatabaseProvider);
                                }
                                triggerDataRefresh(ref);
                              },
                              onStageChanged: (s) {
                                if (ctx.mounted) {
                                  setDialogState(() {
                                    progress = 1.0;
                                    stageText = s;
                                  });
                                }
                              },
                            );
                          } on UpdateException catch (e) {
                            if (ctx.mounted) {
                              setDialogState(() {
                                isUpdating = false;
                                updateError = e.message;
                                manualInstallerPath = e.allowManualFallback
                                    ? e.downloadedInstallerPath
                                    : null;
                              });
                            }
                          } catch (e) {
                            if (ctx.mounted) {
                              setDialogState(() {
                                isUpdating = false;
                                updateError = 'Update failed: $e';
                              });
                            }
                          }
                        },
                ),
            ],
          ),
        ),
      );
    } catch (e) {
      _showSnack('Update check failed (offline?): $e', isError: true);
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? Colors.red.shade700 : Colors.green.shade700,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(appSettingsProvider);

    return settingsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
      data: (settings) {
        if (!_initialized) {
          _millNameCtrl.text = settings.millName;
          _currencyCtrl.text = settings.currencySymbol;
          _initialized = true;
        }

        return SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Backup, Recovery & Settings',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Mill Profile & Currency',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 12),
                      LayoutBuilder(builder: (context, bounds) {
                        final scale = AdaptiveLayout.fontScale(context);
                        final compact = bounds.maxWidth < 620 * scale;
                        return Wrap(
                        spacing: 12, runSpacing: 12,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          SizedBox(
                            width: compact ? bounds.maxWidth : bounds.maxWidth - 285 * scale,
                            child: TextField(
                              controller: _millNameCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Rice Mill Name',
                              ),
                            ),
                          ),
                          SizedBox(
                            width: compact ? bounds.maxWidth : 165 * scale,
                            child: TextField(
                              controller: _currencyCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Currency Symbol',
                              ),
                            ),
                          ),
                          FilledButton(
                            onPressed: _saveGeneralSettings,
                            child: const Text('Save'),
                          ),
                        ],
                        );
                      }),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Backup & Safe Restore',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Destination Folder: ${settings.backupDirectoryPath ?? "Default (Documents/RiceMillPayrollBackups)"}',
                      ),
                      const SizedBox(height: 8),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Back up every day'),
                        subtitle: Text(
                          'Last auto-backup: ${AppDateUtils.displayDates(settings.lastAutoBackupDate ?? "Not yet run")}',
                        ),
                        value: settings.autoDailyBackupEnabled,
                        onChanged: (val) async {
                          await ref
                              .read(settingsRepositoryProvider)
                              .updateSettings(autoDailyBackupEnabled: val);
                          triggerDataRefresh(ref);
                        },
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            icon: const Icon(Icons.folder_open),
                            label: const Text('Choose Backup Folder'),
                            onPressed: _pickBackupFolder,
                          ),
                          FilledButton.icon(
                            icon: const Icon(Icons.backup),
                            label: const Text('Create Backup Now'),
                            onPressed: _createManualBackup,
                          ),
                          OutlinedButton.icon(
                            icon: const Icon(Icons.restore),
                            label: const Text('Check and Restore Backup'),
                            onPressed: _restoreFromFile,
                          ),
                        ],
                      ),
                      if (_statusMessage != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          _statusMessage!,
                          style: TextStyle(color: Colors.green.shade800),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 12,
                    runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Production Readiness & App Updates',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            'Version ${AppConstants.appVersion} • GitHub Repo: ${AppConstants.githubOwner}/${AppConstants.githubRepo}',
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          if (settings.hasSampleData)
                            OutlinedButton.icon(
                              icon: const Icon(
                                Icons.cleaning_services,
                                color: Colors.red,
                              ),
                              label: const Text(
                                'Clear Sample Data / Start Fresh',
                              ),
                              onPressed: _clearSampleData,
                            ),
                          OutlinedButton.icon(
                            icon: const Icon(Icons.system_update_alt),
                            label: const Text('Check for Updates'),
                            onPressed: _checkForUpdates,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
