import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../state/app_state.dart';
import 'about_creator_sheet.dart';
import 'book_publish_sheet.dart';
import 'cloud_account_sheet.dart';
import 'customize_studio_sheet.dart';
import 'find_replace_dialog.dart';
import 'lore_bible_sheet.dart';
import 'craft_ai_sheet.dart';
import 'muse_and_stats_sheet.dart';
import 'pin_lock_overlay.dart';
import 'snapshots_sheet.dart';
import 'soundtrack_sheet.dart';
import 'writer_extras_sheet.dart';
import 'translator_sheet.dart';
import 'world_map_sheet.dart';

/// Symmetric 3x3 Matte Obsidian Studio Tools Palette — zero orphan tiles,
/// haptic feedback, and 1-tap access to every core writing & publishing tool.
class CommandOrbSheet extends StatelessWidget {
  final AppState appState;

  const CommandOrbSheet({super.key, required this.appState});

  static Future<void> show(BuildContext context, AppState appState) {
    HapticFeedback.selectionClick();
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => CommandOrbSheet(appState: appState),
    );
  }

  @override
  Widget build(BuildContext context) {
    final prefs = appState.prefs;
    final colorScheme = Theme.of(context).colorScheme;
    final hasPin = (prefs.studioPin ?? '').length == 4;

    final items = [
      _CmdItem(
        icon: Icons.auto_stories_outlined,
        label: 'Covers & Export',
        onTap: () {
          Navigator.pop(context);
          BookPublishSheet.show(context, appState, initialTab: 1);
        },
      ),
      _CmdItem(
        icon: Icons.translate_rounded,
        label: 'Translator',
        onTap: () {
          Navigator.pop(context);
          TranslatorSheet.show(context, appState);
        },
      ),
      _CmdItem(
        icon: Icons.menu_book_rounded,
        label: 'Lore Bible',
        onTap: () {
          Navigator.pop(context);
          LoreBibleSheet.show(context, appState);
        },
      ),
      _CmdItem(
        icon: Icons.history_rounded,
        label: 'Snapshots',
        onTap: () {
          Navigator.pop(context);
          SnapshotsSheet.show(context, appState);
        },
      ),
      _CmdItem(
        icon: Icons.map_outlined,
        label: 'World Map',
        onTap: () {
          Navigator.pop(context);
          WorldMapSheet.show(context, appState);
        },
      ),
      _CmdItem(
        icon: Icons.find_replace_rounded,
        label: 'Find & Replace',
        onTap: () {
          Navigator.pop(context);
          FindReplaceDialog.show(context, appState);
        },
      ),
      _CmdItem(
        icon: Icons.insights_rounded,
        label: 'Sprint & Streak',
        onTap: () {
          Navigator.pop(context);
          MuseAndStatsSheet.show(context, appState);
        },
      ),
      _CmdItem(
        icon: Icons.palette_outlined,
        label: 'Themes & BG',
        onTap: () {
          Navigator.pop(context);
          CustomizeStudioSheet.show(context, appState);
        },
      ),
      _CmdItem(
        icon: hasPin ? Icons.lock_rounded : Icons.lock_open_rounded,
        label: hasPin ? 'PIN Active' : 'Studio PIN',
        onTap: () {
          Navigator.pop(context);
          PinLockOverlay.showPinSetupDialog(context, appState);
        },
      ),
    ];

    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;

    return SafeArea(
      top: false,
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        decoration: BoxDecoration(
          color: Color(prefs.themePreset.cardHex).withOpacity(0.98),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.all(color: Theme.of(context).dividerColor),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: colorScheme.onSurface.withOpacity(0.22),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              Row(
                children: [
                  Icon(Icons.bolt_rounded, size: 18, color: colorScheme.primary),
                  const SizedBox(width: 6),
                  const Expanded(
                    child: Text(
                      "Writer's Craft 3.0",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Craft AI Co-Writer',
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                    icon: Icon(Icons.psychology_rounded,
                        size: 19, color: colorScheme.primary),
                    onPressed: () {
                      Navigator.pop(context);
                      CraftAiSheet.show(
                        context,
                        appState: appState,
                        novel: appState.activeNovel,
                        node: appState.activeNodePath?.node,
                      );
                    },
                  ),
                  IconButton(
                    tooltip: 'Studio Soundtrack (Offline Music)',
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                    icon: Icon(Icons.music_note_rounded,
                        size: 19, color: colorScheme.primary),
                    onPressed: () {
                      Navigator.pop(context);
                      SoundtrackSheet.show(context, appState);
                    },
                  ),
                  IconButton(
                    tooltip: 'Craft Lab (Timeline, Scratchpad & Analyzer)',
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                    icon: Icon(Icons.auto_fix_high_rounded,
                        size: 19, color: colorScheme.primary),
                    onPressed: () {
                      Navigator.pop(context);
                      WriterExtrasSheet.show(context, appState);
                    },
                  ),
                  IconButton(
                    tooltip: 'Google Drive Backup',
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                    icon: Icon(
                      appState.googleAccount != null
                          ? Icons.cloud_done_rounded
                          : Icons.cloud_outlined,
                      size: 19,
                      color: colorScheme.primary,
                    ),
                    onPressed: () {
                      Navigator.pop(context);
                      CloudAccountSheet.show(context, appState);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 10),
              GridView.count(
                crossAxisCount: isLandscape ? 5 : 3,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 9,
                crossAxisSpacing: 9,
                childAspectRatio: isLandscape ? 1.45 : 1.24,
            children: items.map((it) {
              return Material(
                color: colorScheme.surfaceContainerHighest.withOpacity(0.24),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: Theme.of(context).dividerColor),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    it.onTap();
                  },
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(it.icon, size: 21, color: colorScheme.primary),
                      const SizedBox(height: 6),
                      Text(
                        it.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 10),
          Center(
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () {
                Navigator.pop(context);
                AboutCreatorSheet.show(context, appState);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: Text(
                  "About Writer's Craft · Crafted by Panda",
                  style: TextStyle(
                    fontSize: 11.5,
                    color: colorScheme.onSurface.withOpacity(0.55),
                  ),
                ),
              ),
            ),
          ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CmdItem {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _CmdItem({
    required this.icon,
    required this.label,
    required this.onTap,
  });
}
