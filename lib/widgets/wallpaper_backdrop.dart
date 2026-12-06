import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../theme/app_theme.dart';

/// High-Craft Live Wallpapers 2.0 + Custom Photo/Video Wallpaper Engine.
/// Automatically pauses all animations & video decoding when the keyboard opens
/// or the app backgrounds so the phone stays cool and battery-friendly.
class WallpaperBackdrop extends StatefulWidget {
  final StudioPreferences prefs;
  final Widget child;

  const WallpaperBackdrop({
    super.key,
    required this.prefs,
    required this.child,
  });

  @override
  State<WallpaperBackdrop> createState() => _WallpaperBackdropState();
}

class _WallpaperBackdropState extends State<WallpaperBackdrop>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _controller;
  VideoPlayerController? _videoController;
  String? _loadedVideoPath;
  double _loadedSpeed = 1.0;
  bool _pausedForKeyboard = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: (28000 / widget.prefs.wallpaperSpeed.clamp(0.4, 2.0)).round()),
    );
    _syncAnimationState();
    _syncVideoWallpaper();
  }

  void _syncAnimationState() {
    final needsAnim = widget.prefs.liveWallpaper != LiveWallpaperType.none &&
        (widget.prefs.customVideoPath == null ||
            widget.prefs.customVideoPath!.isEmpty) &&
        (widget.prefs.customWallpaperPath == null ||
            widget.prefs.customWallpaperPath!.isEmpty);
    if (needsAnim && !_pausedForKeyboard) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      if (_controller.isAnimating) _controller.stop();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _videoController?.pause();
      if (_controller.isAnimating) _controller.stop();
    } else if (state == AppLifecycleState.resumed) {
      if (!_pausedForKeyboard) {
        _videoController?.play();
        _syncAnimationState();
      }
    }
  }

  @override
  void didUpdateWidget(covariant WallpaperBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.prefs.customVideoPath != _loadedVideoPath) {
      _syncVideoWallpaper();
    } else if (_videoController != null &&
        _videoController!.value.isInitialized &&
        widget.prefs.videoPlaybackSpeed != _loadedSpeed) {
      _loadedSpeed = widget.prefs.videoPlaybackSpeed;
      _videoController!.setPlaybackSpeed(_loadedSpeed);
    }
    final targetMs = (28000 / widget.prefs.wallpaperSpeed.clamp(0.4, 2.0)).round();
    if (_controller.duration?.inMilliseconds != targetMs) {
      _controller.duration = Duration(milliseconds: targetMs);
      if (_controller.isAnimating) {
        _controller.repeat();
      }
    }
    _syncAnimationState();
  }

  Future<void> _syncVideoWallpaper() async {
    final path = widget.prefs.customVideoPath;
    _loadedVideoPath = path;

    final oldCtrl = _videoController;
    _videoController = null;
    if (mounted) setState(() {});
    await oldCtrl?.dispose();

    if (path == null || path.isEmpty || !File(path).existsSync()) return;

    if (Platform.isAndroid || Platform.isIOS || Platform.isMacOS) {
      try {
        final ctrl = VideoPlayerController.file(
          File(path),
          videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
        );
        await ctrl.initialize();
        await ctrl.setLooping(true);
        await ctrl.setVolume(0.0);
        _loadedSpeed = widget.prefs.videoPlaybackSpeed;
        await ctrl.setPlaybackSpeed(_loadedSpeed);
        await ctrl.play();
        if (mounted && _loadedVideoPath == path) {
          setState(() => _videoController = ctrl);
        } else {
          await ctrl.dispose();
        }
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    _videoController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prefs = widget.prefs;
    final keyboardOpen = MediaQuery.of(context).viewInsets.bottom > 60;
    final shouldPause = prefs.batterySaverPause && keyboardOpen;

    if (shouldPause != _pausedForKeyboard) {
      _pausedForKeyboard = shouldPause;
      if (shouldPause) {
        _videoController?.pause();
        if (_controller.isAnimating) _controller.stop();
      } else {
        _videoController?.play();
        _syncAnimationState();
      }
    }

    final hasVideo =
        _videoController != null && _videoController!.value.isInitialized;
    final hasPhoto = !hasVideo &&
        prefs.customWallpaperPath != null &&
        prefs.customWallpaperPath!.isNotEmpty &&
        File(prefs.customWallpaperPath!).existsSync();

    final baseBg = Color(prefs.customBgColorValue ?? prefs.themePreset.bgHex);

    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: baseBg),
        if (hasVideo)
          RepaintBoundary(
            child: FittedBox(
              fit: prefs.wallpaperFitCover ? BoxFit.cover : BoxFit.contain,
              clipBehavior: Clip.hardEdge,
              child: SizedBox(
                width: _videoController!.value.size.width > 0
                    ? _videoController!.value.size.width
                    : 1080,
                height: _videoController!.value.size.height > 0
                    ? _videoController!.value.size.height
                    : 1920,
                child: VideoPlayer(_videoController!),
              ),
            ),
          )
        else if (hasPhoto)
          ImageFiltered(
            imageFilter: ImageFilter.blur(
              sigmaX: prefs.wallpaperBlur,
              sigmaY: prefs.wallpaperBlur,
            ),
            child: Image.file(
              File(prefs.customWallpaperPath!),
              fit: prefs.wallpaperFitCover ? BoxFit.cover : BoxFit.contain,
              cacheWidth: 1080,
            ),
          )
        else if (prefs.liveWallpaper != LiveWallpaperType.none)
          RepaintBoundary(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (_, __) => CustomPaint(
                painter: _HighCraftLiveWallpaperPainter(
                  type: prefs.liveWallpaper,
                  t: _controller.value,
                  accent: Color(prefs.accentColorValue),
                  isDark: prefs.themePreset.isDark,
                ),
              ),
            ),
          ),

        // Optional Color Tint Overlay
        if ((hasVideo || hasPhoto) && prefs.wallpaperTintValue != null)
          ColoredBox(
            color: Color(prefs.wallpaperTintValue!).withOpacity(0.24),
          ),

        // Readability Dimmer
        if (hasVideo || hasPhoto)
          ColoredBox(
            color: (prefs.themePreset.isDark ? Colors.black : Colors.white)
                .withOpacity(prefs.wallpaperDim.clamp(0.0, 0.85)),
          ),

        widget.child,
      ],
    );
  }
}

