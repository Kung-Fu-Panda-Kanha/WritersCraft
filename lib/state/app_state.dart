import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import '../models/novel_models.dart';
import '../services/storage_service.dart';
import '../services/google_drive_backup_service.dart';
import '../services/app_icon_service.dart';
import '../services/draft_import_service.dart';
import '../services/markdown_rich_text_converter.dart';
import '../services/studio_audio_service.dart';
import '../services/studio_tts_service.dart';
import '../theme/app_theme.dart';

class NodeSelectionPath {
  final NovelProject novel;
  final List<StoryNode> trail; // From top-level node down to the selected node

  const NodeSelectionPath({
    required this.novel,
    required this.trail,
  });

  StoryNode get node => trail.last;
}

enum DriveSyncStatus { idle, syncing, synced, pending, error }

enum DriveConflictChoice { keepLocal, restoreCloud, mergeBoth }

class AppState extends ChangeNotifier {
  final StorageService _storage = StorageService();
  final GoogleDriveBackupService _driveBackup = GoogleDriveBackupService();
  final StudioAudioService audio = StudioAudioService();
  final StudioTtsService tts = StudioTtsService();
  DriveBackupBundle? _pendingDriveConflict;
  DriveBackupBundle? get pendingDriveConflict => _pendingDriveConflict;
  GoogleBackupAccount? _googleAccount;
  DriveSyncStatus _driveSyncStatus = DriveSyncStatus.idle;
  DriveSyncStatus get driveSyncStatus => _driveSyncStatus;
  GoogleBackupAccount? get googleAccount => _googleAccount;

  List<NovelProject> _novels = [];
  bool _isLoading = true;
  String? _activeNovelId;
  String? _activeNodeId;
  final List<String> _nodeHistory = [];
  String _searchQuery = '';
  bool _focusMode = false;
  bool _showInspector = true;
  StudioPreferences _prefs = StudioPreferences();
  Timer? _saveDebounce;
  Timer? _autoCloudDebounce;
  bool _cloudSyncInFlight = false;
  Timer? _typingNotifyDebounce;
  final ValueNotifier<int> editorTick = ValueNotifier<int>(0);

  List<NovelProject> get novels => _novels;
  bool get isLoading => _isLoading;
  String get searchQuery => _searchQuery;
  bool get focusMode => _focusMode;
  bool get showInspector => _showInspector;
  StudioPreferences get prefs => _prefs;

