import 'package:flutter/material.dart';
import '../models/novel_models.dart';
import '../services/studio_audio_service.dart';

enum AppThemePreset {
  obsidian('Obsidian Noir', true, 0xFF0A0B0E, 0xFF12141A, 0xFF9BA8C7),
  quietInk('Quiet Ink', true, 0xFF0C0D10, 0xFF13151A, 0xFFA8B0BF),
  midnight('Midnight Slate', true, 0xFF0D111A, 0xFF151B28, 0xFF818CF8),
  forest('Deep Pine', true, 0xFF08110F, 0xFF101C18, 0xFF5EEAD4),
  sakura('Dusk Rose', true, 0xFF130D12, 0xFF1D141B, 0xFFF472B6),
  cyber('Cyber Cyan', true, 0xFF070A12, 0xFF101524, 0xFF38BDF8),
  paper('Editorial Paper', false, 0xFFF5F4F0, 0xFFFFFFFF, 0xFF374151),
  sepia('Warm Sepia', false, 0xFFF2EAD8, 0xFFFCF7EC, 0xFF8C4A27);

  const AppThemePreset(
    this.label,
    this.isDark,
    this.bgHex,
    this.cardHex,
    this.defaultAccentHex,
  );
  final String label;
  final bool isDark;
  final int bgHex;
  final int cardHex;
  final int defaultAccentHex;

  static AppThemePreset fromName(String? name) {
    return AppThemePreset.values.firstWhere(
      (e) => e.name == name,
      orElse: () => AppThemePreset.obsidian,
    );
  }
}

enum LiveWallpaperType {
  none('Minimal Matte (Coolest)', 'Zero animation · Best battery & focus'),
  starfield('Deep Space Stars', 'Subtle slow-drifting starfield'),
  aurora('Subtle Aurora', 'Muted atmospheric night glow'),
  rain('Monsoon Rain', 'Calm dark rain streaks'),
  fireflies('Night Embers', 'Soft warm drifting fireflies'),
  constellationDrift('Constellation Drift', 'Linking obsidian star nodes'),
  snowfall('Midnight Snowfall', 'Soft depth-layered silver flakes'),
  obsidianHorizon('Obsidian Horizon', 'Minimalist perspective grid shimmer'),
  cyberGrid('Cyber Grid Pulse', 'Futuristic neon laser pulse horizon'),
  nebulaDust('Nebula Dust', 'Weightless cosmic mist & stardust'),
  sakura('Sakura Petals', 'Gentle floating petals');

  const LiveWallpaperType(this.label, this.description);
  final String label;
  final String description;

  static LiveWallpaperType fromName(String? name) {
    return LiveWallpaperType.values.firstWhere(
      (e) => e.name == name,
      orElse: () => LiveWallpaperType.none,
    );
  }
}

class StudioPreferences {
  AppThemePreset themePreset;
  int accentColorValue;
  LiveWallpaperType liveWallpaper;
  String? customWallpaperPath;
  String? customVideoPath;
  int? customBgColorValue;
  int? customPanelColorValue;
  double videoPlaybackSpeed;
  bool wallpaperFitCover;
  int? wallpaperTintValue;
  bool batterySaverPause;
  bool pureMatteInWriteMode;
  bool autoDriveBackup;
  double wallpaperBlur;
  double wallpaperDim;
  double panelOpacity;
  double editorFontSize;
  double editorLineHeight;
  String? studioPin;
  String studioScratchpad;
  List<SoundtrackItem> soundtracks;
  String authorName;
  String authorBio;
  String? authorAvatarPath;
  double authorAvatarAlignX;
  double authorAvatarAlignY;
  double authorAvatarScale;
  int authorRingColorValue;
  String authorArchetype;
  String authorCardStyle; // 'holographic', 'carbon', 'solar'
  int dailyWordGoal;
  double wallpaperSpeed;
  String appIconPreset;
  String? customAppIconPath;
  String authorSignature;
  String authorStatus;
  bool autoLockOnBackground;
  String? cachedGoogleEmail;
  String? cachedGoogleName;
  String? cachedGooglePhotoUrl;
  String? cachedLastBackupIso;
  List<TrashItem> trashItems;
  String geminiApiKey;
  String preferredAiModel;
  List<Map<String, String>> customSlashCommands;
  bool quietEditorialMode;
  String lastSeenAppVersion;
  bool hasCompletedWalkthrough;
  List<String> shioriMemories;
  int shioriChatCount;
  bool shioriVoiceEnabled;
  String shioriVoiceEngine;
  int shioriKokoroSid;
  int narratorKokoroSid;
  String cloudTtsApiKey;
  int cloudTtsCharsUsedMonth;
  String cloudTtsUsageMonthKey;
  String appVoiceEngine;
  bool aiSpeakerDetectionEnabled;

