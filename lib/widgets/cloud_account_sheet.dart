import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../services/app_icon_service.dart';
import '../state/app_state.dart';

/// Clean Google Sign-In + Personal Google Drive Backup + Offline Local File Backup sheet.
class CloudAccountSheet extends StatefulWidget {
  final AppState appState;

  const CloudAccountSheet({super.key, required this.appState});

  static Future<void> show(BuildContext context, AppState appState) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CloudAccountSheet(appState: appState),
    );
  }

  @override
  State<CloudAccountSheet> createState() => _CloudAccountSheetState();
}

class _CloudAccountSheetState extends State<CloudAccountSheet> {
  String? _activeAction; // 'backup', 'restore', 'signin', 'local_export', 'local_import'
  String? _statusMessage;
  bool _isError = false;

  bool get _busy => _activeAction != null;

  Future<void> _runAction(
    String actionKey,
    Future<String> Function() task,
  ) async {
    setState(() {
      _activeAction = actionKey;
      _statusMessage = null;
      _isError = false;
    });
    try {
      final msg = await task();
      if (!mounted) return;
      setState(() {
        _statusMessage = msg;
        _isError = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage = e.toString().replaceFirst('Exception: ', '');
        _isError = true;
      });
    } finally {
      if (mounted) setState(() => _activeAction = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.appState,
      builder: (context, _) {
        final account = widget.appState.googleAccount;
        final prefs = widget.appState.prefs;
        final colorScheme = Theme.of(context).colorScheme;

        return Container(
          decoration: BoxDecoration(
            color: Color(prefs.themePreset.cardHex).withOpacity(0.97),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(color: Theme.of(context).dividerColor),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.cloud_done_outlined, color: colorScheme.primary),
                    const SizedBox(width: 10),
                    const Text(
                      'Backup & Restore',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                if (account != null) ...[
                  if (widget.appState.pendingDriveConflict != null) ...[
                    Builder(builder: (ctx) {
                      final cloud = widget.appState.pendingDriveConflict!;
                      final localWorks = widget.appState.novels.length;
                      final localWords = widget.appState.totalStudioWords;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF59E0B).withOpacity(0.12),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: const Color(0xFFF59E0B).withOpacity(0.45),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.sync_problem_rounded,
                                    size: 18, color: Color(0xFFF59E0B)),
                                SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Multi-Device Sync Diff Detected',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'This Device: $localWorks works · $localWords words\n'
                              'Google Drive: ${cloud.novels.length} works · ${cloud.totalWords} words',
                              style: const TextStyle(fontSize: 12, height: 1.4),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                FilledButton(
                                  onPressed: _busy
                                      ? null
                                      : () => _runAction(
                                            'merge',
                                            () => widget.appState.resolveDriveConflict(
                                                DriveConflictChoice.mergeBoth),
                                          ),
                                  child: const Text('Merge Both',
                                      style: TextStyle(fontSize: 12)),
                                ),
                                OutlinedButton(
                                  onPressed: _busy
                                      ? null
                                      : () => _runAction(
                                            'cloud',
                                            () => widget.appState.resolveDriveConflict(
                                                DriveConflictChoice.restoreCloud),
                                          ),
                                  child: const Text('Restore Cloud',
                                      style: TextStyle(fontSize: 12)),
                                ),
                                TextButton(
                                  onPressed: _busy
                                      ? null
                                      : () => _runAction(
                                            'local',
                                            () => widget.appState.resolveDriveConflict(
                                                DriveConflictChoice.keepLocal),
                                          ),
                                  child: const Text('Keep Local',
                                      style: TextStyle(fontSize: 12)),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                  Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: colorScheme.primary,
                        child: Text(
                          account.displayName.isNotEmpty
                              ? account.displayName[0].toUpperCase()
                              : 'G',
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                      title: Text(
                        account.displayName,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        account.lastBackupAt != null
                            ? '${account.email}\nLast backup: ${account.lastBackupAt!.toLocal().toString().substring(0, 16)}'
                            : account.email,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _runAction(
                              'backup',
                              () => widget.appState.backupToGoogleDrive(),
                            ),
                    icon: _activeAction == 'backup'
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.cloud_upload_outlined),
                    label: Text(
                      _activeAction == 'backup'
                          ? 'Backing up to Google Drive...'
                          : 'Back Up Now to Google Drive',
                    ),
                  ),
                  const SizedBox(height: 8),
                  FilledButton.tonalIcon(
                    onPressed: _busy
                        ? null
                        : () => _runAction(
                              'restore',
                              () => widget.appState.restoreFromGoogleDrive(),
                            ),
                    icon: _activeAction == 'restore'
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.cloud_download_outlined),
                    label: Text(
                      _activeAction == 'restore'
                          ? 'Restoring from Google Drive...'
                          : 'Restore Backup from Google Drive',
                    ),
                  ),
                  const SizedBox(height: 10),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Auto-Backup on Project Close',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text(
                      'Quietly syncs to Google Drive when closing any work (protected against blank-reinstall overwrites)',
                      style: TextStyle(fontSize: 11),
                    ),
                    value: widget.appState.prefs.autoDriveBackup,
                    onChanged: (v) {
                      widget.appState.updatePreferences(autoDriveBackup: v);
                      setState(() {});
                    },
                  ),
                  TextButton(
                    onPressed: _busy ? null : widget.appState.signOutGoogle,
                    child: const Text(
                      'Disconnect Google Account',
                      style: TextStyle(color: Colors.redAccent),
                    ),
                  ),
                ] else ...[
                  Text(
                    'Sign in with your Google Account to save a private backup inside your own Google Drive, or use Offline File Backup below to save a portable copy directly on your phone.',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.45,
                      color: colorScheme.onSurface.withOpacity(0.75),
                    ),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _runAction('signin', () async {
                              final autoMsg = await widget.appState.signInWithGoogle();
                              return autoMsg ??
                                  'Connected to Google Drive! Auto-sync is active.';
                            }),
                    icon: _activeAction == 'signin'
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.login_rounded),
                    label: const Text('Continue with Google'),
                  ),
                ],

                const Divider(height: 24),
                Text(
                  'Offline Safety Backup (.json)',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onSurface.withOpacity(0.75),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Export a complete backup file you can save to Downloads, Telegram, or Drive so uninstalling the app can never wipe your work.',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: colorScheme.onSurface.withOpacity(0.55),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _busy
                            ? null
                            : () => _runAction('local_export', () async {
                                  final path = await widget.appState
                                      .exportLocalBackupFile();
                                  await AppIconService.shareFile(
                                    path,
                                    text: "Writer's Craft Library Backup (.json)",
                                  );
                                  return 'Backup file exported! Save it to Files, Drive, or Telegram.';
                                }),
                        icon: const Icon(Icons.save_alt_rounded, size: 17),
                        label: const Text('Save File', style: TextStyle(fontSize: 12.5)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _busy
                            ? null
                            : () => _runAction('local_import', () async {
                                  final picked = await FilePicker.platform.pickFiles(
                                    type: FileType.custom,
                                    allowedExtensions: ['json'],
                                  );
                                  final path = picked?.files.single.path;
                                  if (path == null) {
                                    throw Exception('No backup file selected.');
                                  }
                                  return widget.appState
                                      .restoreFromLocalBackupFile(path);
                                }),
                        icon: const Icon(Icons.folder_open_rounded, size: 17),
                        label: const Text('Restore File', style: TextStyle(fontSize: 12.5)),
                      ),
                    ),
                  ],
                ),

                if (_statusMessage != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _isError
                          ? Colors.redAccent.withOpacity(0.14)
                          : colorScheme.primaryContainer.withOpacity(0.45),
                      borderRadius: BorderRadius.circular(12),
                      border: _isError
                          ? Border.all(color: Colors.redAccent.withOpacity(0.4))
                          : null,
                    ),
                    child: Text(
                      _statusMessage!,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: _isError ? Colors.redAccent.shade100 : null,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
