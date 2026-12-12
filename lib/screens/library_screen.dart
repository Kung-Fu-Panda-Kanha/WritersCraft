import 'dart:io';
import 'package:flutter/material.dart';
import '../models/novel_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/customize_studio_sheet.dart';
import '../widgets/cloud_account_sheet.dart';
import '../widgets/about_creator_sheet.dart';
import '../widgets/book_publish_sheet.dart';
import '../widgets/music_library_page.dart';
import 'package:file_picker/file_picker.dart';
import '../services/app_icon_service.dart';
import '../services/app_update_service.dart';
import '../services/draft_import_service.dart';
import '../widgets/author_profile_sheet.dart';
import '../widgets/global_search_sheet.dart';
import '../widgets/anime_assistant_sheet.dart';
import '../widgets/craft_ai_sheet.dart';
import '../widgets/trash_sheet.dart';

class LibraryScreen extends StatefulWidget {
  final AppState appState;

  const LibraryScreen({super.key, required this.appState});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final PageController _pageController = PageController();
  int _homeTab = 0; // 0 = Works, 1 = Design, 2 = Music

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _runStartupUpdateFlow());
  }

  Future<void> _runStartupUpdateFlow() async {
    if (!mounted) return;
    if (!appState.prefs.hasCompletedWalkthrough) {
      appState.markWalkthroughCompleted();
      appState.markAppVersionSeen(AppUpdateService.currentVersion);
      await AppWalkthroughSheet.show(context, appState);
    } else if (appState.prefs.lastSeenAppVersion != AppUpdateService.currentVersion) {
      appState.markAppVersionSeen(AppUpdateService.currentVersion);
      await AppUpdateService.showWhatsNewSheet(context);
    }
    if (!mounted) return;
    final update = await AppUpdateService.checkForUpdate();
    if (update != null && mounted) {
      await AppUpdateService.showUpdateDialog(context, update);
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _goToHomeTab(int tab) {
    if (_homeTab == tab) return;
    setState(() => _homeTab = tab);
    if (_pageController.hasClients) {
      _pageController.animateToPage(
        tab,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    }
  }
  WritingProjectType? _typeFilter; // null = All
  String _sortMode = 'recent'; // 'recent', 'words', 'title'
  int _promptIndex = 0;

  static const List<(String, String)> _writingPrompts = [
    ('Poetry', 'Write a 3-stanza poem about a streetlight that remembers every footstep beneath it.'),
    ('Short Story', 'A train arrives at a quiet station 12 minutes before it was scheduled to leave yesterday.'),
    ('Novel Twist', 'Two rivals discover their secret mentors were actually the same person.'),
    ('Poetry', 'Describe midnight rain without using the words water, dark, cold, or night.'),
    ('Screenplay', 'INT. EMPTY BOOKSHOP — NIGHT. One book on the counter is still warm to the touch.'),
    ('Journal', 'A small ordinary moment from this week that may gain meaning in a decade.'),
  ];
  AppState get appState => widget.appState;

  static const _coverColors = [
    0xFF4338CA, // Indigo
    0xFF0F766E, // Teal
    0xFF9A3412, // Terracotta
    0xFF7E22CE, // Violet
    0xFF1D4ED8, // Cobalt
    0xFF047857, // Emerald
    0xFFBE123C, // Crimson
  ];

  void _toggleDarkMode() {
    if (appState.themePreset.isDark) {
      appState.setThemePreset(AppThemePreset.paper);
    } else {
      appState.setThemePreset(AppThemePreset.obsidian);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final allNovels = appState.novels;
    final novels = (_typeFilter == null
            ? List<NovelProject>.from(allNovels)
            : allNovels.where((n) => n.projectType == _typeFilter).toList())
      ..sort((a, b) {
        if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
        if (_sortMode == 'words') return b.totalWordCount.compareTo(a.totalWordCount);
        if (_sortMode == 'title') return a.title.toLowerCase().compareTo(b.title.toLowerCase());
        return b.updatedAt.compareTo(a.updatedAt);
      });
    final totalWords = allNovels.fold<int>(0, (sum, n) => sum + n.totalWordCount);
    final isDark = appState.themePreset.isDark;
    final mq = MediaQuery.of(context);
    final isLandscape = mq.orientation == Orientation.landscape;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: isLandscape ? 48 : null,
        title: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => AuthorProfileSheet.show(context, appState),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Builder(
                  builder: (_) {
                    final avatarPath = appState.prefs.authorAvatarPath;
                    final hasAvatar =
                        avatarPath != null && File(avatarPath).existsSync();
                    final ringColor = Color(appState.prefs.authorRingColorValue);
                    return Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: ringColor.withOpacity(0.4),
                          width: 1.5,
                        ),
                      ),
                      child: ClipOval(
                        child: AuthorAvatarView(
                          imagePath: hasAvatar ? avatarPath : null,
                          alignX: appState.prefs.authorAvatarAlignX,
                          alignY: appState.prefs.authorAvatarAlignY,
                          scale: appState.prefs.authorAvatarScale,
                          size: 30,
                          cacheWidth: 140,
                          fallback: (appState.prefs.customAppIconPath != null &&
                                  File(appState.prefs.customAppIconPath!).existsSync())
                              ? Image.file(
                                  File(appState.prefs.customAppIconPath!),
                                  width: 30,
                                  height: 30,
                                  fit: BoxFit.cover,
                                  cacheWidth: 120,
                                )
                              : Image.asset(
                                  AppIconService.optionById(
                                          appState.prefs.appIconPreset)
                                      .assetPath,
                                  width: 30,
                                  height: 30,
                                  fit: BoxFit.cover,
                                ),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(width: 9),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        "Writer's Craft",
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 16,
                          letterSpacing: -0.2,
                          height: 1.1,
                        ),
                      ),
                      Text(
                        appState.prefs.authorName,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w400,
                          color: colorScheme.onSurface.withOpacity(0.6),
                          height: 1.1,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          // Hana — Anime Studio Assistant & Full Interactive App Tutorial
          Padding(
            padding: const EdgeInsets.only(right: 2),
            child: Tooltip(
              message: 'Shiori (栞) — Studio Muse & App Tutorial',
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => AnimeAssistantSheet.show(context, appState),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: colorScheme.primary.withOpacity(0.65),
                        width: 1.5,
                      ),
                    ),
                    child: const ClipOval(
                      child: Image(
                        image: AssetImage(AnimeAssistantSheet.avatarAsset),
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          // Global Full-Library Search
          IconButton(
            tooltip: 'Search All Works',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.search_rounded, size: 20),
            onPressed: () => GlobalSearchSheet.show(context, appState),
          ),
          // One-Tap Dark Mode Toggle
          IconButton(
            tooltip: isDark ? 'Switch to Light Mode' : 'Switch to Dark Mode',
            icon: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              transitionBuilder: (child, anim) =>
                  RotationTransition(turns: anim, child: child),
              child: Icon(
                isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                key: ValueKey(isDark),
              ),
            ),
            onPressed: _toggleDarkMode,
          ),
          // Theme Selector
          IconButton(
            tooltip: 'Customize Studio (Themes & Wallpapers)',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.palette_outlined, size: 20),
            onPressed: () => CustomizeStudioSheet.show(context, appState),
          ),
          IconButton(
            tooltip: appState.hasUnsyncedChanges
                ? 'Google Drive Backup (Unsynced changes)'
                : 'Google Drive Backup',
            icon: Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(
                  appState.googleAccount != null
                      ? Icons.cloud_done_rounded
                      : Icons.cloud_outlined,
                ),
                if (appState.hasUnsyncedChanges)
                  Positioned(
                    right: -2,
                    top: -2,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: switch (appState.driveSyncStatus) {
                          DriveSyncStatus.error => const Color(0xFFEF4444),
                          DriveSyncStatus.pending => const Color(0xFFF59E0B),
                          DriveSyncStatus.syncing => const Color(0xFF38BDF8),
                          DriveSyncStatus.synced || DriveSyncStatus.idle => const Color(0xFF10B981),
                        },
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Color(appState.prefs.themePreset.cardHex),
                          width: 1.4,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            onPressed: () => CloudAccountSheet.show(context, appState),
          ),
          const SizedBox(width: 2),
        ],
      ),
      floatingActionButton: _homeTab == 0
          ? FloatingActionButton.extended(
              onPressed: () => _showCreateNovelDialog(context),
              icon: const Icon(Icons.add_rounded),
              label: const Text('New Work'),
            )
          : null,
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            isLandscape ? 24 : 22,
            2,
            isLandscape ? 24 : 22,
            isLandscape ? 6 : 10,
          ),
          child: Center(
            heightFactor: 1.0,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Container(
            height: 46,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Color(appState.prefs.themePreset.cardHex).withOpacity(0.95),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Theme.of(context).dividerColor),
            ),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => _goToHomeTab(0),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      decoration: BoxDecoration(
                        color: _homeTab == 0
                            ? colorScheme.primary.withOpacity(0.16)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.auto_stories_outlined,
                            size: 16,
                            color: _homeTab == 0
                                ? colorScheme.primary
                                : colorScheme.onSurface.withOpacity(0.55),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Works',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: _homeTab == 0
                                  ? colorScheme.primary
                                  : colorScheme.onSurface.withOpacity(0.55),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => _goToHomeTab(1),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      decoration: BoxDecoration(
                        color: _homeTab == 1
                            ? colorScheme.primary.withOpacity(0.16)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.psychology_rounded,
                            size: 16,
                            color: _homeTab == 1
                                ? colorScheme.primary
                                : colorScheme.onSurface.withOpacity(0.55),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'Craft AI',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: _homeTab == 1
                                  ? colorScheme.primary
                                  : colorScheme.onSurface.withOpacity(0.55),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => _goToHomeTab(2),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      decoration: BoxDecoration(
                        color: _homeTab == 2
                            ? colorScheme.primary.withOpacity(0.16)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.music_note_rounded,
                            size: 16,
                            color: _homeTab == 2
                                ? colorScheme.primary
                                : colorScheme.onSurface.withOpacity(0.55),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Music',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: _homeTab == 2
                                  ? colorScheme.primary
                                  : colorScheme.onSurface.withOpacity(0.55),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            ),
            ),
          ),
        ),
      ),
      body: PageView(
        controller: _pageController,
        onPageChanged: (idx) => setState(() => _homeTab = idx),
        children: [
          CustomScrollView(
        slivers: [
          // Cool Interactive Dashboard Banner
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: Builder(
                builder: (_) {
                  final themeAccent = Color(appState.prefs.accentColorValue);
                  final cardColor = Color(appState.prefs.customPanelColorValue ??
                      appState.prefs.themePreset.cardHex);
                  return Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: cardColor,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Theme.of(context).dividerColor,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Studio',
                                    style: TextStyle(
                                      fontSize: 24,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: -0.4,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Novels, scripts and journals.',
                                    style: TextStyle(
                                      color: colorScheme.onSurface.withOpacity(0.6),
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            _StatItem(label: 'Works', value: '${allNovels.length}'),
                            const SizedBox(width: 24),
                            _StatItem(label: 'Words', value: '$totalWords'),
                          ],
                        ),
                        const SizedBox(height: 24),
                        Row(
                          children: [
                            _HeaderAction(
                              icon: Icons.psychology_rounded,
                              label: 'Craft AI',
                              onTap: () => CraftAiSheet.show(context, appState: appState),
                            ),
                            const SizedBox(width: 8),
                            _HeaderAction(
                              icon: Icons.bolt_rounded,
                              label: 'Quick Note',
                              onTap: () => _showQuickCaptureSheet(context),
                            ),
                            const Spacer(),
                            PopupMenuButton<String>(
                              tooltip: 'Tools',
                              padding: EdgeInsets.zero,
                              onSelected: (v) {
                                if (v == 'spark') _showPromptSparkDialog(context);
                                if (v == 'import') _importDraftFile(context);
                                if (v == 'trash') TrashSheet.show(context, appState);
                              },
                              itemBuilder: (_) => [
                                const PopupMenuItem(
                                  value: 'spark',
                                  child: Text('Prompt Spark'),
                                ),
                                const PopupMenuItem(
                                  value: 'import',
                                  child: Text('Import File'),
                                ),
                                const PopupMenuItem(
                                  value: 'trash',
                                  child: Text('Trash'),
                                ),
                              ],
                              child: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: colorScheme.onSurface.withOpacity(0.04),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(
                                  Icons.more_horiz_rounded,
                                  size: 16,
                                  color: colorScheme.onSurface.withOpacity(0.6),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),

          // Compact Writing-Type Filter Strip + Sort Menu
          SliverToBoxAdapter(
            child: SizedBox(
              height: 44,
              child: Row(
                children: [
                  Expanded(
                    child: ShaderMask(
                      shaderCallback: (bounds) => const LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [Colors.white, Colors.white, Colors.transparent],
                        stops: [0.0, 0.90, 1.0],
                      ).createShader(bounds),
                      blendMode: BlendMode.dstIn,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.fromLTRB(20, 4, 18, 4),
                      children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: const Text('All', style: TextStyle(fontSize: 11.5)),
                      selected: _typeFilter == null,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _typeFilter = null),
                    ),
                  ),
                  ...WritingProjectType.values.map((t) => Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(t.pluralLabel,
                              style: const TextStyle(fontSize: 11.5)),
                          selected: _typeFilter == t,
                          showCheckmark: false,
                          onSelected: (_) => setState(() => _typeFilter = t),
                        ),
                      )),
                      ],
                      ),
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Sort Works',
                    padding: const EdgeInsets.only(right: 12),
                    icon: Icon(
                      Icons.sort_rounded,
                      size: 19,
                      color: colorScheme.onSurface.withOpacity(0.75),
                    ),
                    onSelected: (v) => setState(() => _sortMode = v),
                    itemBuilder: (_) => [
                      CheckedPopupMenuItem(
                        value: 'recent',
                        checked: _sortMode == 'recent',
                        child: const Text('Recently Edited'),
                      ),
                      CheckedPopupMenuItem(
                        value: 'words',
                        checked: _sortMode == 'words',
                        child: const Text('Most Words'),
                      ),
                      CheckedPopupMenuItem(
                        value: 'title',
                        checked: _sortMode == 'title',
                        child: const Text('Title (A–Z)'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          if (novels.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.library_books_outlined,
                      size: 64,
                      color: colorScheme.primary.withOpacity(0.35),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Your Library is Empty',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Tap "New Novel" to start building your story.',
                      style: TextStyle(color: colorScheme.onSurface.withOpacity(0.6)),
                    ),
                  ],
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 96),
              sliver: SliverLayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.crossAxisExtent;
                  final crossAxisCount = width > 1100
                      ? 4
                      : width > 760
                          ? 3
                          : width > 480
                              ? 2
                              : 1;
                  return SliverGrid(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final novel = novels[index];
                        return _InteractiveNovelCard(
                          novel: novel,
                          onOpen: () => appState.openNovel(novel.id),
                          onTogglePin: () => appState.togglePinNovel(novel.id),
                          onDelete: () => _confirmDeleteNovel(context, novel),
                          onPublish: () => BookPublishSheet.show(context, appState, novel: novel, initialTab: 0),
                        );
                      },
                      childCount: novels.length,
                    ),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: crossAxisCount,
                      crossAxisSpacing: 16,
                      mainAxisSpacing: 16,
                      childAspectRatio: crossAxisCount == 1 ? 2.0 : 1.1,
                    ),
                  );
                },
              ),
            ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 84, top: 8),
              child: Center(
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => AboutCreatorSheet.show(context, appState),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: Text(
                      'Writer\'s Craft™ · Created by Panda · Tap for Links',
                      style: TextStyle(
                        fontSize: 11,
                        color: colorScheme.onSurface.withOpacity(0.45),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
          CraftAiStudioView(appState: appState),
          MusicLibraryPage(appState: appState),
        ],
      ),
    );
  }

  Future<void> _showCreateNovelDialog(BuildContext context) async {
    final titleCtrl = TextEditingController();
    final savedAuthor = appState.prefs.authorName.trim();
    final authorCtrl = TextEditingController(
      text: savedAuthor.isNotEmpty ? savedAuthor : 'Panda',
    );
    WritingProjectType selectedType = _typeFilter ?? WritingProjectType.novel;
    final genreCtrl = TextEditingController(text: selectedType == WritingProjectType.novel ? 'Fantasy' : selectedType.label);
    final synopsisCtrl = TextEditingController();
    int selectedColor = _coverColors.first;
    const quickGenres = ['Fantasy', 'Poetry', 'Romance', 'Sci-Fi', 'Mystery', 'Slice of Life', 'Drama', 'Personal'];

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final colorScheme = Theme.of(ctx).colorScheme;
          final coverColor = Color(selectedColor);
          final previewTitle = titleCtrl.text.trim().isEmpty
              ? 'Your New ${selectedType.label}'
              : titleCtrl.text.trim();
          final previewGenre = genreCtrl.text.trim().isEmpty
              ? 'Fiction'
              : genreCtrl.text.trim();

          return Container(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom,
            ),
            decoration: BoxDecoration(
              color: Color(appState.prefs.themePreset.cardHex).withOpacity(0.98),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
              border: Border.all(color: Theme.of(ctx).dividerColor),
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Drag handle
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: colorScheme.onSurface.withOpacity(0.22),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),

                  // Header Row
                  Row(
                    children: [
                      Icon(Icons.auto_stories_rounded, color: coverColor),
                      const SizedBox(width: 10),
                      const Text(
                        'Create New Project',
                        style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Project Type Selector (Novel, Poetry, Short Story, Screenplay, Journal, Freeform)
                  Text(
                    'WRITING TYPE',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.1,
                      color: colorScheme.onSurface.withOpacity(0.55),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: WritingProjectType.values.map((t) {
                      final active = selectedType == t;
                      return ChoiceChip(
                        label: Text(t.label, style: const TextStyle(fontSize: 11.5)),
                        selected: active,
                        showCheckmark: false,
                        onSelected: (_) => setModalState(() {
                          selectedType = t;
                          if (t != WritingProjectType.novel) {
                            genreCtrl.text = t.label;
                          }
                        }),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),

                  // Book Cover Preview
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: coverColor,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          previewGenre,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          previewTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (authorCtrl.text.trim().isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            'by ${authorCtrl.text.trim()}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Novel Title
                  TextField(
                    controller: titleCtrl,
                    autofocus: true,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) => setModalState(() {}),
                    decoration: InputDecoration(
                      labelText: 'Novel Title',
                      hintText: 'e.g., Echoes of the Monsoon',
                      prefixIcon: const Icon(Icons.title_rounded, size: 19),
                      filled: true,
                      fillColor:
                          colorScheme.surfaceContainerHighest.withOpacity(0.32),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Author Name
                  TextField(
                    controller: authorCtrl,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) => setModalState(() {}),
                    decoration: InputDecoration(
                      labelText: 'Author / Pen Name',
                      prefixIcon: const Icon(Icons.person_outline_rounded, size: 19),
                      filled: true,
                      fillColor:
                          colorScheme.surfaceContainerHighest.withOpacity(0.32),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Quick Genre Chips + Custom Genre Field
                  SizedBox(
                    height: 36,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: quickGenres.map((g) {
                        final selected =
                            genreCtrl.text.trim().toLowerCase() == g.toLowerCase();
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(g, style: const TextStyle(fontSize: 12)),
                            selected: selected,
                            onSelected: (_) => setModalState(() {
                              genreCtrl.text = g;
                            }),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 10),

                  TextField(
                    controller: genreCtrl,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) => setModalState(() {}),
                    decoration: InputDecoration(
                      labelText: 'Genre',
                      prefixIcon: const Icon(Icons.category_outlined, size: 19),
                      filled: true,
                      fillColor:
                          colorScheme.surfaceContainerHighest.withOpacity(0.32),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Short Synopsis
                  TextField(
                    controller: synopsisCtrl,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: 'Short Synopsis (Optional)',
                      hintText: 'A quick hook or summary of your story...',
                      alignLabelWithHint: true,
                      filled: true,
                      fillColor:
                          colorScheme.surfaceContainerHighest.withOpacity(0.32),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Cover Accent Swatches
                  const Text(
                    'Cover Accent Color',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: _coverColors.map((hex) {
                      final active = selectedColor == hex;
                      return GestureDetector(
                        onTap: () => setModalState(() => selectedColor = hex),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: Color(hex),
                            shape: BoxShape.circle,
                            border: active
                                ? Border.all(
                                    color: colorScheme.onSurface,
                                    width: 2.5,
                                  )
                                : null,
                          ),
                          child: active
                              ? const Icon(Icons.check, size: 17, color: Colors.white)
                              : null,
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 20),

                  // Action Buttons
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: coverColor,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          onPressed: () {
                            final novel = appState.createNovel(
                              title: titleCtrl.text,
                              projectType: selectedType,
                              author: authorCtrl.text,
                              genre: genreCtrl.text,
                              synopsis: synopsisCtrl.text,
                              coverColorValue: selectedColor,
                            );
                            Navigator.pop(ctx);
                            appState.openNovel(novel.id);
                          },
                          icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                          label: const Text(
                            'Create & Start Writing',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _importDraftFile(BuildContext context) async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['txt', 'md', 'markdown', 'json', 'writerscraft', 'docx', 'epub', 'html', 'htm', 'rtf', 'pdf', 'png', 'jpg', 'jpeg', 'webp'],
    );
    final path = res?.files.single.path;
    if (path == null || !context.mounted) return;
    try {
      final type = _typeFilter ?? WritingProjectType.novel;
      final lowPath = path.toLowerCase();
      if (lowPath.endsWith('.writerscraft') || lowPath.endsWith('.novelcraft')) {
        final restored = await appState.importExternalFile(path, projectType: type);
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              restored != null
                  ? 'Imported "${restored.title}" from backup!'
                  : 'Backup restored to your library.',
            ),
          ),
        );
        return;
      }
      final imported = await DraftImportService.importFile(
        path,
        projectType: type,
      );
      final novel = appState.importDraftProject(imported, projectType: type);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Imported "${novel.title}" (${imported.nodes.length} ${imported.nodes.length == 1 ? 'page' : 'pages'}).',
          ),
        ),
      );
      appState.openNovel(novel.id);
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not import file: $e')),
      );
    }
  }

  Future<void> _showPromptSparkDialog(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) {
          final prompt = _writingPrompts[_promptIndex % _writingPrompts.length];
          final cs = Theme.of(ctx).colorScheme;
          return AlertDialog(
            title: Row(
              children: [
                Icon(Icons.lightbulb_outline_rounded, color: cs.primary, size: 20),
                const SizedBox(width: 8),
                Text('${prompt.$1} Spark', style: const TextStyle(fontSize: 16.5)),
              ],
            ),
            content: Text(
              prompt.$2,
              style: const TextStyle(fontSize: 14, height: 1.5),
            ),
            actions: [
              TextButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  CraftAiSheet.show(
                    context,
                    appState: appState,
                    initialPrompt: 'Give me 3 unique, evocative prompts for a poem or short story.',
                  );
                },
                icon: const Icon(Icons.psychology_rounded, size: 15),
                label: const Text('Craft AI'),
              ),
              TextButton(
                onPressed: () {
                  setDlg(() => _promptIndex = (_promptIndex + 1) % _writingPrompts.length);
                },
                child: const Text('Next'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Got It'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showQuickCaptureSheet(BuildContext context) async {
    final ctrl = TextEditingController(text: appState.prefs.studioScratchpad);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        decoration: BoxDecoration(
          color: Color(appState.prefs.themePreset.cardHex).withOpacity(0.98),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.all(color: Theme.of(ctx).dividerColor),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.bolt_rounded, color: Theme.of(ctx).colorScheme.primary),
                  const SizedBox(width: 8),
                  const Text(
                    'Quick Capture Scratchpad',
                    style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: ctrl,
                maxLines: 6,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: 'Jot down a sudden poem line, dialogue, or plot twist...',
                  filled: true,
                  fillColor: Theme.of(ctx)
                      .colorScheme
                      .surfaceContainerHighest
                      .withOpacity(0.24),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () {
                  appState.updatePreferences(studioScratchpad: ctrl.text);
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Saved to Quick Capture Scratchpad.')),
                  );
                },
                icon: const Icon(Icons.check_rounded, size: 17),
                label: const Text('Save Note'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDeleteNovel(BuildContext context, NovelProject novel) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Novel?'),
        content: Text(
          'Permanently delete "${novel.title}" and all its pages?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) {
      appState.deleteNovel(novel.id);
    }
  }
}

class _InteractiveNovelCard extends StatefulWidget {
  final NovelProject novel;
  final VoidCallback onOpen;
  final VoidCallback onTogglePin;
  final VoidCallback onDelete;
  final VoidCallback onPublish;

  const _InteractiveNovelCard({
    required this.novel,
    required this.onOpen,
    required this.onTogglePin,
    required this.onDelete,
    required this.onPublish,
  });

  @override
  State<_InteractiveNovelCard> createState() => _InteractiveNovelCardState();
}

class _InteractiveNovelCardState extends State<_InteractiveNovelCard> {
  bool _hovered = false;
  bool _hasCoverImage = false;

  @override
  void initState() {
    super.initState();
    _syncCoverExists();
  }

  @override
  void didUpdateWidget(covariant _InteractiveNovelCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.novel.frontCoverPath != widget.novel.frontCoverPath) {
      _syncCoverExists();
    }
  }

  void _syncCoverExists() {
    final p = widget.novel.frontCoverPath;
    _hasCoverImage = p != null && p.isNotEmpty && File(p).existsSync();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final novel = widget.novel;
    final formatAccent = Color(novel.projectType.distinctColorHex);
    final coverColor = Color(novel.coverColorValue);
    final baseCard = Theme.of(context).cardTheme.color ?? colorScheme.surface;
    final dividerColor = Theme.of(context).dividerColor;

    return RepaintBoundary(
      child: MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          color: baseCard,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: _hovered
                ? formatAccent
                : dividerColor,
            width: _hovered ? 1.5 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onOpen,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Builder(
                builder: (context) {
                  final hasCoverImage = _hasCoverImage;
                  final headerBg = Color.alphaBlend(
                    colorScheme.primary.withOpacity(isDark ? 0.16 : 0.10),
                    baseCard,
                  );
                  final headerFg = hasCoverImage
                      ? Colors.white
                      : colorScheme.onSurface.withOpacity(0.82);
                  final headerIconMuted = hasCoverImage
                      ? Colors.white70
                      : colorScheme.onSurface.withOpacity(0.55);
                  return SizedBox(
                    height: 50,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (hasCoverImage)
                          Image.file(
                            File(novel.frontCoverPath!),
                            fit: BoxFit.cover,
                            cacheWidth: 480,
                          )
                        else
                          Container(
                            decoration: BoxDecoration(
                              color: headerBg,
                              border: Border(
                                bottom: BorderSide(
                                  color: dividerColor.withOpacity(isDark ? 0.6 : 0.85),
                                ),
                              ),
                            ),
                          ),
                        Container(
                          color: hasCoverImage
                              ? Colors.black.withOpacity(0.32)
                              : Colors.transparent,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          child: Row(
                            children: [
                              if (!hasCoverImage) ...[
                                Container(
                                  width: 6.5,
                                  height: 6.5,
                                  decoration: BoxDecoration(
                                    color: colorScheme.primary,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 7),
                              ],
                              Expanded(
                                child: Text(
                                  novel.genre.trim().toLowerCase() ==
                                          novel.projectType.label.toLowerCase()
                                      ? novel.projectType.label
                                      : '${novel.projectType.label} · ${novel.genre}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: headerFg,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                icon: Icon(
                                  novel.isPinned
                                      ? Icons.push_pin_rounded
                                      : Icons.push_pin_outlined,
                                  color: novel.isPinned
                                      ? (hasCoverImage
                                          ? Colors.amberAccent
                                          : colorScheme.primary)
                                      : headerIconMuted,
                                  size: 17,
                                ),
                                tooltip: novel.isPinned ? 'Unpin' : 'Pin to Top',
                                onPressed: widget.onTogglePin,
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                icon: Icon(
                                  Icons.download_rounded,
                                  color: headerFg,
                                  size: 18,
                                ),
                                tooltip: 'Book Covers & Export (.PDF / .EPUB)',
                                onPressed: widget.onPublish,
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                icon: Icon(
                                  Icons.delete_outline_rounded,
                                  color: headerIconMuted,
                                  size: 18,
                                ),
                                tooltip: 'Delete Novel',
                                onPressed: widget.onDelete,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          novel.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (novel.author.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            'by ${novel.author}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: colorScheme.onSurface.withOpacity(0.6),
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Expanded(
                          child: Text(
                            novel.synopsis.isEmpty
                                ? 'Open to organize Arcs, Sub-Arcs, Chapters, and Units in any order.'
                                : novel.synopsis,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.4,
                              color: colorScheme.onSurface.withOpacity(0.72),
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            Text(
                              '${novel.totalArcs} arcs · ${novel.totalChapters} ch · ${novel.totalUnits} units',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                color: colorScheme.onSurface.withOpacity(0.6),
                              ),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: colorScheme.primary.withOpacity(0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '${novel.totalWordCount}w',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: colorScheme.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}


class _StatItem extends StatelessWidget {
  final String label;
  final String value;

  const _StatItem({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
        ),
        Text(
          label,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}

class _HeaderAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _HeaderAction({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: colorScheme.onSurface.withOpacity(0.04),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(icon, size: 16, color: colorScheme.primary),
            const SizedBox(width: 8),
            Text(label, style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13)),
          ],
        ),
      ),
    );
  }
}

