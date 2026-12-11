import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/book_publish_sheet.dart';
import '../widgets/book_reader_view.dart';
import '../widgets/cloud_account_sheet.dart';
import '../widgets/command_orb_sheet.dart';
import '../widgets/constellation_view.dart';
import '../widgets/spatial_mindmap_view.dart';
import '../widgets/corkboard_view.dart';
import '../widgets/storyboard_timeline_view.dart';
import '../widgets/customize_studio_sheet.dart';
import '../widgets/find_replace_dialog.dart';
import '../widgets/floating_music_orb.dart';
import '../widgets/hierarchy_sidebar.dart';
import '../widgets/inspector_panel.dart';
import '../widgets/lore_bible_sheet.dart';
import '../widgets/muse_and_stats_sheet.dart';
import '../widgets/snapshots_sheet.dart';
import '../widgets/soundtrack_sheet.dart';
import '../widgets/writer_extras_sheet.dart';
import '../widgets/translator_sheet.dart';
import '../widgets/unit_editor_view.dart';
import '../widgets/world_map_sheet.dart';

enum WorkspaceViewMode { write, board, book, galaxy }

class WorkspaceScreen extends StatefulWidget {
  final AppState appState;

  const WorkspaceScreen({super.key, required this.appState});

  @override
  State<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

class _WorkspaceScreenState extends State<WorkspaceScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  WorkspaceViewMode _viewMode = WorkspaceViewMode.write;
  bool _useMindMap = true;
  bool _useTimelineBoard = false;

  void _toggleDarkMode() {
    HapticFeedback.selectionClick();
    if (widget.appState.themePreset.isDark) {
      widget.appState.setThemePreset(AppThemePreset.paper);
    } else {
      widget.appState.setThemePreset(AppThemePreset.obsidian);
    }
  }

  void _switchMode(WorkspaceViewMode mode) {
    if (_viewMode == mode) return;
    HapticFeedback.selectionClick();
    setState(() => _viewMode = mode);
  }

  void _handleSystemBack() {
    if (_scaffoldKey.currentState?.isDrawerOpen ?? false) {
      Navigator.of(context).pop();
      return;
    }
    if (widget.appState.focusMode) {
      widget.appState.toggleFocusMode();
      return;
    }
    if (_viewMode != WorkspaceViewMode.write) {
      setState(() => _viewMode = WorkspaceViewMode.write);
      return;
    }
    if (widget.appState.navigateBackInNovel()) {
      return;
    }
    widget.appState.closeNovel();
  }

