import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../services/app_update_service.dart';
import '../services/kokoro_voice_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'about_creator_sheet.dart';
import 'anime_assistant_sheet.dart';
import 'author_profile_sheet.dart';
import 'cloud_account_sheet.dart';
import 'customize_studio_sheet.dart';
import 'pin_lock_overlay.dart';
import 'quote_card_sheet.dart';
import 'scratchpad_sheet.dart';
import 'shiori_memory_sheet.dart';
import 'trash_sheet.dart';

/// Unified Studio Settings & Creative Tools hub for Writer's Craft v${AppUpdateService.currentVersion}.
/// Holds Writing Heatmap, Quick Capture Scratchpad, Shareable Quote Cards,
/// Customization, Cloud & Portable Backups, Security, Shiori Tour, and Updates.
class StudioSettingsSheet extends StatefulWidget {
  final AppState appState;

  const StudioSettingsSheet({super.key, required this.appState});

  static Future<void> show(BuildContext context, AppState appState) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => StudioSettingsSheet(appState: appState),
    );
  }

  @override
  State<StudioSettingsSheet> createState() => _StudioSettingsSheetState();
}

class _StudioSettingsSheetState extends State<StudioSettingsSheet> {
  bool _checkingUpdate = false;
  bool _backupBusy = false;

  AppState get appState => widget.appState;

  void _toggleDarkMode(bool enableDark) {
    if (enableDark) {
      if (!appState.themePreset.isDark) {
        appState.setThemePreset(AppThemePreset.obsidian);
      }
    } else {
      if (appState.themePreset.isDark) {
        appState.setThemePreset(AppThemePreset.paper);
      }
    }
  }