  StudioPreferences({
    this.themePreset = AppThemePreset.obsidian,
    int? accentColorValue,
    this.liveWallpaper = LiveWallpaperType.none,
    this.customWallpaperPath,
    this.customVideoPath,
    this.customBgColorValue,
    this.customPanelColorValue,
    this.videoPlaybackSpeed = 0.75,
    this.wallpaperFitCover = true,
    this.wallpaperTintValue,
    this.batterySaverPause = true,
    this.pureMatteInWriteMode = true,
    this.autoDriveBackup = false,
    this.wallpaperBlur = 0.0,
    this.wallpaperDim = 0.45,
    this.panelOpacity = 0.90,
    this.editorFontSize = 16.5,
    this.editorLineHeight = 1.85,
    this.studioPin,
    this.studioScratchpad = '',
    List<SoundtrackItem>? soundtracks,
    this.authorName = 'Panda',
    this.authorBio = 'Crafting worlds, one chapter at a time.',
    this.authorAvatarPath,
    this.authorAvatarAlignX = 0.0,
    this.authorAvatarAlignY = 0.0,
    this.authorAvatarScale = 1.0,
    this.authorRingColorValue = 0xFF38BDF8,
    this.authorArchetype = 'Worldbuilder',
    this.authorCardStyle = 'holographic',
    this.dailyWordGoal = 1000,
    this.wallpaperSpeed = 1.0,
    this.appIconPreset = 'gold',
    this.customAppIconPath,
    this.authorSignature = "— Written in Writer's Craft",
    this.authorStatus = 'In the Zone',
    this.autoLockOnBackground = false,
    this.cachedGoogleEmail,
    this.cachedGoogleName,
    this.cachedGooglePhotoUrl,
    this.cachedLastBackupIso,
    List<TrashItem>? trashItems,
    this.geminiApiKey = '',
    this.preferredAiModel = '',
    List<Map<String, String>>? customSlashCommands,
    this.quietEditorialMode = false,
    this.lastSeenAppVersion = '',
    this.hasCompletedWalkthrough = false,
    List<String>? shioriMemories,
    this.shioriChatCount = 0,
    this.shioriVoiceEnabled = true,
    this.shioriVoiceEngine = 'kokoro',
    this.shioriKokoroSid = 39,
    this.narratorKokoroSid = 26,
    this.cloudTtsApiKey = '',
    this.cloudTtsCharsUsedMonth = 0,
    this.cloudTtsUsageMonthKey = '',
    this.appVoiceEngine = 'kokoro',
    this.aiSpeakerDetectionEnabled = true,
  })  : accentColorValue = accentColorValue ?? themePreset.defaultAccentHex,
        customSlashCommands = customSlashCommands ?? [],
        soundtracks = soundtracks ?? <SoundtrackItem>[],
        trashItems = trashItems ?? <TrashItem>[],
        shioriMemories = shioriMemories ?? <String>[];

