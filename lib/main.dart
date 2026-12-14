import 'dart:io';
import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'services/app_icon_service.dart';
import 'screens/library_screen.dart';
import 'screens/workspace_screen.dart';
import 'state/app_state.dart';
import 'theme/app_theme.dart';
import 'widgets/pin_lock_overlay.dart';
import 'widgets/wallpaper_backdrop.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Tune image cache for lean phone memory on Android vs spacious desktop cache on Windows/Linux.
  PaintingBinding.instance.imageCache.maximumSizeBytes =
      Platform.isAndroid ? (80 << 20) : (160 << 20);
  runApp(const NovelCraftApp());
}

/// Enables smooth mouse, trackpad, stylus & touch scrolling across Windows, Linux, and Android.
class _StudioScrollBehavior extends MaterialScrollBehavior {
  const _StudioScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
        PointerDeviceKind.unknown,
      };
}

class NovelCraftApp extends StatefulWidget {
  const NovelCraftApp({super.key});

  @override
  State<NovelCraftApp> createState() => _NovelCraftAppState();
}

class _NovelCraftAppState extends State<NovelCraftApp>
    with WidgetsBindingObserver {
  final AppState _appState = AppState();
  bool _showSplash = true;
  bool _pinUnlocked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _appState.init();
    Future.delayed(const Duration(milliseconds: 1100), () {
      if (mounted) setState(() => _showSplash = false);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _appState.saveNow();
      if (state == AppLifecycleState.paused) {
        _appState.autoBackupIfEnabled();
      }
      if (state == AppLifecycleState.paused &&
          _appState.prefs.autoLockOnBackground &&
          (_appState.prefs.studioPin ?? '').length == 4) {
        if (mounted) setState(() => _pinUnlocked = false);
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _appState.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _appState,
      builder: (context, _) {
        return MaterialApp(
          title: "Writer's Craft",
          debugShowCheckedModeBanner: false,
          scrollBehavior: const _StudioScrollBehavior(),
          theme: AppTheme.buildTheme(_appState.prefs),
          themeAnimationDuration: const Duration(milliseconds: 260),
          themeAnimationCurve: Curves.easeOutCubic,
          home: WallpaperBackdrop(
            prefs: _appState.prefs,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 350),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              child: (_showSplash || _appState.isLoading)
                  ? _SplashView(key: const ValueKey('splash'), prefs: _appState.prefs)
                  : (!_pinUnlocked && (_appState.prefs.studioPin ?? '').length == 4)
                      ? PinLockOverlay(
                          key: const ValueKey('pin_lock'),
                          expectedPin: _appState.prefs.studioPin!,
                          onUnlocked: () => setState(() => _pinUnlocked = true),
                        )
                      : _appState.activeNovel == null
                      ? LibraryScreen(
                          key: const ValueKey('library'),
                          appState: _appState,
                        )
                      : WorkspaceScreen(
                          key: ValueKey('workspace_${_appState.activeNovel!.id}'),
                          appState: _appState,
                        ),
            ),
          ),
        );
      },
    );
  }
}

class _SplashView extends StatelessWidget {
  final StudioPreferences prefs;
  const _SplashView({super.key, required this.prefs});

  @override
  Widget build(BuildContext context) {
    final customPath = prefs.customAppIconPath;
    final hasCustom = customPath != null && File(customPath).existsSync();
    final assetPath = AppIconService.optionById(prefs.appIconPreset).assetPath;
    return Scaffold(
      backgroundColor: const Color(0xFF090D16),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(26),
              child: hasCustom
                  ? Image.file(
                      File(customPath),
                      width: 96,
                      height: 96,
                      fit: BoxFit.cover,
                      cacheWidth: 256,
                    )
                  : Image.asset(
                      assetPath,
                      width: 96,
                      height: 96,
                      fit: BoxFit.cover,
                    ),
            ),
            const SizedBox(height: 18),
            const Text(
              "Writer's Craft™",
              style: TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Crafted by Panda',
              style: TextStyle(
                color: Colors.white.withOpacity(0.55),
                fontSize: 12.5,
                letterSpacing: 1.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
