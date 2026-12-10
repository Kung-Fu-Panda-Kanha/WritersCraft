import 'dart:io';
import 'package:flutter/services.dart';

class AppIconOption {
  final String id;
  final String label;
  final String assetPath;
  final int accentHex;

  const AppIconOption({
    required this.id,
    required this.label,
    required this.assetPath,
    required this.accentHex,
  });
}

/// Handles switching between built-in Android launcher icon aliases and pinning
/// a custom user-uploaded image as a Writer's Craft home-screen shortcut.
class AppIconService {
  static const MethodChannel _channel = MethodChannel('writers_craft/app_icon');

  static const List<AppIconOption> builtInIcons = [
    AppIconOption(
      id: 'gold',
      label: 'Obsidian Gold',
      assetPath: 'assets/icon/variants/icon_gold.png',
      accentHex: 0xFFD4AF37,
    ),
    AppIconOption(
      id: 'cyan',
      label: 'Cyber Cyan',
      assetPath: 'assets/icon/variants/icon_cyan.png',
      accentHex: 0xFF38BDF8,
    ),
    AppIconOption(
      id: 'rose',
      label: 'Dusk Rose',
      assetPath: 'assets/icon/variants/icon_rose.png',
      accentHex: 0xFFF472B6,
    ),
    AppIconOption(
      id: 'emerald',
      label: 'Emerald Quill',
      assetPath: 'assets/icon/variants/icon_emerald.png',
      accentHex: 0xFF10B981,
    ),
    AppIconOption(
      id: 'solar',
      label: 'Solar Amber',
      assetPath: 'assets/icon/variants/icon_solar.png',
      accentHex: 0xFFF59E0B,
    ),
    AppIconOption(
      id: 'indigo',
      label: 'Midnight Indigo',
      assetPath: 'assets/icon/variants/icon_indigo.png',
      accentHex: 0xFF818CF8,
    ),
  ];

  static AppIconOption optionById(String id) {
    return builtInIcons.firstWhere(
      (o) => o.id == id,
      orElse: () => builtInIcons.first,
    );
  }

  /// Switches the native Android launcher icon via `<activity-alias>`.
  static Future<bool> setNativeLauncherIcon(String presetId) async {
    if (!Platform.isAndroid) return false;
    try {
      final ok = await _channel.invokeMethod<bool>(
        'setLauncherIcon',
        {'iconId': presetId},
      );
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  /// Pins a home-screen shortcut on Android 8+ using the user's custom uploaded image.
  static Future<bool> pinCustomHomeShortcut({
    required String imagePath,
    String label = "Writer's Craft",
  }) async {
    if (!Platform.isAndroid) return false;
    try {
      final ok = await _channel.invokeMethod<bool>(
        'pinCustomShortcut',
        {'imagePath': imagePath, 'label': label},
      );
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  /// Shares a saved PNG/PDF/EPUB file directly to Instagram, WhatsApp, Telegram via Android Share Sheet.
  static Future<bool> shareFile(String filePath, {String text = ''}) async {
    if (!Platform.isAndroid) return false;
    try {
      final ok = await _channel.invokeMethod<bool>(
        'shareFile',
        {'filePath': filePath, 'text': text},
      );
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  /// Pushes live daily words, goal, streak, and author name to the Android Home-Screen Widget.
  static Future<void> updateHomeWidget({
    required String authorName,
    required int todayWords,
    required int dailyGoal,
    required int streakDays,
    required int totalWorks,
  }) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<bool>('updateHomeWidget', {
        'authorName': authorName,
        'todayWords': todayWords,
        'dailyGoal': dailyGoal,
        'streakDays': streakDays,
        'totalWorks': totalWorks,
      });
    } catch (_) {}
  }

  /// Opens Android's native multi-language Speech-to-Text recognizer (Hindi, English, Urdu, Odia, etc.).
  static Future<String?> startVoiceDictation() async {
    if (!Platform.isAndroid) return null;
    try {
      return await _channel.invokeMethod<String>('startVoiceDictation');
    } catch (_) {
      return null;
    }
  }

  /// Returns a cached file path if Android launched Writer's Craft via "Open with" / Share.
  static Future<String?> getInitialIncomingFile() async {
    if (!Platform.isAndroid) return null;
    try {
      return await _channel.invokeMethod<String>('getInitialIncomingFile');
    } catch (_) {
      return null;
    }
  }

  /// Listens for incoming "Open with" / Share file intents while the app is already running.
  static void listenForIncomingFiles(void Function(String filePath) onFile) {
    if (!Platform.isAndroid) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onIncomingFile' && call.arguments is String) {
        onFile(call.arguments as String);
      }
    });
  }

  /// Renders pages of a PDF to PNG files via Android's native PdfRenderer.
  static Future<List<String>> renderPdfPages(
    String pdfPath,
    String outputDir, {
    int maxPages = 15,
  }) async {
    if (!Platform.isAndroid) return const [];
    try {
      final res = await _channel.invokeMethod<List<dynamic>>('renderPdfPages', {
        'pdfPath': pdfPath,
        'outputDir': outputDir,
        'maxPages': maxPages,
      });
      return (res ?? const []).map((e) => e.toString()).toList();
    } catch (_) {
      return const [];
    }
  }
}