  Map<String, dynamic> toJson() => {
        'themePreset': themePreset.name,
        'accentColorValue': accentColorValue,
        'liveWallpaper': liveWallpaper.name,
        'customWallpaperPath': customWallpaperPath,
        'customVideoPath': customVideoPath,
        'customBgColorValue': customBgColorValue,
        'customPanelColorValue': customPanelColorValue,
        'videoPlaybackSpeed': videoPlaybackSpeed,
        'wallpaperFitCover': wallpaperFitCover,
        'wallpaperTintValue': wallpaperTintValue,
        'batterySaverPause': batterySaverPause,
        'pureMatteInWriteMode': pureMatteInWriteMode,
        'autoDriveBackup': autoDriveBackup,
        'wallpaperBlur': wallpaperBlur,
        'wallpaperDim': wallpaperDim,
        'panelOpacity': panelOpacity,
        'editorFontSize': editorFontSize,
        'editorLineHeight': editorLineHeight,
        'studioPin': studioPin,
        'studioScratchpad': studioScratchpad,
        'soundtracks': soundtracks.map((s) => s.toJson()).toList(),
        'authorName': authorName,
        'authorBio': authorBio,
        'authorAvatarPath': authorAvatarPath,
        'authorAvatarAlignX': authorAvatarAlignX,
        'authorAvatarAlignY': authorAvatarAlignY,
        'authorAvatarScale': authorAvatarScale,
        'authorRingColorValue': authorRingColorValue,
        'authorArchetype': authorArchetype,
        'authorCardStyle': authorCardStyle,
        'dailyWordGoal': dailyWordGoal,
        'wallpaperSpeed': wallpaperSpeed,
        'appIconPreset': appIconPreset,
        'customAppIconPath': customAppIconPath,
        'authorSignature': authorSignature,
        'authorStatus': authorStatus,
        'autoLockOnBackground': autoLockOnBackground,
        'cachedGoogleEmail': cachedGoogleEmail,
        'cachedGoogleName': cachedGoogleName,
        'cachedGooglePhotoUrl': cachedGooglePhotoUrl,
        'cachedLastBackupIso': cachedLastBackupIso,
        'trashItems': trashItems.map((t) => t.toJson()).toList(),
        'geminiApiKey': geminiApiKey,
        'preferredAiModel': preferredAiModel,
        'customSlashCommands': customSlashCommands,
        'quietEditorialMode': quietEditorialMode,
        'lastSeenAppVersion': lastSeenAppVersion,
        'hasCompletedWalkthrough': hasCompletedWalkthrough,
        'shioriMemories': shioriMemories,
        'shioriChatCount': shioriChatCount,
        'shioriVoiceEnabled': shioriVoiceEnabled,
        'shioriVoiceEngine': shioriVoiceEngine,
        'shioriKokoroSid': shioriKokoroSid,
        'narratorKokoroSid': narratorKokoroSid,
        'cloudTtsApiKey': cloudTtsApiKey,
        'cloudTtsCharsUsedMonth': cloudTtsCharsUsedMonth,
        'cloudTtsUsageMonthKey': cloudTtsUsageMonthKey,
        'appVoiceEngine': appVoiceEngine,
        'aiSpeakerDetectionEnabled': aiSpeakerDetectionEnabled,
      };