  Future<void> _handleCheckForUpdates() async {
    if (_checkingUpdate) return;
    final rootCtx = Navigator.of(context, rootNavigator: true).context;
    setState(() => _checkingUpdate = true);
    final update = await AppUpdateService.checkForUpdate(force: true);
    if (!mounted) return;
    setState(() => _checkingUpdate = false);
    if (update != null) {
      Navigator.pop(context);
      if (rootCtx.mounted) {
        await AppUpdateService.showUpdateDialog(rootCtx, update);
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            "Writer's Craft v${AppUpdateService.currentVersion} is up to date.",
          ),
        ),
      );
    }
  }

  Future<void> _handleExportLocalBackup() async {
    if (_backupBusy) return;
    setState(() => _backupBusy = true);
    try {
      final path = await appState.exportLocalBackupFile();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Portable backup saved: $path'),
          duration: const Duration(seconds: 4),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Backup export failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  Future<void> _handleRestoreLocalBackup() async {
    if (_backupBusy) return;
    setState(() => _backupBusy = true);
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
      );
      final path = picked?.files.single.path;
      if (path == null || path.isEmpty) {
        if (mounted) setState(() => _backupBusy = false);
        return;
      }
      final msg = await appState.restoreFromLocalBackupFile(path);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg)),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Restore failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  String _formatCount(int n) {
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 10000) return '${(n / 1000).toStringAsFixed(1)}k';
    return '$n';
  }

  (String, Color) _driveStatusBadge() {
    if (appState.googleAccount == null) {
      return ('Not signed in', Colors.grey);
    }
    switch (appState.driveSyncStatus) {
      case DriveSyncStatus.syncing:
        return ('Syncing…', const Color(0xFF38BDF8));
      case DriveSyncStatus.pending:
        return ('Unsynced', const Color(0xFFF59E0B));
      case DriveSyncStatus.error:
        return ('Sync error', const Color(0xFFEF4444));
      case DriveSyncStatus.synced:
      case DriveSyncStatus.idle:
        return appState.hasUnsyncedChanges
            ? ('Unsynced', const Color(0xFFF59E0B))
            : ('Synced', const Color(0xFF10B981));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: appState,
      builder: (context, _) {
        final prefs = appState.prefs;
        final cs = Theme.of(context).colorScheme;
        final isDark = appState.themePreset.isDark;
        final hasPin = (prefs.studioPin ?? '').length == 4;
        final trashCount = appState.trashItems.length;
        final (driveLabel, driveColor) = _driveStatusBadge();

        final totalWorks = appState.novels.length;
        final totalWords = appState.totalStudioWords;
        final todayWords = appState.todayWordsWritten;
        final streak = appState.globalStreakDays;
        final dailyGoal = prefs.dailyWordGoal > 0 ? prefs.dailyWordGoal : 500;
        final goalProgress = (todayWords / dailyGoal).clamp(0.0, 1.0);
        final scratchWords = prefs.studioScratchpad.trim().isEmpty
            ? 0
            : prefs.studioScratchpad.trim().split(RegExp(r'\s+')).length;

        return DraggableScrollableSheet(
          initialChildSize: 0.86,
          minChildSize: 0.55,
          maxChildSize: 0.94,
          expand: false,
          builder: (ctx, scrollCtrl) {
            return Container(
              decoration: BoxDecoration(
                color: Color(prefs.themePreset.cardHex).withOpacity(0.98),
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(26)),
                border: Border.all(color: Theme.of(ctx).dividerColor),
              ),
              child: Column(
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(top: 10, bottom: 6),
                      decoration: BoxDecoration(
                        color: cs.onSurface.withOpacity(0.22),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 12, 10),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: cs.primary.withOpacity(0.14),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(
                            Icons.tune_rounded,
                            color: cs.primary,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Studio Settings',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.2,
                                ),
                              ),
                              Text(
                                "Writer's Craft v${AppUpdateService.currentVersion} · Studio Edition",
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: cs.onSurface.withOpacity(0.58),
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, size: 22),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),

                  Expanded(
                    child: ListView(
                      controller: scrollCtrl,
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                      children: [
                        // Studio Overview Card
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerHighest.withOpacity(0.26),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: cs.outlineVariant.withOpacity(0.28),
                            ),
                          ),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  _StatCell(
                                    label: 'Works',
                                    value: '$totalWorks',
                                    color: cs.primary,
                                  ),
                                  _StatCell(
                                    label: 'Total Words',
                                    value: _formatCount(totalWords),
                                    color: cs.onSurface,
                                  ),
                                  _StatCell(
                                    label: 'Today',
                                    value: _formatCount(todayWords),
                                    color: const Color(0xFF10B981),
                                  ),
                                  _StatCell(
                                    label: 'Streak',
                                    value: '${streak}d',
                                    color: const Color(0xFFF59E0B),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Text(
                                    'Daily Goal ($todayWords / $dailyGoal words)',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: cs.onSurface.withOpacity(0.65),
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    '${(goalProgress * 100).round()}%',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: cs.primary,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 5),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: goalProgress,
                                  minHeight: 5,
                                  backgroundColor:
                                      cs.onSurface.withOpacity(0.1),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),

                        // 12-Week Writing Activity Heatmap
                        _WritingHeatmapCard(
                          dailyWordLog: appState.globalDailyWordLog,
                          dailyGoal: dailyGoal,
                        ),
                        const SizedBox(height: 18),

                        // Section 0: Creative Tools (v${AppUpdateService.currentVersion})
                        const _SectionHeader(title: 'CREATIVE TOOLS'),
                        _SettingsCard(
                          children: [
                            _SettingsNavRow(
                              icon: Icons.sticky_note_2_outlined,
                              title: 'Quick Capture Scratchpad',
                              subtitle:
                                  'Jot sudden dialogue, metaphors, or plot ideas & append to any work',
                              trailingBadge:
                                  scratchWords > 0 ? '${scratchWords}w' : null,
                              trailingBadgeColor: cs.primary,
                              onTap: () {
                                Navigator.pop(context);
                                ScratchpadSheet.show(context, appState);
                              },
                            ),
                            const Divider(height: 1, indent: 52),
                            _SettingsNavRow(
                              icon: Icons.format_quote_rounded,
                              title: 'Shareable Quote Cards',
                              subtitle:
                                  'Export HD aesthetic cards for your favorite lines & poems',
                              trailingBadge: 'NEW',
                              trailingBadgeColor: const Color(0xFF10B981),
                              onTap: () {
                                Navigator.pop(context);
                                QuoteCardSheet.show(context, appState: appState);
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),

                        // Section 1: Appearance & Customization
                        const _SectionHeader(title: 'APPEARANCE & STUDIO'),
                        _SettingsCard(
                          children: [
                            _SettingsSwitchRow(
                              icon: isDark
                                  ? Icons.dark_mode_rounded
                                  : Icons.light_mode_rounded,
                              title: 'Dark Mode',
                              subtitle: 'Current theme: ${prefs.themePreset.label}',
                              value: isDark,
                              onChanged: _toggleDarkMode,
                            ),
                            const Divider(height: 1, indent: 52),
                            _SettingsNavRow(
                              icon: Icons.palette_outlined,
                              title: 'Customize Studio',
                              subtitle:
                                  'Themes, accent colors, wallpapers, fonts & app icon',
                              onTap: () {
                                Navigator.pop(context);
                                CustomizeStudioSheet.show(context, appState);
                              },
                            ),
                            const Divider(height: 1, indent: 52),
                            _SettingsSwitchRow(
                              icon: Icons.auto_awesome_mosaic_outlined,
                              title: 'Quiet Editorial Mode',
                              subtitle:
                                  'Minimal matte interface with calmer visual contrast',
                              value: prefs.quietEditorialMode,
                              onChanged: (v) => appState.updatePreferences(
                                quietEditorialMode: v,
                              ),
                            ),
                            const Divider(height: 1, indent: 52),
                            _SettingsSwitchRow(
                              icon: Icons.edit_note_rounded,
                              title: 'Pure Matte in Write Mode',
                              subtitle:
                                  'Solid distraction-free canvas while writing chapters',
                              value: prefs.pureMatteInWriteMode,
                              onChanged: (v) => appState.updatePreferences(
                                pureMatteInWriteMode: v,
                              ),
                            ),
                            const Divider(height: 1, indent: 52),
                            _SettingsSwitchRow(
                              icon: Icons.battery_saver_rounded,
                              title: 'Cooler & Battery Saver',
                              subtitle:
                                  'Pause animated wallpapers when idle to save battery',
                              value: prefs.batterySaverPause,
                              onChanged: (v) => appState.updatePreferences(
                                batterySaverPause: v,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),

                        // Section 2: Cloud & Backups
                        const _SectionHeader(title: 'CLOUD & PORTABLE BACKUPS'),
                        _SettingsCard(
                          children: [
                            _SettingsNavRow(
                              icon: appState.googleAccount != null
                                  ? Icons.cloud_done_rounded
                                  : Icons.cloud_outlined,
                              title: 'Google Drive Cloud Sync',
                              subtitle: appState.googleAccount?.email ??
                                  'Back up & restore your entire library',
                              trailingBadge: driveLabel,
                              trailingBadgeColor: driveColor,
                              onTap: () {
                                Navigator.pop(context);
                                CloudAccountSheet.show(context, appState);
                              },
                            ),
                            const Divider(height: 1, indent: 52),
                            _SettingsSwitchRow(
                              icon: Icons.sync_rounded,
                              title: 'Auto-Backup to Google Drive',
                              subtitle:
                                  'Automatically sync changes after editing',
                              value: prefs.autoDriveBackup,
                              onChanged: (v) => appState.updatePreferences(
                                autoDriveBackup: v,
                              ),
                            ),
                            const Divider(height: 1, indent: 52),
                            _SettingsNavRow(
                              icon: Icons.save_alt_rounded,
                              title: 'Export Portable Backup (.json)',
                              subtitle:
                                  'Save an offline snapshot of all works & author profile',
                              trailingWidget: _backupBusy
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2),
                                    )
                                  : null,
                              onTap: _handleExportLocalBackup,
                            ),
                            const Divider(height: 1, indent: 52),
                            _SettingsNavRow(
                              icon: Icons.restore_page_outlined,
                              title: 'Restore from Backup File',
                              subtitle:
                                  'Import a previously exported Writer\'s Craft .json backup',
                              onTap: _handleRestoreLocalBackup,
                            ),
                            const Divider(height: 1, indent: 52),
                            _SettingsNavRow(
                              icon: Icons.delete_outline_rounded,
                              title: 'Recently Deleted Vault',
                              subtitle: '30-day recovery for deleted works',
                              trailingBadge:
                                  trashCount > 0 ? '$trashCount' : null,
                              trailingBadgeColor: cs.primary,
                              onTap: () {
                                Navigator.pop(context);
                                TrashSheet.show(context, appState);
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),

                        // Section 3: Author, Shiori & Security
                        const _SectionHeader(title: 'AUTHOR, SHIORI & PRIVACY'),
                        _SettingsCard(
                          children: [
                            _SettingsNavRow(
                              icon: Icons.badge_outlined,
                              title: 'Author Profile & Daily Goal',
                              subtitle:
                                  'Pen name: ${prefs.authorName} · Avatar & bio',
                              onTap: () {
                                Navigator.pop(context);
                                AuthorProfileSheet.show(context, appState);
                              },
                            ),
                            const Divider(height: 1, indent: 52),
                            _SettingsSwitchRow(
                              icon: Icons.record_voice_over_outlined,
                              title: 'Shiori Voice Replies',
                              subtitle: prefs.shioriVoiceEngine == 'google'
                                  ? 'Google TTS (Leda · Japanese-teen anime style)'
                                  : prefs.shioriVoiceEngine == 'kokoro'
                                      ? 'Kokoro Offline (${KokoroVoiceService.speakerLabelForSid(prefs.shioriKokoroSid)})'
                                      : 'Device built-in TTS',
                              value: prefs.shioriVoiceEnabled,
                              onChanged: (v) {
                                appState.updatePreferences(shioriVoiceEnabled: v);
                                if (!v) appState.tts.stopShioriVoice();
                              },
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      for (final opt in const [
                                        ('google', 'Google (Leda)'),
                                        ('kokoro', 'Kokoro Offline'),
                                        ('device', 'Device'),
                                      ])
                                        ChoiceChip(
                                          label: Text(opt.$2, style: const TextStyle(fontSize: 12)),
                                          selected: prefs.shioriVoiceEngine == opt.$1,
                                          onSelected: (_) => appState.updatePreferences(
                                            shioriVoiceEngine: opt.$1,
                                          ),
                                          visualDensity: VisualDensity.compact,
                                        ),
                                    ],
                                  ),
                                  if (prefs.shioriVoiceEngine == 'kokoro') ...[
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: [
                                        for (final preset in KokoroVoiceService.shioriPresets)
                                          ChoiceChip(
                                            label: Text(preset.label, style: const TextStyle(fontSize: 11.5)),
                                            selected: prefs.shioriKokoroSid == preset.sid,
                                            onSelected: (_) => appState.updatePreferences(
                                              shioriKokoroSid: preset.sid,
                                            ),
                                            visualDensity: VisualDensity.compact,
                                          ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const Divider(height: 1, indent: 52),
                            _SettingsNavRow(
                              icon: Icons.graphic_eq_rounded,
                              title: 'Test Shiori Voice',
                              subtitle: prefs.shioriVoiceEngine == 'google'
                                  ? 'Audition Google TTS (Leda) & verify playback'
                                  : prefs.shioriVoiceEngine == 'kokoro'
                                      ? 'Audition Kokoro Offline voice'
                                      : 'Audition built-in device voice',
                              trailingBadge: 'TEST',
                              trailingBadgeColor: cs.primary,
                              onTap: () async {
                                final messenger = ScaffoldMessenger.of(context);
                                messenger.showSnackBar(
                                  const SnackBar(
                                    content: Text('Testing Shiori voice...'),
                                    duration: Duration(seconds: 2),
                                  ),
                                );
                                final result = await appState.tts.testShioriVoice(
                                  apiKey: prefs.geminiApiKey,
                                  shioriEngine: prefs.shioriVoiceEngine,
                                  shioriKokoroSid: prefs.shioriKokoroSid,
                                );
                                messenger.hideCurrentSnackBar();
                                messenger.showSnackBar(
                                  SnackBar(
                                    content: Text(result),
                                    duration: const Duration(seconds: 5),
                                  ),
                                );
                              },
                            ),
                            const Divider(height: 1, indent: 52),
                            ValueListenableBuilder<KokoroPackState>(
                              valueListenable: appState.tts.kokoro.packState,
                              builder: (ctx, kState, _) {
                                return Padding(
                                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Icon(
                                            kState.isInstalled
                                                ? Icons.verified_rounded
                                                : Icons.download_for_offline_outlined,
                                            size: 20,
                                            color: kState.isInstalled
                                                ? const Color(0xFF10B981)
                                                : cs.primary,
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                const Text(
                                                  'Kokoro Offline Voice Pack',
                                                  style: TextStyle(
                                                    fontSize: 14,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  kState.statusText,
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    color: cs.onSurface.withOpacity(0.65),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          if (kState.isBusy)
                                            TextButton(
                                              onPressed: () => appState.tts.kokoro.cancelDownload(),
                                              child: const Text('Cancel'),
                                            )
                                          else if (kState.isInstalled)
                                            TextButton(
                                              onPressed: () => appState.tts.kokoro.deletePack(),
                                              child: Text(
                                                'Delete',
                                                style: TextStyle(color: cs.error),
                                              ),
                                            )
                                          else
                                            FilledButton.tonal(
                                              onPressed: () =>
                                                  appState.tts.kokoro.downloadAndInstallPack(),
                                              child: const Text('Download'),
                                            ),
                                        ],
                                      ),
                                      if (kState.isBusy) ...[
                                        const SizedBox(height: 8),
                                        LinearProgressIndicator(
                                          value: kState.isExtracting ? null : kState.progress,
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                      ],
                                      if (kState.error != null) ...[
                                        const SizedBox(height: 6),
                                        Text(
                                          kState.error!,
                                          style: TextStyle(fontSize: 11.5, color: cs.error),
                                        ),
                                      ],
                                      if (kState.isInstalled) ...[
                                        const SizedBox(height: 10),
                                        Row(
                                          children: [
                                            Text(
                                              'Book Narrator:',
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: cs.onSurface.withOpacity(0.7),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            for (final np in KokoroVoiceService.narratorPresets) ...[
                                              ChoiceChip(
                                                label: Text(np.label, style: const TextStyle(fontSize: 11.5)),
                                                selected: prefs.narratorKokoroSid == np.sid,
                                                onSelected: (_) => appState.updatePreferences(
                                                  narratorKokoroSid: np.sid,
                                                ),
                                                visualDensity: VisualDensity.compact,
                                              ),
                                              const SizedBox(width: 6),
                                            ],
                                          ],
                                        ),
                                      ],
                                    ],
                                  ),
                                );
                              },
                            ),
                            const Divider(height: 1, indent: 52),
                            _SettingsNavRow(
                              icon: Icons.bookmark_added_outlined,
                              title: "Shiori's Adaptive Memory",
                              subtitle:
                                  '${appState.shioriBondLabel} · ${prefs.shioriMemories.length} learned ${prefs.shioriMemories.length == 1 ? 'note' : 'notes'}',
                              trailingBadge: prefs.shioriMemories.isNotEmpty
                                  ? '${prefs.shioriMemories.length}'
                                  : 'NEW',
                              trailingBadgeColor: cs.primary,
                              onTap: () {
                                Navigator.pop(context);
                                ShioriMemorySheet.show(context, appState);
                              },
                            ),
                            const Divider(height: 1, indent: 52),
                            _SettingsNavRow(
                              icon: Icons.auto_stories_outlined,
                              title: 'Replay Shiori Studio Tour',
                              subtitle:
                                  'Walk through Works, Craft AI, Reader & Music',
                              onTap: () {
                                Navigator.pop(context);
                                AppWalkthroughSheet.show(context, appState);
                              },
                            ),
                            const Divider(height: 1, indent: 52),
                            _SettingsNavRow(
                              icon: hasPin
                                  ? Icons.lock_rounded
                                  : Icons.lock_open_rounded,
                              title: 'Studio PIN Lock',
                              subtitle: hasPin
                                  ? '4-digit lock active'
                                  : 'Protect your manuscripts with a 4-digit PIN',
                              trailingBadge: hasPin ? 'Active' : 'Off',
                              trailingBadgeColor: hasPin
                                  ? const Color(0xFF10B981)
                                  : Colors.grey,
                              onTap: () {
                                Navigator.pop(context);
                                PinLockOverlay.showPinSetupDialog(
                                  context,
                                  appState,
                                );
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),

                        // Section 4: Updates & About
                        const _SectionHeader(title: 'APP & UPDATES'),
                        _SettingsCard(
                          children: [
                            _SettingsNavRow(
                              icon: Icons.system_update_rounded,
                              title: 'Check for Updates',
                              subtitle:
                                  'Installed: v${AppUpdateService.currentVersion} (Build ${AppUpdateService.currentBuildNumber})',
                              trailingWidget: _checkingUpdate
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : null,
                              onTap: _handleCheckForUpdates,
                            ),
                            const Divider(height: 1, indent: 52),
                            _SettingsNavRow(
                              icon: Icons.new_releases_outlined,
                              title: "What's New in v${AppUpdateService.currentVersion}",
                              subtitle: 'Studio Edition highlights & new tools',
                              onTap: () {
                                Navigator.pop(context);
                                AppUpdateService.showWhatsNewSheet(context);
                              },
                            ),
                            const Divider(height: 1, indent: 52),
                            _SettingsNavRow(
                              icon: Icons.info_outline_rounded,
                              title: "About Writer's Craft™",
                              subtitle: 'Crafted by Panda · Links & credits',
                              onTap: () {
                                Navigator.pop(context);
                                AboutCreatorSheet.show(context, appState);
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

/// Compact 12-week (84-day) GitHub-style writing intensity heatmap.
class _WritingHeatmapCard extends StatelessWidget {
  final Map<String, int> dailyWordLog;
  final int dailyGoal;

  const _WritingHeatmapCard({
    required this.dailyWordLog,
    required this.dailyGoal,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final today = DateTime.now();
    const weeks = 12;
    const totalDays = weeks * 7;

    int activeDays = 0;
    int bestDay = 0;
    final cells = <int>[];
    for (int offset = totalDays - 1; offset >= 0; offset--) {
      final d = today.subtract(Duration(days: offset));
      final key =
          '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      final w = dailyWordLog[key] ?? 0;
      if (w > 0) activeDays++;
      if (w > bestDay) bestDay = w;
      cells.add(w);
    }

    Color colorFor(int words) {
      if (words <= 0) return cs.onSurface.withOpacity(0.08);
      final ratio = words / (dailyGoal > 0 ? dailyGoal : 500);
      if (ratio >= 1.0) return cs.primary;
      if (ratio >= 0.5) return cs.primary.withOpacity(0.65);
      return cs.primary.withOpacity(0.32);
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withOpacity(0.2),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: cs.outlineVariant.withOpacity(0.24)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.local_fire_department_rounded,
                  size: 16, color: cs.primary),
              const SizedBox(width: 6),
              const Text(
                '12-Week Writing Activity',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              Text(
                '$activeDays active days · Best: $bestDay w',
                style: TextStyle(
                  fontSize: 10.5,
                  color: cs.onSurface.withOpacity(0.58),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(weeks, (wIdx) {
              return Column(
                children: List.generate(7, (dIdx) {
                  final idx = wIdx * 7 + dIdx;
                  final words = cells[idx];
                  return Container(
                    width: 14,
                    height: 10,
                    margin: const EdgeInsets.symmetric(vertical: 1.5),
                    decoration: BoxDecoration(
                      color: colorFor(words),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  );
                }),
              );
            }),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(left: 6, bottom: 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.9,
          color: cs.onSurface.withOpacity(0.55),
        ),
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  final List<Widget> children;
  const _SettingsCard({required this.children});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withOpacity(0.22),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: cs.outlineVariant.withOpacity(0.25)),
      ),
      child: Column(children: children),
    );
  }
}

class _SettingsNavRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final String? trailingBadge;
  final Color? trailingBadgeColor;
  final Widget? trailingWidget;

  const _SettingsNavRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailingBadge,
    this.trailingBadgeColor,
    this.trailingWidget,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(icon, size: 20, color: cs.primary),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: cs.onSurface.withOpacity(0.58),
                    ),
                  ),
                ],
              ),
            ),
            if (trailingWidget != null) ...[
              const SizedBox(width: 8),
              trailingWidget!,
            ] else ...[
              if (trailingBadge != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: (trailingBadgeColor ?? cs.primary).withOpacity(0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    trailingBadge!,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: trailingBadgeColor ?? cs.primary,
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right_rounded,
                size: 19,
                color: cs.onSurface.withOpacity(0.38),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SettingsSwitchRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SettingsSwitchRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 20, color: cs.primary),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: cs.onSurface.withOpacity(0.58),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Switch.adaptive(
            value: value,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _StatCell extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _StatCell({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              color: cs.onSurface.withOpacity(0.56),
            ),
          ),
        ],
      ),
    );
  }
}