class _HighCraftLiveWallpaperPainter extends CustomPainter {
  final LiveWallpaperType type;
  final double t;
  final Color accent;
  final bool isDark;

  const _HighCraftLiveWallpaperPainter({
    required this.type,
    required this.t,
    required this.accent,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rng = math.Random(42);
    switch (type) {
      case LiveWallpaperType.none:
        return;

      case LiveWallpaperType.starfield:
        // Deep-space multi-depth twinkling stars + subtle atmospheric halo
        final halo = Paint()
          ..shader = RadialGradient(
            colors: [accent.withOpacity(0.11), Colors.transparent],
          ).createShader(Rect.fromCircle(
            center: Offset(size.width * 0.5, size.height * 0.28),
            radius: size.width * 0.75,
          ));
        canvas.drawRect(Offset.zero & size, halo);
        for (int i = 0; i < 85; i++) {
          final depth = 0.35 + rng.nextDouble() * 0.65;
          final x = (rng.nextDouble() * size.width + t * 28 * depth) % size.width;
          final y = rng.nextDouble() * size.height;
          final twinkle =
              0.25 + 0.55 * (0.5 + 0.5 * math.sin((t * 2 * math.pi * 2) + i));
          canvas.drawCircle(
            Offset(x, y),
            0.7 + depth * 1.4,
            Paint()
              ..color = (isDark ? const Color(0xFFE6EAF2) : accent)
                  .withOpacity(twinkle * 0.55),
          );
        }
        return;

      case LiveWallpaperType.snowfall:
        // Soft depth-layered silver snowflakes
        for (int i = 0; i < 52; i++) {
          final depth = 0.4 + rng.nextDouble() * 0.6;
          final x0 = rng.nextDouble() * size.width;
          final y0 = rng.nextDouble() * size.height;
          final y = (y0 + t * size.height * (0.6 + depth * 0.7)) % size.height;
          final x = (x0 + math.sin(t * 2 * math.pi + i) * 18) % size.width;
          canvas.drawCircle(
            Offset(x, y),
            1.1 + depth * 1.8,
            Paint()
              ..color = (isDark ? const Color(0xFFE2E8F0) : accent)
                  .withOpacity(0.18 + depth * 0.26),
          );
        }
        return;

      case LiveWallpaperType.rain:
        final rainP = Paint()
          ..strokeWidth = 1.0
          ..strokeCap = StrokeCap.round;
        for (int i = 0; i < 48; i++) {
          final x0 = rng.nextDouble() * size.width;
          final y0 = rng.nextDouble() * size.height;
          final len = 14.0 + rng.nextDouble() * 18.0;
          final y = (y0 + t * size.height * 2.2) % (size.height + 40) - 20;
          rainP.color = accent.withOpacity(0.16 + rng.nextDouble() * 0.14);
          canvas.drawLine(Offset(x0, y), Offset(x0 - 3, y + len), rainP);
        }
        return;

      case LiveWallpaperType.sakura:
        for (int i = 0; i < 22; i++) {
          final x0 = rng.nextDouble() * size.width;
          final y0 = rng.nextDouble() * size.height;
          final y = (y0 + t * size.height * 0.85) % size.height;
          final x = (x0 + math.sin(t * 2 * math.pi + i) * 30) % size.width;
          canvas.save();
          canvas.translate(x, y);
          canvas.rotate(t * 2 * math.pi + i);
          canvas.drawOval(
            const Rect.fromLTWH(-4.5, -2.5, 9, 5),
            Paint()..color = const Color(0xFFF472B6).withOpacity(0.28),
          );
          canvas.restore();
        }
        return;
    }
  }

  @override
  bool shouldRepaint(covariant _HighCraftLiveWallpaperPainter old) =>
      old.t != t || old.type != type || old.accent != accent;
}