  factory StudioPreferences.fromJson(Map<String, dynamic> json) {
    final preset = AppThemePreset.fromName(json['themePreset'] as String?);
    return StudioPreferences(
      themePreset: preset,
      accentColorValue:
          (json['accentColorValue'] as num?)?.toInt() ?? preset.defaultAccentHex,
      liveWallpaper: LiveWallpaperType.fromName(json['liveWallpaper'] as String?),
      customWallpaperPath: json['customWallpaperPath'] as String?,
      customVideoPath: json['customVideoPath'] as String?,
      customBgColorValue: (json['customBgColorValue'] as num?)?.toInt(),
      customPanelColorValue: (json['customPanelColorValue'] as num?)?.toInt(),
      videoPlaybackSpeed: (json['videoPlaybackSpeed'] as num?)?.toDouble() ?? 0.75,
      wallpaperFitCover: json['wallpaperFitCover'] != false,
      wallpaperTintValue: (json['wallpaperTintValue'] as num?)?.toInt(),
      batterySaverPause: json['batterySaverPause'] != false,
      pureMatteInWriteMode: json['pureMatteInWriteMode'] != false,
      autoDriveBackup: json['autoDriveBackup'] == true,
      wallpaperBlur: (json['wallpaperBlur'] as num?)?.toDouble() ?? 0.0,
      wallpaperDim: (json['wallpaperDim'] as num?)?.toDouble() ?? 0.45,
      panelOpacity: (json['panelOpacity'] as num?)?.toDouble() ?? 0.90,
      editorFontSize: (json['editorFontSize'] as num?)?.toDouble() ?? 16.5,
      editorLineHeight: (json['editorLineHeight'] as num?)?.toDouble() ?? 1.85,
      studioPin: json['studioPin'] as String?,
      studioScratchpad: json['studioScratchpad'] as String? ?? '',
      soundtracks: (json['soundtracks'] as List<dynamic>? ?? [])
          .map((e) => SoundtrackItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      authorName: (json['authorName'] as String?)?.trim().isNotEmpty == true
          ? (json['authorName'] as String)
          : 'Panda',
      authorBio: json['authorBio'] as String? ?? 'Crafting worlds, one chapter at a time.',
      authorAvatarPath: json['authorAvatarPath'] as String?,
      authorAvatarAlignX: ((json['authorAvatarAlignX'] as num?)?.toDouble() ?? 0.0).clamp(-1.0, 1.0),
      authorAvatarAlignY: ((json['authorAvatarAlignY'] as num?)?.toDouble() ?? 0.0).clamp(-1.0, 1.0),
      authorAvatarScale: ((json['authorAvatarScale'] as num?)?.toDouble() ?? 1.0).clamp(1.0, 3.0),
      authorRingColorValue: (json['authorRingColorValue'] as num?)?.toInt() ?? 0xFF38BDF8,
      authorArchetype: json['authorArchetype'] as String? ?? 'Worldbuilder',
      authorCardStyle: json['authorCardStyle'] as String? ?? 'holographic',
      dailyWordGoal: ((json['dailyWordGoal'] as num?)?.toInt() ?? 1000).clamp(100, 10000),
      wallpaperSpeed: ((json['wallpaperSpeed'] as num?)?.toDouble() ?? 1.0).clamp(0.4, 2.0),
      appIconPreset: json['appIconPreset'] as String? ?? 'gold',
      customAppIconPath: json['customAppIconPath'] as String?,
      authorSignature: json['authorSignature'] as String? ?? "— Written in Writer's Craft",
      authorStatus: json['authorStatus'] as String? ?? 'In the Zone',
      autoLockOnBackground: json['autoLockOnBackground'] == true,
      cachedGoogleEmail: json['cachedGoogleEmail'] as String?,
      cachedGoogleName: json['cachedGoogleName'] as String?,
      cachedGooglePhotoUrl: json['cachedGooglePhotoUrl'] as String?,
      cachedLastBackupIso: json['cachedLastBackupIso'] as String?,
      trashItems: (json['trashItems'] as List<dynamic>? ?? [])
          .map((e) => TrashItem.fromJson(e as Map<String, dynamic>))
          .where((t) => DateTime.now().difference(t.deletedAt).inDays <= 30)
          .toList(),
      geminiApiKey: json['geminiApiKey'] as String? ?? '',
      preferredAiModel: json['preferredAiModel'] as String? ?? '',
      customSlashCommands: (json['customSlashCommands'] as List<dynamic>? ?? [])
          .whereType<Map>()
          .map((m) => {
                'command': (m['command'] ?? '').toString(),
                'label': (m['label'] ?? '').toString(),
                'instruction': (m['instruction'] ?? '').toString(),
              })
          .where((m) => m['command']!.isNotEmpty)
          .toList(),
      quietEditorialMode: json['quietEditorialMode'] == true,
      lastSeenAppVersion: json['lastSeenAppVersion'] as String? ?? '',
      hasCompletedWalkthrough: json['hasCompletedWalkthrough'] == true,
      shioriMemories: (json['shioriMemories'] as List<dynamic>? ?? [])
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .take(24)
          .toList(),
      shioriChatCount: ((json['shioriChatCount'] as num?)?.toInt() ?? 0).clamp(0, 1000000),
      shioriVoiceEnabled: json['shioriVoiceEnabled'] != false,
      shioriVoiceEngine: (json['shioriVoiceEngine'] as String?) ?? 'kokoro',
      shioriKokoroSid: ((json['shioriKokoroSid'] as num?)?.toInt() ?? 39).clamp(0, 52),
      narratorKokoroSid: ((json['narratorKokoroSid'] as num?)?.toInt() ?? 26).clamp(0, 52),
      cloudTtsApiKey: (json['cloudTtsApiKey'] as String?) ?? '',
      cloudTtsCharsUsedMonth: ((json['cloudTtsCharsUsedMonth'] as num?)?.toInt() ?? 0).clamp(0, 2000000),
      cloudTtsUsageMonthKey: (json['cloudTtsUsageMonthKey'] as String?) ?? '',
      appVoiceEngine: (json['appVoiceEngine'] as String?) ?? 'kokoro',
      aiSpeakerDetectionEnabled: json['aiSpeakerDetectionEnabled'] != false,
    );
  }
}

class AppTheme {
  static const List<int> accentSwatches = [
    0xFF9BA8C7, // Muted Platinum (Default Editorial)
    0xFFD4AF37, // Brushed Gold
    0xFF818CF8, // Soft Indigo
    0xFF5EEAD4, // Muted Teal
    0xFF38BDF8, // Sky Cyan
    0xFFF472B6, // Dusk Rose
    0xFFF59E0B, // Warm Amber
    0xFFE5E7EB, // Pure Silver
  ];