  @override
  Widget build(BuildContext context) {
    final appState = widget.appState;
    final novel = appState.activeNovel;
    if (novel == null) return const SizedBox.shrink();
    final isDark = appState.themePreset.isDark;
    final colorScheme = Theme.of(context).colorScheme;
    final keyboardOpen = MediaQuery.of(context).viewInsets.bottom > 60;
    final isZen = appState.focusMode;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleSystemBack();
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isDesktop = constraints.maxWidth >= 900;
          final isLandscapePhone =
              !isDesktop && constraints.maxWidth > constraints.maxHeight;

          return Scaffold(
            key: _scaffoldKey,
            appBar: (isZen || (keyboardOpen && _viewMode == WorkspaceViewMode.write && !isDesktop))
                ? null
                : AppBar(
                    toolbarHeight: isLandscapePhone ? 44 : 52,
                    titleSpacing: isDesktop ? 4 : 0,
                    leading: isDesktop
                        ? IconButton(
                            tooltip: 'Back to Library',
                            icon: const Icon(Icons.arrow_back_rounded, size: 20),
                            onPressed: appState.closeNovel,
                          )
                        : IconButton(
                            tooltip: 'Story Pages & Library',
                            icon: const Icon(Icons.menu_rounded, size: 22),
                            onPressed: () =>
                                _scaffoldKey.currentState?.openDrawer(),
                          ),
                    title: Row(
                      children: [
                        Expanded(
                          child: Text(
                            novel.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: isLandscapePhone ? 14.5 : 15.5,
                              letterSpacing: -0.2,
                            ),
                          ),
                        ),
                        if (isDesktop)
                          SegmentedButton<WorkspaceViewMode>(
                            segments: const [
                              ButtonSegment(
                                value: WorkspaceViewMode.write,
                                icon: Icon(Icons.edit_outlined, size: 15),
                                label: Text('Write', style: TextStyle(fontSize: 12)),
                              ),
                              ButtonSegment(
                                value: WorkspaceViewMode.board,
                                icon: Icon(Icons.dashboard_outlined, size: 15),
                                label: Text('Board', style: TextStyle(fontSize: 12)),
                              ),
                              ButtonSegment(
                                value: WorkspaceViewMode.book,
                                icon: Icon(Icons.menu_book_outlined, size: 15),
                                label: Text('Book', style: TextStyle(fontSize: 12)),
                              ),
                              ButtonSegment(
                                value: WorkspaceViewMode.galaxy,
                                icon: Icon(Icons.hub_outlined, size: 15),
                                label: Text('Galaxy', style: TextStyle(fontSize: 12)),
                              ),
                            ],
                            selected: {_viewMode},
                            onSelectionChanged: (s) => _switchMode(s.first),
                          ),
                      ],
                    ),
                    actions: [
                      if (isDesktop) ...[
                        PopupMenuButton<String>(
                          tooltip: 'Tools',
                          padding: EdgeInsets.zero,
                          onSelected: (v) {
                            switch (v) {
                              case 'export': BookPublishSheet.show(context, appState); break;
                              case 'translate': TranslatorSheet.show(context, appState); break;
                              case 'lore': LoreBibleSheet.show(context, appState); break;
                              case 'music': SoundtrackSheet.show(context, appState); break;
                              case 'extras': WriterExtrasSheet.show(context, appState); break;
                              case 'snapshots': SnapshotsSheet.show(context, appState); break;
                              case 'worldmap': WorldMapSheet.show(context, appState); break;
                              case 'find': FindReplaceDialog.show(context, appState); break;
                              case 'muse': MuseAndStatsSheet.show(context, appState); break;
                              case 'drive': CloudAccountSheet.show(context, appState); break;
                              case 'customize': CustomizeStudioSheet.show(context, appState); break;
                            }
                          },
                          itemBuilder: (_) => [
                            const PopupMenuItem(value: 'export', child: Text('Book Covers & Export')),
                            const PopupMenuItem(value: 'translate', child: Text('Story Translator')),
                            const PopupMenuItem(value: 'lore', child: Text('Character & Lore Bible')),
                            const PopupMenuItem(value: 'music', child: Text('Studio Soundtrack')),
                            const PopupMenuItem(value: 'extras', child: Text('Craft Lab')),
                            const PopupMenuItem(value: 'snapshots', child: Text('Draft Snapshots')),
                            const PopupMenuItem(value: 'worldmap', child: Text('World Map')),
                            const PopupMenuItem(value: 'find', child: Text('Find & Replace')),
                            const PopupMenuItem(value: 'muse', child: Text('Sprint, Streak & Muse')),
                            const PopupMenuItem(value: 'drive', child: Text('Google Drive Backup')),
                            const PopupMenuItem(value: 'customize', child: Text('Customize Studio')),
                          ],
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: colorScheme.onSurface.withOpacity(0.04),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              Icons.more_horiz_rounded,
                              size: 18,
                              color: colorScheme.onSurface.withOpacity(0.6),
                            ),
                          ),
                        ),
                      ],
                      // Typewriter Zen Mode
                      IconButton(
                        tooltip: 'Typewriter Zen Mode',
                        icon: const Icon(Icons.fullscreen_rounded, size: 20),
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          appState.toggleFocusMode();
                        },
                      ),
                      IconButton(
                        tooltip:
                            isDark ? 'Switch to Light Mode' : 'Switch to Dark Mode',
                        icon: Icon(
                          isDark
                              ? Icons.light_mode_outlined
                              : Icons.dark_mode_outlined,
                          size: 19,
                        ),
                        onPressed: _toggleDarkMode,
                      ),
                      if (!isDesktop)
                        IconButton(
                          tooltip: 'Page Inspector',
                          icon: const Icon(Icons.tune_rounded, size: 19),
                          onPressed: () {
                            showModalBottomSheet<void>(
                              context: context,
                              isScrollControlled: true,
                              useSafeArea: true,
                              builder: (_) => SizedBox(
                                height: MediaQuery.of(context).size.height * 0.74,
                                child: InspectorPanel(appState: appState),
                              ),
                            );
                          },
                        ),
                      const SizedBox(width: 4),
                    ],
                  ),
            drawerEdgeDragWidth: isDesktop ? null : 96,
            drawer: isDesktop
                ? null
                : Drawer(
                    width: isLandscapePhone ? 280 : 308,
                    child: SafeArea(
                      child: Column(
                        children: [
                          InkWell(
                            onTap: () {
                              Navigator.of(context).pop();
                              appState.closeNovel();
                            },
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                              decoration: BoxDecoration(
                                border: Border(
                                  bottom: BorderSide(
                                    color: Theme.of(context).dividerColor,
                                  ),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.arrow_back_ios_new_rounded,
                                    size: 14,
                                    color: colorScheme.primary,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'All Works (Library)',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: colorScheme.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Expanded(
                            child: Builder(
                              builder: (drawerCtx) => HierarchySidebar(
                                appState: appState,
                                onNodeSelected: () =>
                                    Navigator.of(drawerCtx).pop(),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
            // Refined Matte Obsidian Floating Dock (auto-hides in Zen Mode & while typing!)
            bottomNavigationBar: (isDesktop || keyboardOpen || isZen)
                ? null
                : SafeArea(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        isLandscapePhone ? 48 : 16,
                        2,
                        isLandscapePhone ? 48 : 16,
                        isLandscapePhone ? 6 : 10,
                      ),
                      child: Container(
                        height: isLandscapePhone ? 46 : 52,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(
                          color: Color(appState.prefs.themePreset.cardHex)
                              .withOpacity(0.95),
                          borderRadius: BorderRadius.circular(26),
                          border: Border.all(
                            color: Theme.of(context).dividerColor,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.32),
                              blurRadius: 18,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _DockBtn(
                              icon: Icons.edit_outlined,
                              label: 'Write',
                              active: _viewMode == WorkspaceViewMode.write,
                              onTap: () => _switchMode(WorkspaceViewMode.write),
                            ),
                            _DockBtn(
                              icon: Icons.dashboard_outlined,
                              label: 'Board',
                              active: _viewMode == WorkspaceViewMode.board,
                              onTap: () => _switchMode(WorkspaceViewMode.board),
                            ),
                            _DockBtn(
                              icon: Icons.menu_book_outlined,
                              label: 'Book',
                              active: _viewMode == WorkspaceViewMode.book,
                              onTap: () => _switchMode(WorkspaceViewMode.book),
                            ),
                            _DockBtn(
                              icon: Icons.hub_outlined,
                              label: 'Galaxy',
                              active: _viewMode == WorkspaceViewMode.galaxy,
                              onTap: () => _switchMode(WorkspaceViewMode.galaxy),
                            ),
                            InkWell(
                              borderRadius: BorderRadius.circular(20),
                              onTap: () => CommandOrbSheet.show(context, appState),
                              child: Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: colorScheme.primary.withOpacity(0.16),
                                  border: Border.all(
                                    color: colorScheme.primary.withOpacity(0.45),
                                  ),
                                ),
                                child: Icon(
                                  Icons.grid_view_rounded,
                                  color: colorScheme.primary,
                                  size: 18,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
            body: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onHorizontalDragEnd: (details) {
                if (isDesktop) return;
                final v = details.primaryVelocity ?? 0;
                // Swipe left-to-right anywhere inside Write mode to open Arc/Chapter/Unit menu
                if (v > 320 &&
                    _viewMode == WorkspaceViewMode.write &&
                    !(_scaffoldKey.currentState?.isDrawerOpen ?? false)) {
                  HapticFeedback.selectionClick();
                  _scaffoldKey.currentState?.openDrawer();
                }
              },
              child: Stack(
              children: [
                Row(
                  children: [
                    if (isDesktop && !isZen) ...[
                      SizedBox(
                        width: 300,
                        child: HierarchySidebar(appState: appState),
                      ),
                      VerticalDivider(
                          width: 1, color: Theme.of(context).dividerColor),
                    ],
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        child: _viewMode == WorkspaceViewMode.board
                            ? Stack(
                                key: const ValueKey('board_stack'),
                                children: [
                                  _useTimelineBoard
                                      ? StoryboardTimelineView(
                                          appState: appState,
                                          onOpenInEditor: () => _switchMode(
                                              WorkspaceViewMode.write),
                                        )
                                      : CorkboardView(
                                          appState: appState,
                                          onOpenCard: () => _switchMode(
                                              WorkspaceViewMode.write),
                                        ),
                                  Positioned(
                                    bottom: 14,
                                    right: 14,
                                    child: FilledButton.tonalIcon(
                                      onPressed: () => setState(() =>
                                          _useTimelineBoard = !_useTimelineBoard),
                                      icon: Icon(
                                        _useTimelineBoard
                                            ? Icons.dashboard_outlined
                                            : Icons.view_timeline_outlined,
                                        size: 18,
                                      ),
                                      label: Text(
                                        _useTimelineBoard
                                            ? 'Corkboard'
                                            : 'Plot Timeline',
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : _viewMode == WorkspaceViewMode.book
                                ? BookReaderView(
                                    key: const ValueKey('book_reader'),
                                    appState: appState,
                                  )
                                : _viewMode == WorkspaceViewMode.galaxy
                                    ? Stack(
                                        key: const ValueKey('galaxy_stack'),
                                        children: [
                                          _useMindMap
                                              ? SpatialMindMapView(
                                                  appState: appState,
                                                  onOpenNode: () => _switchMode(
                                                      WorkspaceViewMode.write),
                                                )
                                              : ConstellationView(
                                                  appState: appState,
                                                  onOpenNode: () => _switchMode(
                                                      WorkspaceViewMode.write),
                                                ),
                                          Positioned(
                                            bottom: 14,
                                            right: 14,
                                            child: FilledButton.tonalIcon(
                                              onPressed: () => setState(
                                                  () => _useMindMap = !_useMindMap),
                                              icon: Icon(
                                                _useMindMap
                                                    ? Icons.hub_outlined
                                                    : Icons.account_tree_rounded,
                                                size: 15,
                                              ),
                                              label: Text(
                                                _useMindMap ? 'Cosmos' : 'Mind-Map',
                                                style: const TextStyle(fontSize: 11.5),
                                              ),
                                            ),
                                          ),
                                        ],
                                      )
                                    : UnitEditorView(
                                        key: const ValueKey('unit_editor'),
                                        appState: appState,
                                      ),
                      ),
                    ),
                    if (isDesktop &&
                        !isZen &&
                        appState.showInspector &&
                        _viewMode == WorkspaceViewMode.write) ...[
                      VerticalDivider(
                          width: 1, color: Theme.of(context).dividerColor),
                      SizedBox(
                        width: 280,
                        child: InspectorPanel(appState: appState),
                      ),
                    ],
                  ],
                ),
                // Draggable, Morphing Floating Music Disc / Control Pill (hides while typing or in Zen)
                if (!keyboardOpen && !isZen)
                  FloatingMusicOrb(
                    appState: appState,
                    viewport: Size(constraints.maxWidth, constraints.maxHeight),
                  ),
                // Subtle Floating Exit-Zen Pill
                if (isZen)
                  Positioned(
                    top: MediaQuery.of(context).padding.top + 10,
                    right: 14,
                    child: Material(
                      color: Color(appState.prefs.themePreset.cardHex)
                          .withOpacity(0.9),
                      shape: StadiumBorder(
                        side: BorderSide(color: Theme.of(context).dividerColor),
                      ),
                      child: InkWell(
                        customBorder: const StadiumBorder(),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          appState.toggleFocusMode();
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.fullscreen_exit_rounded,
                                  size: 15, color: colorScheme.primary),
                              const SizedBox(width: 5),
                              Text(
                                'Exit Zen',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: colorScheme.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _DockBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _DockBtn({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: active ? colorScheme.primary.withOpacity(0.12) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 18,
              color: active ? colorScheme.primary : colorScheme.onSurface.withOpacity(0.5),
            ),
            if (active) ...[
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: colorScheme.primary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