  String get currentCloudTtsMonthKey {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}';
  }

  int get cloudTtsCharsThisMonth {
    if (_prefs.cloudTtsUsageMonthKey != currentCloudTtsMonthKey) return 0;
    return _prefs.cloudTtsCharsUsedMonth;
  }

  void syncCloudTtsIntoEngine() {
    tts.setCloudTtsConfig(
      apiKey: _prefs.cloudTtsApiKey,
      charsUsed: _prefs.cloudTtsCharsUsedMonth,
      monthKey: _prefs.cloudTtsUsageMonthKey,
      onCharsConsumed: (newTotal, monthKey) {
        _prefs.cloudTtsCharsUsedMonth = newTotal;
        _prefs.cloudTtsUsageMonthKey = monthKey;
        _scheduleSave();
      },
    );
  }
  List<TrashItem> get trashItems => _prefs.trashItems;
  AppThemePreset get themePreset => _prefs.themePreset;

  int get totalStudioWords =>
      _novels.fold<int>(0, (sum, n) => sum + n.totalWordCount);

  int get totalWritingDays {
    final days = <String>{};
    for (final n in _novels) {
      for (final e in n.dailyWordLog.entries) {
        if (e.value > 0) days.add(e.key);
      }
    }
    return days.length;
  }

  int get totalStudioPages {
    int countNodes(List<StoryNode> nodes) =>
        nodes.fold<int>(0, (sum, n) => sum + 1 + countNodes(n.children));
    return _novels.fold<int>(0, (sum, n) => sum + countNodes(n.nodes));
  }

  int get totalLoreEntries =>
      _novels.fold<int>(0, (sum, n) => sum + n.loreEntries.length);

  int get totalMapPins =>
      _novels.fold<int>(0, (sum, n) => sum + n.worldMapPins.length);

  int get todayWordsWritten {
    final now = DateTime.now();
    final key =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    return _novels.fold<int>(0, (sum, n) => sum + (n.dailyWordLog[key] ?? 0));
  }

  /// Aggregated daily word log across all novels, poems, stories, scripts, and journals.
  Map<String, int> get globalDailyWordLog {
    final merged = <String, int>{};
    for (final n in _novels) {
      for (final e in n.dailyWordLog.entries) {
        merged[e.key] = (merged[e.key] ?? 0) + e.value;
      }
    }
    return merged;
  }

  int get globalStreakDays {
    final log = globalDailyWordLog;
    int streak = 0;
    var day = DateTime.now();
    for (int i = 0; i < 365; i++) {
      final key =
          '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
      if ((log[key] ?? 0) > 0) {
        streak++;
      } else if (i > 0) {
        break;
      }
      day = day.subtract(const Duration(days: 1));
    }
    return streak;
  }

  /// True if the user is connected to Google Drive and has modified a project since last backup.
  bool get hasUnsyncedChanges {
    final acc = _googleAccount;
    if (acc == null || _novels.isEmpty) return false;
    final last = acc.lastBackupAt;
    if (last == null) return true;
    return _novels.any((n) => n.updatedAt.isAfter(last));
  }

  void togglePinNovel(String novelId) {
    for (final n in _novels) {
      if (n.id == novelId) {
        n.isPinned = !n.isPinned;
        _scheduleSave();
        notifyListeners();
        return;
      }
    }
  }


  void addCustomSlashCommand(String command, String label, String instruction) {
    var cmd = command.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '-');
    if (cmd.isEmpty) return;
    if (!cmd.startsWith('/')) cmd = '/$cmd';
    _prefs.customSlashCommands.removeWhere((m) => m['command'] == cmd);
    _prefs.customSlashCommands.insert(0, {
      'command': cmd,
      'label': label.trim().isEmpty ? instruction.trim() : label.trim(),
      'instruction': instruction.trim(),
    });
    _storage.savePreferences(_prefs);
    notifyListeners();
  }

  void removeCustomSlashCommand(String command) {
    _prefs.customSlashCommands.removeWhere((m) => m['command'] == command);
    _storage.savePreferences(_prefs);
    notifyListeners();
  }

  void updateAuthorProfile({
    String? authorName,
    String? authorBio,
    String? authorAvatarPath,
    bool clearAvatar = false,
    double? authorAvatarAlignX,
    double? authorAvatarAlignY,
    double? authorAvatarScale,
    int? authorRingColorValue,
    String? authorArchetype,
    String? authorCardStyle,
    int? dailyWordGoal,
    String? authorSignature,
    String? authorStatus,
  }) {
    if (authorName != null) {
      _prefs.authorName = authorName.trim().isEmpty ? 'Panda' : authorName.trim();
    }
    if (authorBio != null) {
      _prefs.authorBio = authorBio.trim();
    }
    if (clearAvatar) {
      _prefs.authorAvatarPath = null;
      _prefs.authorAvatarAlignX = 0.0;
      _prefs.authorAvatarAlignY = 0.0;
      _prefs.authorAvatarScale = 1.0;
    } else if (authorAvatarPath != null) {
      _prefs.authorAvatarPath = authorAvatarPath;
    }
    if (authorAvatarAlignX != null) {
      _prefs.authorAvatarAlignX = authorAvatarAlignX.clamp(-1.0, 1.0);
    }
    if (authorAvatarAlignY != null) {
      _prefs.authorAvatarAlignY = authorAvatarAlignY.clamp(-1.0, 1.0);
    }
    if (authorAvatarScale != null) {
      _prefs.authorAvatarScale = authorAvatarScale.clamp(1.0, 3.0);
    }
    if (authorRingColorValue != null) {
      _prefs.authorRingColorValue = authorRingColorValue;
    }
    if (authorArchetype != null) {
      _prefs.authorArchetype = authorArchetype;
    }
    if (authorCardStyle != null) {
      _prefs.authorCardStyle = authorCardStyle;
    }
    if (dailyWordGoal != null) {
      _prefs.dailyWordGoal = dailyWordGoal.clamp(100, 10000);
    }
    if (authorSignature != null) {
      _prefs.authorSignature = authorSignature.trim();
    }
    if (authorStatus != null) {
      _prefs.authorStatus = authorStatus.trim();
    }
    _storage.savePreferences(_prefs);
    notifyListeners();
  }

  NovelProject? get activeNovel {
    if (_activeNovelId == null) return null;
    for (final n in _novels) {
      if (n.id == _activeNovelId) return n;
    }
    return null;
  }

  NodeSelectionPath? get activeNodePath {
    final novel = activeNovel;
    if (novel == null || _activeNodeId == null) return null;
    final trail = _findTrail(novel.nodes, _activeNodeId!);
    if (trail == null || trail.isEmpty) return null;
    return NodeSelectionPath(novel: novel, trail: trail);
  }

  List<StoryNode>? _findTrail(List<StoryNode> nodes, String targetId) {
    for (final node in nodes) {
      if (node.id == targetId) return [node];
      final childTrail = _findTrail(node.children, targetId);
      if (childTrail != null) return [node, ...childTrail];
    }
    return null;
  }

  String? _findFirstEditableNodeId(NovelProject? novel) {
    if (novel == null || novel.nodes.isEmpty) return null;
    // Prefer the first Unit if one exists, otherwise the first node in the tree.
    String? findFirstOfType(List<StoryNode> list, NodeType type) {
      for (final n in list) {
        if (n.type == type) return n.id;
        final nested = findFirstOfType(n.children, type);
        if (nested != null) return nested;
      }
      return null;
    }

    return findFirstOfType(novel.nodes, NodeType.unit) ?? novel.nodes.first.id;
  }

  Future<void> init() async {
    _isLoading = true;
    notifyListeners();
    _novels = await _storage.loadLibrary();
    _prefs = await _storage.loadPreferences();
    // Restore cached Google account immediately so user stays logged in across restarts & offline
    if (_prefs.cachedGoogleEmail != null && _prefs.cachedGoogleEmail!.isNotEmpty) {
      _googleAccount = GoogleBackupAccount(
        displayName: _prefs.cachedGoogleName ?? _prefs.cachedGoogleEmail!.split('@').first,
        email: _prefs.cachedGoogleEmail!,
        photoUrl: _prefs.cachedGooglePhotoUrl,
        lastBackupAt: _prefs.cachedLastBackupIso != null
            ? DateTime.tryParse(_prefs.cachedLastBackupIso!)
            : null,
      );
    }
    _isLoading = false;
    notifyListeners();
    syncHomeWidget();
    AppIconService.listenForIncomingFiles((path) {
      importExternalFile(path);
    });
    final initialIncoming = await AppIconService.getInitialIncomingFile();
    if (initialIncoming != null && initialIncoming.isNotEmpty) {
      await importExternalFile(initialIncoming);
    }
    // Silently refresh live Google token in the background
    _driveBackup.restoreSession().then((acc) {
      if (acc != null) {
        acc.lastBackupAt = _googleAccount?.lastBackupAt;
        _googleAccount = acc;
        _prefs.cachedGoogleEmail = acc.email;
        _prefs.cachedGoogleName = acc.displayName;
        _prefs.cachedGooglePhotoUrl = acc.photoUrl;
        _storage.savePreferences(_prefs);
        notifyListeners();
      }
    });
  }

  void _scheduleSave() {
    _saveDebounce?.cancel();
    _autoCloudDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 500), () {
      _storage.saveLibrary(_novels);
    });
    _scheduleAutoCloudSync();
  }

  void _scheduleAutoCloudSync() {
    if (!_prefs.autoDriveBackup || _googleAccount == null) return;
    _autoCloudDebounce?.cancel();
    _autoCloudDebounce = Timer(const Duration(seconds: 20), () {
      autoBackupIfEnabled();
    });
  }

  Future<void> autoBackupIfEnabled() async {
    if (!_prefs.autoDriveBackup || _googleAccount == null || _cloudSyncInFlight) {
      return;
    }
    _cloudSyncInFlight = true;
    try {
      await backupToGoogleDrive(isAuto: true);
    } catch (_) {
      // Quiet background failure is already reflected in driveSyncStatus
    } finally {
      _cloudSyncInFlight = false;
    }
  }

  void syncHomeWidget() {
    AppIconService.updateHomeWidget(
      authorName: _prefs.authorName,
      todayWords: todayWordsWritten,
      dailyGoal: _prefs.dailyWordGoal,
      streakDays: globalStreakDays,
      totalWorks: _novels.length,
    );
  }

  Future<void> saveNow() async {
    _saveDebounce?.cancel();
    await _storage.saveLibrary(_novels);
    syncHomeWidget();
  }

  void markAppVersionSeen(String version) {
    if (_prefs.lastSeenAppVersion == version) return;
    _prefs.lastSeenAppVersion = version;
    _storage.savePreferences(_prefs);
  }

  void markWalkthroughCompleted() {
    if (_prefs.hasCompletedWalkthrough) return;
    _prefs.hasCompletedWalkthrough = true;
    _storage.savePreferences(_prefs);
  }

  /// Shiori's familiarity stage that deepens naturally as you chat with her.
  String get shioriBondLabel {
    final c = _prefs.shioriChatCount;
    if (c >= 50) return 'Close Confidante';
    if (c >= 20) return 'Trusted Muse';
    if (c >= 5) return 'Creative Companion';
    return 'New Study Partner';
  }

  void incrementShioriChatCount() {
    _prefs.shioriChatCount = (_prefs.shioriChatCount + 1).clamp(0, 1000000);
    _storage.savePreferences(_prefs);
  }

  void addShioriMemory(String rawNote) {
    final clean = rawNote.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.isEmpty) return;
    final note = clean.length > 160 ? '${clean.substring(0, 157).trimRight()}…' : clean;
    final lower = note.toLowerCase();
    final exists = _prefs.shioriMemories.any((m) => m.toLowerCase() == lower);
    if (exists) return;
    _prefs.shioriMemories.insert(0, note);
    if (_prefs.shioriMemories.length > 24) {
      _prefs.shioriMemories = _prefs.shioriMemories.sublist(0, 24);
    }
    _storage.savePreferences(_prefs);
    notifyListeners();
  }

  void removeShioriMemoryAt(int index) {
    if (index < 0 || index >= _prefs.shioriMemories.length) return;
    _prefs.shioriMemories.removeAt(index);
    _storage.savePreferences(_prefs);
    notifyListeners();
  }

  void clearShioriMemories() {
    _prefs.shioriMemories.clear();
    _storage.savePreferences(_prefs);
    notifyListeners();
  }

  void setThemePreset(AppThemePreset preset) {
    _prefs.themePreset = preset;
    _prefs.accentColorValue = preset.defaultAccentHex;
    _storage.savePreferences(_prefs);
    notifyListeners();
  }

  void updatePreferences({
    AppThemePreset? themePreset,
    int? accentColorValue,
    LiveWallpaperType? liveWallpaper,
    String? customWallpaperPath,
    String? customVideoPath,
    bool clearCustomWallpaper = false,
    int? customBgColorValue,
    int? customPanelColorValue,
    bool resetCustomColors = false,
    double? wallpaperBlur,
    double? wallpaperDim,
    double? panelOpacity,
    double? editorFontSize,
    double? editorLineHeight,
    double? videoPlaybackSpeed,
    bool? wallpaperFitCover,
    int? wallpaperTintValue,
    bool clearWallpaperTint = false,
    bool? batterySaverPause,
    bool? pureMatteInWriteMode,
    bool? autoDriveBackup,
    String? studioPin,
    bool clearStudioPin = false,
    String? studioScratchpad,
    double? wallpaperSpeed,
    String? appIconPreset,
    String? customAppIconPath,
    bool clearCustomAppIcon = false,
    bool? autoLockOnBackground,
    String? geminiApiKey,
    String? preferredAiModel,
    bool? quietEditorialMode,
    bool? shioriVoiceEnabled,
    String? shioriVoiceEngine,
    int? shioriKokoroSid,
    int? narratorKokoroSid,
    String? cloudTtsApiKey,
    int? cloudTtsCharsUsedMonth,
    String? cloudTtsUsageMonthKey,
    String? appVoiceEngine,
    bool? aiSpeakerDetectionEnabled,
  }) {
    if (themePreset != null) _prefs.themePreset = themePreset;
    if (accentColorValue != null) _prefs.accentColorValue = accentColorValue;
    if (liveWallpaper != null) _prefs.liveWallpaper = liveWallpaper;
    if (clearCustomWallpaper) {
      _prefs.customWallpaperPath = null;
      _prefs.customVideoPath = null;
    } else {
      if (customWallpaperPath != null) {
        _prefs.customWallpaperPath = customWallpaperPath;
        _prefs.customVideoPath = null;
      }
      if (customVideoPath != null) {
        _prefs.customVideoPath = customVideoPath;
        _prefs.customWallpaperPath = null;
      }
    }
    if (resetCustomColors) {
      _prefs.customBgColorValue = null;
      _prefs.customPanelColorValue = null;
    } else {
      if (customBgColorValue != null) _prefs.customBgColorValue = customBgColorValue;
      if (customPanelColorValue != null) _prefs.customPanelColorValue = customPanelColorValue;
    }
    if (wallpaperBlur != null) _prefs.wallpaperBlur = wallpaperBlur;
    if (wallpaperDim != null) _prefs.wallpaperDim = wallpaperDim;
    if (panelOpacity != null) _prefs.panelOpacity = panelOpacity;
    if (editorFontSize != null) _prefs.editorFontSize = editorFontSize;
    if (editorLineHeight != null) _prefs.editorLineHeight = editorLineHeight;
    if (videoPlaybackSpeed != null) _prefs.videoPlaybackSpeed = videoPlaybackSpeed;
    if (wallpaperFitCover != null) _prefs.wallpaperFitCover = wallpaperFitCover;
    if (clearWallpaperTint) {
      _prefs.wallpaperTintValue = null;
    } else if (wallpaperTintValue != null) {
      _prefs.wallpaperTintValue = wallpaperTintValue;
    }
    if (batterySaverPause != null) _prefs.batterySaverPause = batterySaverPause;
    if (pureMatteInWriteMode != null) _prefs.pureMatteInWriteMode = pureMatteInWriteMode;
    if (autoDriveBackup != null) _prefs.autoDriveBackup = autoDriveBackup;
    if (clearStudioPin) {
      _prefs.studioPin = null;
    } else if (studioPin != null) {
      _prefs.studioPin = studioPin;
    }
    if (studioScratchpad != null) _prefs.studioScratchpad = studioScratchpad;
    if (wallpaperSpeed != null) _prefs.wallpaperSpeed = wallpaperSpeed.clamp(0.4, 2.0);
    if (appIconPreset != null) _prefs.appIconPreset = appIconPreset;
    if (clearCustomAppIcon) {
      _prefs.customAppIconPath = null;
    } else if (customAppIconPath != null) {
      _prefs.customAppIconPath = customAppIconPath;
    }
    if (autoLockOnBackground != null) _prefs.autoLockOnBackground = autoLockOnBackground;
    if (geminiApiKey != null) _prefs.geminiApiKey = geminiApiKey;
    if (preferredAiModel != null) _prefs.preferredAiModel = preferredAiModel.trim();
    if (quietEditorialMode != null) _prefs.quietEditorialMode = quietEditorialMode;
    if (shioriVoiceEnabled != null) _prefs.shioriVoiceEnabled = shioriVoiceEnabled;
    if (shioriVoiceEngine != null) _prefs.shioriVoiceEngine = shioriVoiceEngine;
    if (shioriKokoroSid != null) _prefs.shioriKokoroSid = shioriKokoroSid;
    if (narratorKokoroSid != null) {
      _prefs.narratorKokoroSid = narratorKokoroSid;
      tts.setNarratorKokoroSid(narratorKokoroSid);
    }
    if (cloudTtsApiKey != null) {
      _prefs.cloudTtsApiKey = cloudTtsApiKey.trim();
      tts.setCloudTtsConfig(apiKey: _prefs.cloudTtsApiKey, charsUsed: _prefs.cloudTtsCharsUsedMonth, monthKey: _prefs.cloudTtsUsageMonthKey);
    }
    if (cloudTtsCharsUsedMonth != null) _prefs.cloudTtsCharsUsedMonth = cloudTtsCharsUsedMonth;
    if (cloudTtsUsageMonthKey != null) _prefs.cloudTtsUsageMonthKey = cloudTtsUsageMonthKey;
    if (appVoiceEngine != null) _prefs.appVoiceEngine = appVoiceEngine;
    if (aiSpeakerDetectionEnabled != null) _prefs.aiSpeakerDetectionEnabled = aiSpeakerDetectionEnabled;
    _storage.savePreferences(_prefs);
    notifyListeners();
  }

  void toggleFocusMode() {
    _focusMode = !_focusMode;
    notifyListeners();
  }

  void toggleInspector() {
    _showInspector = !_showInspector;
    notifyListeners();
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  // --- Novel CRUD ---

  void openNovel(String novelId) {
    _activeNovelId = novelId;
    _searchQuery = '';
    _nodeHistory.clear();
    _activeNodeId = _findFirstEditableNodeId(activeNovel);
    notifyListeners();
  }

  void closeNovel() {
    saveNow();
    if (_prefs.autoDriveBackup && _googleAccount != null) {
      backupToGoogleDrive(isAuto: true).catchError((_) {});
    }
    _activeNovelId = null;
    _activeNodeId = null;
    _nodeHistory.clear();
    _focusMode = false;
    notifyListeners();
  }


  /// Steps to the previous (-1) or next (+1) page in reading order.
  bool selectAdjacentNode(int delta) {
    final novel = activeNovel;
    if (novel == null || _activeNodeId == null) return false;
    final flat = <StoryNode>[];
    void walk(List<StoryNode> list) {
      for (final n in list) {
        flat.add(n);
        walk(n.children);
      }
    }
    walk(novel.nodes);
    final idx = flat.indexWhere((n) => n.id == _activeNodeId);
    if (idx < 0) return false;
    final nextIdx = idx + delta;
    if (nextIdx < 0 || nextIdx >= flat.length) return false;
    _pushNodeHistory(_activeNodeId);
    _activeNodeId = flat[nextIdx].id;
    notifyListeners();
    return true;
  }

  /// Reorders a page up (-1) or down (+1) among its siblings at any nesting depth.
  void moveNodeOrder(StoryNode target, int delta) {
    final novel = activeNovel;
    if (novel == null) return;
    bool reorderIn(List<StoryNode> siblings) {
      final idx = siblings.indexWhere((n) => n.id == target.id);
      if (idx >= 0) {
        final newIdx = idx + delta;
        if (newIdx >= 0 && newIdx < siblings.length) {
          final item = siblings.removeAt(idx);
          siblings.insert(newIdx, item);
          return true;
        }
        return false;
      }
      for (final s in siblings) {
        if (reorderIn(s.children)) return true;
      }
      return false;
    }
    if (reorderIn(novel.nodes)) {
      novel.updatedAt = DateTime.now();
      _scheduleSave();
      notifyListeners();
    }
  }


  void reorderRootNode(int oldIndex, int newIndex) {
    final novel = activeNovel;
    if (novel == null) return;
    if (oldIndex < 0 || oldIndex >= novel.nodes.length) return;
    if (newIndex > oldIndex) newIndex -= 1;
    if (newIndex < 0 || newIndex >= novel.nodes.length) return;
    final moved = novel.nodes.removeAt(oldIndex);
    novel.nodes.insert(newIndex, moved);
    novel.updatedAt = DateTime.now();
    _scheduleSave();
    notifyListeners();
  }

  void _pushNodeHistory(String? previousId) {
    if (previousId == null) return;
    if (_nodeHistory.isEmpty || _nodeHistory.last != previousId) {
      _nodeHistory.add(previousId);
      if (_nodeHistory.length > 50) {
        _nodeHistory.removeAt(0);
      }
    }
  }

  bool _nodeExistsInTree(List<StoryNode> nodes, String targetId) {
    for (final n in nodes) {
      if (n.id == targetId) return true;
      if (_nodeExistsInTree(n.children, targetId)) return true;
    }
    return false;
  }

  void selectNode(String nodeId) {
    if (_activeNodeId == nodeId) return;
    _pushNodeHistory(_activeNodeId);
    _activeNodeId = nodeId;
    notifyListeners();
  }

  /// Navigates to the previous visited page or climbs up one hierarchy level
  /// (Unit -> Chapter -> Sub-Arc -> Arc) inside the active work.
  /// Returns true if navigation occurred, or false when ready to exit to Library.
  bool navigateBackInNovel() {
    final novel = activeNovel;
    if (novel == null) return false;
    while (_nodeHistory.isNotEmpty) {
      final prevId = _nodeHistory.removeLast();
      if (prevId != _activeNodeId && _nodeExistsInTree(novel.nodes, prevId)) {
        _activeNodeId = prevId;
        notifyListeners();
        return true;
      }
    }
    final path = activeNodePath;
    if (path != null && path.trail.length > 1) {
      _activeNodeId = path.trail[path.trail.length - 2].id;
      notifyListeners();
      return true;
    }
    return false;
  }

  NovelProject createNovel({
    required String title,
    WritingProjectType projectType = WritingProjectType.novel,
    String author = '',
    String genre = 'Fiction',
    String synopsis = '',
    int coverColorValue = 0xFF3730A3,
  }) {
    final novel = NovelProject(
      title: title.trim().isEmpty ? 'Untitled ${projectType.label}' : title.trim(),
      projectType: projectType,
      author: author.trim(),
      genre: genre.trim().isEmpty ? projectType.label : genre.trim(),
      synopsis: synopsis.trim(),
      coverColorValue: coverColorValue,
      nodes: <StoryNode>[],
    );
    _novels.insert(0, novel);
    _scheduleSave();
    notifyListeners();
    return novel;
  }

  void deleteNovel(String novelId) {
    final idx = _novels.indexWhere((n) => n.id == novelId);
    if (idx >= 0) {
      final removed = _novels.removeAt(idx);
      _prefs.trashItems.insert(
        0,
        TrashItem(
          title: removed.title,
          isProject: true,
          payload: removed.toJson(),
        ),
      );
      _storage.savePreferences(_prefs);
    }
    if (_activeNovelId == novelId) {
      _activeNovelId = null;
      _activeNodeId = null;
    }
    _scheduleSave();
    notifyListeners();
    syncHomeWidget();
  }

  NovelProject importDraftProject(
    ImportedDraftResult imported, {
    required WritingProjectType projectType,
  }) {
    final novel = NovelProject(
      title: imported.suggestedTitle,
      projectType: projectType,
      author: (imported.suggestedAuthor != null &&
              imported.suggestedAuthor!.trim().isNotEmpty)
          ? imported.suggestedAuthor!.trim()
          : _prefs.authorName,
      synopsis: imported.suggestedSynopsis ?? '',
      genre: projectType.label,
      nodes: imported.nodes,
    );
    _novels.insert(0, novel);
    _scheduleSave();
    notifyListeners();
    syncHomeWidget();
    return novel;
  }

  /// Imports an external .md / .txt / .docx file (e.g. from Android "Open with")
  /// and immediately opens it in the editor.
  Future<NovelProject?> importExternalFile(
    String filePath, {
    WritingProjectType projectType = WritingProjectType.novel,
  }) async {
    try {
      final low = filePath.toLowerCase();
      if (low.endsWith('.json') ||
          low.endsWith('.writerscraft') ||
          low.endsWith('.novelcraft')) {
        String? raw;
        final fileBytes = await File(filePath).readAsBytes();
        // Support ZIP-packaged .writerscraft/.novelcraft backups containing library.json
        if (fileBytes.length >= 2 && fileBytes[0] == 0x50 && fileBytes[1] == 0x4B) {
          final arch = ZipDecoder().decodeBytes(fileBytes);
          for (final entry in arch) {
            if (entry.isFile && entry.name.toLowerCase().endsWith('.json')) {
              raw = utf8.decode(entry.content as List<int>, allowMalformed: true);
              break;
            }
          }
        } else {
          raw = utf8.decode(fileBytes, allowMalformed: true);
        }
        final bundle = raw != null
            ? GoogleDriveBackupService.parseBackupPayload(raw)
            : null;
        if (bundle != null && bundle.novels.isNotEmpty) {
          if (_isLocalStarterOnly()) {
            await _applyBackupBundle(bundle, 'Local Backup File');
          } else {
            // Merge any new or newer works from the opened backup file
            final byId = <String, NovelProject>{for (final n in _novels) n.id: n};
            for (final incoming in bundle.novels) {
              if (!byId.containsKey(incoming.id)) {
                _novels.insert(0, incoming);
              }
            }
            await _storage.saveLibrary(_novels);
            notifyListeners();
          }
          if (_novels.isNotEmpty) {
            openNovel(_novels.first.id);
            return _novels.first;
          }
          return null;
        }
      }
      final imported = await DraftImportService.importFile(
        filePath,
        projectType: projectType,
      );
      final novel = importDraftProject(imported, projectType: projectType);
      openNovel(novel.id);
      return novel;
    } catch (_) {
      return null;
    } finally {
      try {
        final f = File(filePath);
        if (f.parent.path.contains('incoming_') && await f.exists()) {
          await f.parent.delete(recursive: true);
        }
      } catch (_) {}
    }
  }

  void restoreTrashItem(String trashId) {
    final idx = _prefs.trashItems.indexWhere((t) => t.id == trashId);
    if (idx < 0) return;
    final item = _prefs.trashItems.removeAt(idx);
    if (item.isProject) {
      final restored = NovelProject.fromJson(item.payload);
      _novels.insert(0, restored);
    } else {
      final node = StoryNode.fromJson(item.payload);
      NovelProject? target;
      if (item.parentNovelId != null) {
        for (final n in _novels) {
          if (n.id == item.parentNovelId) {
            target = n;
            break;
          }
        }
      }
      target ??= _novels.isNotEmpty ? _novels.first : null;
      if (target != null) {
        target.nodes.add(node);
        target.updatedAt = DateTime.now();
      } else {
        _novels.insert(
          0,
          NovelProject(
            title: item.title,
            author: _prefs.authorName,
            nodes: [node],
          ),
        );
      }
    }
    _storage.savePreferences(_prefs);
    _scheduleSave();
    notifyListeners();
    syncHomeWidget();
  }

  void emptyTrash() {
    _prefs.trashItems.clear();
    _storage.savePreferences(_prefs);
    notifyListeners();
  }


  void updateHierarchyLabels(Map<String, String> labels) {
    final novel = activeNovel;
    if (novel == null) return;
    novel.hierarchyLabels = Map<String, String>.from(labels);
    novel.updatedAt = DateTime.now();
    _scheduleSave();
    notifyListeners();
  }

  // --- Flexible Recursive Node CRUD ---

  void addRootNode(NodeType type, String title) {
    final novel = activeNovel;
    if (novel == null) return;
    final node = StoryNode(
      type: type,
      title: title.trim().isEmpty
          ? '${type.label} ${novel.nodes.length + 1}'
          : title.trim(),
    );
    novel.nodes.add(node);
    _activeNodeId = node.id;
    novel.updatedAt = DateTime.now();
    _scheduleSave();
    notifyListeners();
  }

  void addChildNode(
    StoryNode parent,
    NodeType childType,
    String title, {
    String initialText = '',
  }) {
    final node = StoryNode(
      type: childType,
      title: title.trim().isEmpty
          ? '${childType.label} ${parent.children.length + 1}'
          : title.trim(),
      plainText: initialText,
    );
    parent.children.add(node);
    parent.isExpanded = true;
    _activeNodeId = node.id;
    activeNovel?.updatedAt = DateTime.now();
    _scheduleSave();
    notifyListeners();
  }

  void renameNode(StoryNode node, String newTitle) {
    if (newTitle.trim().isEmpty) return;
    node.title = newTitle.trim();
    node.updatedAt = DateTime.now();
    activeNovel?.updatedAt = DateTime.now();
    _scheduleSave();
    notifyListeners();
  }

  void changeNodeType(StoryNode node, NodeType newType) {
    if (node.type == newType) return;
    node.type = newType;
    node.accentColorValue = newType.defaultColorValue;
    node.updatedAt = DateTime.now();
    activeNovel?.updatedAt = DateTime.now();
    _scheduleSave();
    notifyListeners();
  }

  void toggleNodeExpanded(StoryNode node) {
    node.isExpanded = !node.isExpanded;
    _scheduleSave();
    notifyListeners();
  }

  void moveNodeInList(List<StoryNode> siblings, int oldIndex, int newIndex) {
    if (newIndex < 0 || newIndex >= siblings.length) return;
    final item = siblings.removeAt(oldIndex);
    siblings.insert(newIndex, item);
    activeNovel?.updatedAt = DateTime.now();
    _scheduleSave();
    notifyListeners();
  }

  void deleteNodeFromList(List<StoryNode> siblings, StoryNode target) {
    _prefs.trashItems.insert(
      0,
      TrashItem(
        title: target.title,
        isProject: false,
        parentNovelId: _activeNovelId,
        payload: target.toJson(),
      ),
    );
    _storage.savePreferences(_prefs);
    siblings.removeWhere((n) => n.id == target.id);
    if (activeNodePath == null) {
      _activeNodeId = _findFirstEditableNodeId(activeNovel);
    }
    activeNovel?.updatedAt = DateTime.now();
    _scheduleSave();
    notifyListeners();
  }

  // --- Node Content & Inspector Updates ---

  void updateNodeContent(
    StoryNode node, {
    required String plainText,
    required List<StyleSpan> spans,
  }) {
    final prevWords = node.ownWordCount;
    final prevText = node.plainText;
    node.plainText = plainText;
    _ensureDailyAutoSnapshot(node, prevText);
    final delta = node.ownWordCount - prevWords;
    if (delta > 0 && activeNovel != null) {
      final now = DateTime.now();
      final key = '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      activeNovel!.dailyWordLog[key] = (activeNovel!.dailyWordLog[key] ?? 0) + delta;
    }
    node.spans = spans;
    node.updatedAt = DateTime.now();
    activeNovel?.updatedAt = DateTime.now();
    if (_googleAccount != null && _driveSyncStatus == DriveSyncStatus.synced) {
      _driveSyncStatus = DriveSyncStatus.pending;
    }
    _scheduleSave();
    // Lightweight tick updates only editor counters; debounce heavy full-tree rebuilds
    editorTick.value++;
    _typingNotifyDebounce?.cancel();
    _typingNotifyDebounce = Timer(const Duration(milliseconds: 650), () {
      notifyListeners();
    });
  }

  /// Converts raw Markdown (*, **, ###, >) across all pages of a project
  /// into native rich-text StyleSpans (returns count of pages formatted).
  int formatMarkdownInNovel(NovelProject novel) {
    int count = 0;
    void walk(List<StoryNode> list) {
      for (final n in list) {
        if (MarkdownRichTextConverter.containsMarkdownSyntax(n.plainText)) {
          final converted = MarkdownRichTextConverter.convert(n.plainText);
          n.plainText = converted.plainText;
          n.spans = converted.spans;
          n.updatedAt = DateTime.now();
          count++;
        }
        if (n.children.isNotEmpty) walk(n.children);
      }
    }
    walk(novel.nodes);
    if (count > 0) {
      novel.updatedAt = DateTime.now();
      _scheduleSave();
      notifyListeners();
    }
    return count;
  }

  void updateNodeStoryBeat(StoryNode node, String beat) {
    node.storyBeat = beat;
    node.updatedAt = DateTime.now();
    _scheduleSave();
    notifyListeners();
  }

  void updateNodeMeta(
    StoryNode node, {
    String? title,
    String? povCharacter,
    String? setting,
    String? notes,
    int? targetWordCount,
    WritingStatus? status,
    ScriptDirectionMode? directionMode,
    String? fontPreset,
    String? titleFontPreset,
    bool? titleItalic,
    bool? titleBold,
    bool? centerAligned,
    String? moodTrackId,
    bool clearMoodTrack = false,
    String? moodAmbient,
    String? voiceMemoPath,
    int? accentColorValue,
  }) {
    if (title != null) node.title = title;
    if (povCharacter != null) node.povCharacter = povCharacter;
    if (setting != null) node.setting = setting;
    if (notes != null) node.notes = notes;
    if (targetWordCount != null) node.targetWordCount = targetWordCount;
    if (status != null) node.status = status;
    if (directionMode != null) node.directionMode = directionMode;
    if (fontPreset != null) node.fontPreset = fontPreset;
    if (titleFontPreset != null) node.titleFontPreset = titleFontPreset;
    if (titleItalic != null) node.titleItalic = titleItalic;
    if (titleBold != null) node.titleBold = titleBold;
    if (centerAligned != null) node.centerAligned = centerAligned;
    if (clearMoodTrack) {
      node.moodTrackId = null;
    } else if (moodTrackId != null) {
      node.moodTrackId = moodTrackId;
    }
    if (moodAmbient != null) node.moodAmbient = moodAmbient;
    if (voiceMemoPath != null) node.voiceMemoPath = voiceMemoPath;
    if (accentColorValue != null) node.accentColorValue = accentColorValue;
    node.updatedAt = DateTime.now();
    activeNovel?.updatedAt = DateTime.now();
    _scheduleSave();
    notifyListeners();
  }



  void updateNovelCovers(
    NovelProject novel, {
    String? frontCoverPath,
    bool clearFrontCover = false,
    String? backCoverPath,
    bool clearBackCover = false,
    String? backCoverBlurb,
  }) {
    if (clearFrontCover) {
      novel.frontCoverPath = null;
    } else if (frontCoverPath != null) {
      novel.frontCoverPath = frontCoverPath;
    }
    if (clearBackCover) {
      novel.backCoverPath = null;
    } else if (backCoverPath != null) {
      novel.backCoverPath = backCoverPath;
    }
    if (backCoverBlurb != null) {
      novel.backCoverBlurb = backCoverBlurb;
    }
    novel.updatedAt = DateTime.now();
    _scheduleSave();
    notifyListeners();
  }

  void addPageIllustration(StoryNode node, PageIllustration illustration) {
    node.illustrations.add(illustration);
    node.updatedAt = DateTime.now();
    activeNovel?.updatedAt = DateTime.now();
    _scheduleSave();
    notifyListeners();
  }

  void updatePageIllustrationCaption(
    StoryNode node,
    String illustrationId,
    String caption,
  ) {
    final illus = node.illustrationById(illustrationId);
    if (illus == null) return;
    illus.caption = caption;
    node.updatedAt = DateTime.now();
    activeNovel?.updatedAt = DateTime.now();
    _scheduleSave();
    notifyListeners();
  }

  void removePageIllustration(StoryNode node, String illustrationId) {
    node.illustrations.removeWhere((i) => i.id == illustrationId);
    node.updatedAt = DateTime.now();
    activeNovel?.updatedAt = DateTime.now();
    _scheduleSave();
    notifyListeners();
  }



  void addSoundtrack(SoundtrackItem track) {
    _prefs.soundtracks.add(track);
    _storage.savePreferences(_prefs);
    notifyListeners();
  }

  void removeSoundtrack(String trackId) {
    _prefs.soundtracks.removeWhere((t) => t.id == trackId);
    _storage.savePreferences(_prefs);
    notifyListeners();
  }

  void addTimelineEvent(NovelProject novel, TimelineEvent event) {
    novel.timelineEvents.add(event);
    novel.updatedAt = DateTime.now();
    _scheduleSave();
    notifyListeners();
  }

  void removeTimelineEvent(NovelProject novel, String eventId) {
    novel.timelineEvents.removeWhere((e) => e.id == eventId);
    novel.updatedAt = DateTime.now();
    _scheduleSave();
    notifyListeners();
  }

  void addLoreEntry(NovelProject novel, LoreEntry entry) {
    novel.loreEntries.add(entry);
    novel.updatedAt = DateTime.now();
    _scheduleSave();
    notifyListeners();
  }

  void saveLoreUpdate(NovelProject novel) {
    novel.updatedAt = DateTime.now();
    _scheduleSave();
    notifyListeners();
  }

  void removeLoreEntry(NovelProject novel, String entryId) {
    novel.loreEntries.removeWhere((e) => e.id == entryId);
    novel.updatedAt = DateTime.now();
    _scheduleSave();
    notifyListeners();
  }

  void _ensureDailyAutoSnapshot(StoryNode node, String previousText) {
    final candidate = previousText.trim().length >= 20
        ? previousText
        : node.plainText;
    if (candidate.trim().length < 20) return;
    final now = DateTime.now();
    final todayLabel =
        'Auto · ${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final alreadyHasToday = node.snapshots.any((s) => s.label == todayLabel);
    if (alreadyHasToday) return;
    node.snapshots.add(PageSnapshot(label: todayLabel, plainText: candidate));
    // Keep at most 7 rolling daily auto-snapshots without touching manual snapshots
    final autoSnaps =
        node.snapshots.where((s) => s.label.startsWith('Auto · ')).toList();
    if (autoSnaps.length > 7) {
      final oldestAutoId = autoSnaps.first.id;
      node.snapshots.removeWhere((s) => s.id == oldestAutoId);
    }
  }

  void savePageSnapshot(StoryNode node, String label) {
    node.snapshots.add(PageSnapshot(label: label, plainText: node.plainText));
    if (node.snapshots.length > 25) {
      node.snapshots.removeAt(0);
    }
    node.updatedAt = DateTime.now();
    _scheduleSave();
    notifyListeners();
  }

  void restorePageSnapshot(StoryNode node, PageSnapshot snap) {
    node.plainText = snap.plainText;
    node.spans = [];
    node.updatedAt = DateTime.now();
    activeNovel?.updatedAt = DateTime.now();
    _scheduleSave();
    notifyListeners();
  }

  void deletePageSnapshot(StoryNode node, String snapId) {
    node.snapshots.removeWhere((s) => s.id == snapId);
    _scheduleSave();
    notifyListeners();
  }

  void setNovelWorldMapImage(NovelProject novel, String? imagePath) {
    novel.worldMapImagePath = imagePath;
    novel.updatedAt = DateTime.now();
    _scheduleSave();
    notifyListeners();
  }

  void addWorldMapPin(NovelProject novel, WorldMapPin pin) {
    novel.worldMapPins.add(pin);
    novel.updatedAt = DateTime.now();
    _scheduleSave();
    notifyListeners();
  }

  void removeWorldMapPin(NovelProject novel, String pinId) {
    novel.worldMapPins.removeWhere((p) => p.id == pinId);
    novel.updatedAt = DateTime.now();
    _scheduleSave();
    notifyListeners();
  }

  Future<String?> exportActiveNovel() async {
    final novel = activeNovel;
    if (novel == null) return null;
    await saveNow();
    return _storage.exportNovelMarkdown(novel);
  }


  bool _isLocalStarterOnly() {
    if (_novels.isEmpty) return true;
    if (_novels.length == 1 &&
        _novels.first.title.trim() == 'The Glass Horizon' &&
        _novels.first.totalWordCount <= 160) {
      return true;
    }
    return false;
  }

  Future<String?> signInWithGoogle() async {
    final acc = await _driveBackup.signIn();
    if (acc == null) return null;
    _googleAccount = acc;
    _prefs.cachedGoogleEmail = acc.email;
    _prefs.cachedGoogleName = acc.displayName;
    _prefs.cachedGooglePhotoUrl = acc.photoUrl;
    await _storage.savePreferences(_prefs);
    notifyListeners();

    // If this is a fresh install (starter-only library), auto-restore existing Drive backup!
    if (_isLocalStarterOnly()) {
      try {
        final bundle = await _driveBackup.restoreLibrary();
        if (bundle != null && bundle.novels.isNotEmpty) {
          final msg = await _applyBackupBundle(bundle, 'Google Drive');
          _driveSyncStatus = DriveSyncStatus.synced;
          notifyListeners();
          return msg;
        }
      } catch (_) {}
    } else {
      // Multi-device conflict check: surface diff if Drive has newer or different works
      try {
        final bundle = await _driveBackup.restoreLibrary();
        if (bundle != null && bundle.novels.isNotEmpty) {
          final localIds = _novels.map((n) => n.id).toSet();
          final hasNewCloudWorks =
              bundle.novels.any((n) => !localIds.contains(n.id));
          final localLatest = _novels.isEmpty
              ? DateTime.fromMillisecondsSinceEpoch(0)
              : _novels
                  .map((n) => n.updatedAt)
                  .reduce((a, b) => a.isAfter(b) ? a : b);
          final cloudNewer = bundle.exportedAt != null &&
              bundle.exportedAt!.isAfter(
                localLatest.add(const Duration(minutes: 2)),
              );
          if (hasNewCloudWorks || cloudNewer || bundle.novels.length != _novels.length) {
            _pendingDriveConflict = bundle;
            notifyListeners();
          }
        }
      } catch (_) {}
    }
    return null;
  }

  Future<String> resolveDriveConflict(DriveConflictChoice choice) async {
    final bundle = _pendingDriveConflict;
    _pendingDriveConflict = null;
    if (bundle == null) {
      notifyListeners();
      return 'No sync conflict pending.';
    }
    if (choice == DriveConflictChoice.keepLocal) {
      notifyListeners();
      return await backupToGoogleDrive();
    }
    if (choice == DriveConflictChoice.restoreCloud) {
      final msg = await _applyBackupBundle(bundle, 'Google Drive');
      _driveSyncStatus = DriveSyncStatus.synced;
      notifyListeners();
      return msg;
    }
    // Merge both: keep all local works, add missing cloud works, update older local copies
    final byId = <String, NovelProject>{for (final n in _novels) n.id: n};
    int added = 0;
    int updated = 0;
    for (final cloudNovel in bundle.novels) {
      final existing = byId[cloudNovel.id];
      if (existing == null) {
        _novels.add(cloudNovel);
        added++;
      } else if (cloudNovel.updatedAt.isAfter(existing.updatedAt)) {
        final idx = _novels.indexWhere((n) => n.id == cloudNovel.id);
        if (idx >= 0) {
          _novels[idx] = cloudNovel;
          updated++;
        }
      }
    }
    await _storage.saveLibrary(_novels);
    _driveSyncStatus = DriveSyncStatus.synced;
    notifyListeners();
    return 'Merged Drive backup (+$added new, $updated updated).';
  }

  Future<String> exportNodeMarkdown(StoryNode node) async {
    final dir = await getTemporaryDirectory();
    final safe = node.title
        .replaceAll(RegExp(r'[^A-Za-z0-9._ -]'), '_')
        .trim();
    final fileName = '${safe.isEmpty ? 'chapter' : safe}.md';
    final file = File('${dir.path}/$fileName');
    final buf = StringBuffer('# ${node.title}\n\n');
    if (node.povCharacter.trim().isNotEmpty) {
      buf.writeln('> POV: ${node.povCharacter.trim()}\n');
    }
    buf.writeln(node.plainText.replaceAll(inlineImageTokenRegex, '').trim());
    await file.writeAsString(buf.toString());
    return file.path;
  }

  Future<Map<String, dynamic>> _buildProfileBackupPayload() async {
    String? avatarB64;
    String? avatarExt;
    final path = _prefs.authorAvatarPath;
    if (path != null && path.isNotEmpty) {
      try {
        final f = File(path);
        if (await f.exists()) {
          final bytes = await f.readAsBytes();
          if (bytes.length <= 2 * 1024 * 1024) {
            avatarB64 = base64Encode(bytes);
            final parts = path.split('.');
            avatarExt = parts.length > 1 ? parts.last : 'jpg';
          }
        }
      } catch (_) {}
    }
    return {
      'authorName': _prefs.authorName,
      'authorBio': _prefs.authorBio,
      'authorRingColorValue': _prefs.authorRingColorValue,
      'authorAvatarAlignX': _prefs.authorAvatarAlignX,
      'authorAvatarAlignY': _prefs.authorAvatarAlignY,
      'authorAvatarScale': _prefs.authorAvatarScale,
      'authorArchetype': _prefs.authorArchetype,
      'authorCardStyle': _prefs.authorCardStyle,
      'dailyWordGoal': _prefs.dailyWordGoal,
      'authorSignature': _prefs.authorSignature,
      'authorStatus': _prefs.authorStatus,
      'shioriMemories': _prefs.shioriMemories,
      'shioriChatCount': _prefs.shioriChatCount,
      if (avatarB64 != null) 'avatarBase64': avatarB64,
      if (avatarExt != null) 'avatarExt': avatarExt,
    };
  }

  Future<String> backupToGoogleDrive({bool isAuto = false}) async {
    _driveSyncStatus = DriveSyncStatus.syncing;
    notifyListeners();
    try {
      await saveNow();
      final profilePayload = await _buildProfileBackupPayload();
      await _driveBackup.backupLibrary(
        _novels,
        profile: profilePayload,
        isAuto: isAuto,
      );
      final now = DateTime.now();
      _googleAccount?.lastBackupAt = now;
      _prefs.cachedLastBackupIso = now.toIso8601String();
      _driveSyncStatus = DriveSyncStatus.synced;
      await _storage.savePreferences(_prefs);
      notifyListeners();
      final words = _novels.fold<int>(0, (s, n) => s + n.totalWordCount);
      return 'Backed up ${_novels.length} ${_novels.length == 1 ? 'work' : 'works'} ($words words) to Google Drive!';
    } catch (e) {
      _driveSyncStatus = DriveSyncStatus.error;
      notifyListeners();
      rethrow;
    }
  }

  Future<String> _applyBackupBundle(DriveBackupBundle bundle, String sourceLabel) async {
    if (bundle.novels.isNotEmpty) {
      _novels = bundle.novels;
      _activeNovelId = null;
      _activeNodeId = null;
      await _storage.saveLibrary(_novels);
    }
    final prof = bundle.profile;
    if (prof != null) {
      final restoredName = prof['authorName'] as String?;
      final restoredBio = prof['authorBio'] as String?;
      final restoredRing = (prof['authorRingColorValue'] as num?)?.toInt();
      if (restoredName != null && restoredName.trim().isNotEmpty) {
        _prefs.authorName = restoredName.trim();
      }
      if (restoredBio != null) {
        _prefs.authorBio = restoredBio;
      }
      if (restoredRing != null) {
        _prefs.authorRingColorValue = restoredRing;
      }
      if (prof['authorAvatarAlignX'] is num) {
        _prefs.authorAvatarAlignX =
            (prof['authorAvatarAlignX'] as num).toDouble().clamp(-1.0, 1.0);
      }
      if (prof['authorAvatarAlignY'] is num) {
        _prefs.authorAvatarAlignY =
            (prof['authorAvatarAlignY'] as num).toDouble().clamp(-1.0, 1.0);
      }
      if (prof['authorAvatarScale'] is num) {
        _prefs.authorAvatarScale =
            (prof['authorAvatarScale'] as num).toDouble().clamp(1.0, 3.0);
      }
      if (prof['authorArchetype'] is String) {
        _prefs.authorArchetype = prof['authorArchetype'] as String;
      }
      if (prof['authorCardStyle'] is String) {
        _prefs.authorCardStyle = prof['authorCardStyle'] as String;
      }
      if (prof['dailyWordGoal'] is num) {
        _prefs.dailyWordGoal =
            (prof['dailyWordGoal'] as num).toInt().clamp(100, 10000);
      }
      if (prof['authorSignature'] is String) {
        _prefs.authorSignature = prof['authorSignature'] as String;
      }
      if (prof['authorStatus'] is String) {
        _prefs.authorStatus = prof['authorStatus'] as String;
      }
      if (prof['shioriMemories'] is List) {
        _prefs.shioriMemories = (prof['shioriMemories'] as List)
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .take(24)
            .toList();
      }
      if (prof['shioriChatCount'] is num) {
        _prefs.shioriChatCount = (prof['shioriChatCount'] as num).toInt().clamp(0, 1000000);
      }
      final b64 = prof['avatarBase64'] as String?;
      if (b64 != null && b64.isNotEmpty) {
        try {
          final bytes = base64Decode(b64);
          final docs = await getApplicationDocumentsDirectory();
          final dir = Directory(
            '${docs.path}${Platform.pathSeparator}NovelCraft${Platform.pathSeparator}Profile',
          );
          if (!await dir.exists()) await dir.create(recursive: true);
          final ext = (prof['avatarExt'] as String?) ?? 'jpg';
          final dest = '${dir.path}${Platform.pathSeparator}author_avatar.$ext';
          await File(dest).writeAsBytes(bytes, flush: true);
          _prefs.authorAvatarPath = dest;
        } catch (_) {}
      }
      await _storage.savePreferences(_prefs);
    }
    notifyListeners();
    syncHomeWidget();
    final words = bundle.totalWords;
    return 'Restored ${bundle.novels.length} ${bundle.novels.length == 1 ? 'work' : 'works'} ($words words) from $sourceLabel!';
  }

  Future<String> restoreFromGoogleDrive() async {
    final bundle = await _driveBackup.restoreLibrary();
    if (bundle == null || bundle.novels.isEmpty) {
      throw Exception(
        'No backup found in Google Drive for ${_googleAccount?.email ?? 'this account'}. Make sure you signed into the same Google account.',
      );
    }
    return _applyBackupBundle(bundle, 'Google Drive');
  }

  /// Exports the entire library + Author Profile as a portable .json backup file.
  Future<String> exportLocalBackupFile() async {
    await saveNow();
    final profilePayload = await _buildProfileBackupPayload();
    final jsonPayload = GoogleDriveBackupService.encodeBackupPayload(
      _novels,
      profile: profilePayload,
    );
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(
      '${docs.path}${Platform.pathSeparator}NovelCraft${Platform.pathSeparator}Backups',
    );
    if (!await dir.exists()) await dir.create(recursive: true);
    final now = DateTime.now();
    final stamp =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}';
    final file = File(
      '${dir.path}${Platform.pathSeparator}writers_craft_backup_$stamp.json',
    );
    await file.writeAsString(jsonPayload, flush: true);
    return file.path;
  }

  /// Restores library + Author Profile from a previously exported .json backup file.
  Future<String> restoreFromLocalBackupFile(String filePath) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw Exception('Selected backup file could not be read.');
    }
    final content = await file.readAsString();
    final bundle = GoogleDriveBackupService.parseBackupPayload(content);
    if (bundle == null || bundle.novels.isEmpty) {
      throw Exception('That file does not contain a valid Writer\'s Craft backup.');
    }
    return _applyBackupBundle(bundle, 'backup file');
  }

  Future<void> signOutGoogle() async {
    await _driveBackup.signOut();
    _googleAccount = null;
    _prefs.cachedGoogleEmail = null;
    _prefs.cachedGoogleName = null;
    _prefs.cachedGooglePhotoUrl = null;
    _prefs.cachedLastBackupIso = null;
    await _storage.savePreferences(_prefs);
    notifyListeners();
  }

  @override
  void dispose() {
    _saveDebounce?.cancel();
    _typingNotifyDebounce?.cancel();
    editorTick.dispose();
    audio.dispose();
    tts.dispose();
    super.dispose();
  }
}