  static ThemeData buildTheme(StudioPreferences prefs) {
    final preset = prefs.themePreset;
    final brightness = preset.isDark ? Brightness.dark : Brightness.light;
    final accent = Color(prefs.accentColorValue);
    final surface = Color(prefs.customBgColorValue ?? preset.bgHex);
    final cardColor =
        Color(prefs.customPanelColorValue ?? preset.cardHex).withOpacity(prefs.panelOpacity);
    final borderColor = preset.isDark
        ? Colors.white.withOpacity(0.06)
        : Colors.black.withOpacity(0.06);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: ColorScheme.fromSeed(
        seedColor: accent,
        brightness: brightness,
        surface: surface,
        primary: accent,
      ),
      scaffoldBackgroundColor: Colors.transparent,
      cardTheme: CardThemeData(
        color: cardColor,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: borderColor, width: 1),
        ),
      ),
      dividerColor: borderColor,
      appBarTheme: AppBarTheme(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        toolbarHeight: 56,
      ),
    );
  }

  /// Curated literary font presets available across Editor, Titles, and Book View.
  static const List<(String, String)> fontPresets = [
    ('system', 'System'),
    ('serif', 'Literary Serif'),
    ('garamond', 'Classic Book'),
    ('editorial', 'Editorial Serif'),
    ('sans', 'Modern Sans'),
    ('condensed', 'Display Sans'),
    ('calligraphy', 'Poetic Script'),
    ('mono', 'Typewriter'),
  ];

  static String fontPresetLabel(String preset) {
    for (final item in fontPresets) {
      if (item.$1 == preset) return item.$2;
    }
    return preset.isEmpty ? 'System' : preset[0].toUpperCase() + preset.substring(1);
  }

  /// Adapts a chosen literary ink color so it remains crisp and legible on both
  /// light paper themes and dark obsidian themes.
  static Color adaptiveInkColor(int colorValue, Brightness brightness) {
    final base = Color(colorValue);
    final hsl = HSLColor.fromColor(base);
    if (brightness == Brightness.dark && hsl.lightness < 0.62) {
      return hsl.withLightness(0.68).withSaturation((hsl.saturation * 0.92).clamp(0.0, 1.0)).toColor();
    }
    if (brightness == Brightness.light && hsl.lightness > 0.48) {
      return hsl.withLightness(0.38).toColor();
    }
    return base;
  }

  /// Cross-platform font fallback stack for multi-script Unicode rendering.
  static List<String> fontFallbacksForPreset(String preset) {
    switch (preset) {
      case 'garamond':
        return const [
          'EB Garamond',
          'Garamond',
          'Palatino',
          'Baskerville',
          'Georgia',
          'Noto Serif',
          'Noto Serif Devanagari',
          'Noto Serif Oriya',
          'Noto Serif Bengali',
          'serif',
        ];
      case 'editorial':
        return const [
          'Literata',
          'Merriweather',
          'Lora',
          'Bookerly',
          'Georgia',
          'Noto Serif',
          'Noto Serif Devanagari',
          'Noto Serif Oriya',
          'Noto Serif Bengali',
          'serif',
        ];
      case 'serif':
        return const [
          'Georgia',
          'Noto Serif',
          'Noto Serif Devanagari',
          'Noto Serif Oriya',
          'Noto Serif Bengali',
          'Noto Naskh Arabic',
          'Noto Serif CJK SC',
          'serif',
        ];
      case 'condensed':
        return const [
          'sans-serif-condensed',
          'Roboto Condensed',
          'Arial Narrow',
          'Noto Sans',
          'Noto Sans Devanagari',
          'Noto Sans Oriya',
          'sans-serif',
        ];
      case 'calligraphy':
        return const [
          'cursive',
          'Snell Roundhand',
          'Apple Chancery',
          'Georgia',
          'Noto Serif',
          'serif',
        ];
      case 'mono':
        return const [
          'JetBrains Mono',
          'SF Mono',
          'Consolas',
          'Noto Sans Mono',
          'Noto Sans Devanagari',
          'Noto Sans Oriya',
          'monospace',
        ];
      case 'sans':
        return const [
          'Inter',
          'Roboto',
          'Segoe UI',
          'SF Pro Text',
          'Noto Sans',
          'Noto Sans Devanagari',
          'Noto Sans Oriya',
          'Noto Sans Bengali',
          'Noto Sans Arabic',
          'Noto Sans CJK SC',
          'sans-serif',
        ];
      case 'system':
      default:
        return const [
          'Noto Sans',
          'Noto Sans Devanagari',
          'Noto Sans Oriya',
          'Noto Sans Bengali',
          'Noto Sans Tamil',
          'Noto Sans Telugu',
          'Noto Sans Arabic',
          'Noto Sans Hebrew',
          'Noto Sans CJK SC',
          'Roboto',
          'Segoe UI',
          'SF Pro Text',
        ];
    }
  }

  static String? primaryFontFamilyForPreset(String preset) {
    switch (preset) {
      case 'garamond':
      case 'editorial':
      case 'serif':
        return 'serif';
      case 'condensed':
        return 'sans-serif-condensed';
      case 'calligraphy':
        return 'cursive';
      case 'mono':
        return 'monospace';
      case 'sans':
        return 'sans-serif';
      case 'system':
      default:
        return null;
    }
  }

  static TextStyle styledNodeTitle({
    required String fontPreset,
    required bool italic,
    required bool bold,
    required double fontSize,
    Color? color,
    double? height,
    double? letterSpacing,
    FontWeight? normalWeight,
    FontWeight? boldWeight,
  }) {
    return TextStyle(
      fontSize: fontSize,
      fontWeight: bold ? (boldWeight ?? FontWeight.w700) : (normalWeight ?? FontWeight.w400),
      fontStyle: italic ? FontStyle.italic : FontStyle.normal,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
      fontFamily: primaryFontFamilyForPreset(fontPreset),
      fontFamilyFallback: fontFallbacksForPreset(fontPreset),
    );
  }
}
