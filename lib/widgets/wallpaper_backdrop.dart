import 'dart:async';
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
    with WidgetsBindingObserver {
  final ValueNotifier<double> _phase = ValueNotifier<double>(0.0);
  Timer? _tickTimer;
  VideoPlayerController? _videoController;
  String? _loadedVideoPath;
  String? _checkedPhotoPath;
  bool _cachedPhotoExists = false;
  double _loadedSpeed = 1.0;
  bool _pausedForKeyboard = false;
  bool _appBackgrounded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _syncAnimationState();
    _syncVideoWallpaper();
  }

  void _syncAnimationState() {
    final needsAnim = widget.prefs.liveWallpaper != LiveWallpaperType.none &&
        (widget.prefs.customVideoPath == null ||
            widget.prefs.customVideoPath!.isEmpty) &&
        (widget.prefs.customWallpaperPath == null ||
            widget.prefs.customWallpaperPath!.isEmpty);
    if (needsAnim && !_pausedForKeyboard && !_appBackgrounded) {
      if (_tickTimer == null) {
        // 20fps ambient tick: cuts 120Hz GPU/CPU wallpaper work by ~83% so phone stays cool
        _tickTimer = Timer.periodic(const Duration(milliseconds: 83), (_) {
          final speed = widget.prefs.wallpaperSpeed.clamp(0.4, 2.0);
          final step = (83.0 / (28000.0 / speed));
          _phase.value = (_phase.value + step) % 1.0;
        });
      }
    } else {
      _tickTimer?.cancel();
      _tickTimer = null;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _appBackgrounded = true;
      _videoController?.pause();
      _tickTimer?.cancel();
      _tickTimer = null;
    } else if (state == AppLifecycleState.resumed) {
      _appBackgrounded = false;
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

    if (Platform.isAndroid) {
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
    _tickTimer?.cancel();
    _phase.dispose();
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
        _tickTimer?.cancel();
        _tickTimer = null;
      } else {
        _videoController?.play();
        _syncAnimationState();
      }
    }

    final hasVideo =
        _videoController != null && _videoController!.value.isInitialized;
    final photoPath = prefs.customWallpaperPath;
    if (photoPath != _checkedPhotoPath) {
      _checkedPhotoPath = photoPath;
      _cachedPhotoExists = photoPath != null &&
          photoPath.isNotEmpty &&
          File(photoPath).existsSync();
    }
    final hasPhoto = !hasVideo && _cachedPhotoExists;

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
          RepaintBoundary(
            child: prefs.wallpaperBlur > 0.1 && !keyboardOpen
                ? ImageFiltered(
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
                : Image.file(
                    File(prefs.customWallpaperPath!),
                    fit: prefs.wallpaperFitCover ? BoxFit.cover : BoxFit.contain,
                    cacheWidth: 1080,
                  ),
          )
        else if (prefs.liveWallpaper != LiveWallpaperType.none)
          RepaintBoundary(
            child: ValueListenableBuilder<double>(
              valueListenable: _phase,
              builder: (_, tVal, __) => CustomPaint(
                isComplex: true,
                painter: _HighCraftLiveWallpaperPainter(
                  type: prefs.liveWallpaper,
                  t: tVal,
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

      case LiveWallpaperType.constellationDrift:
        // Slowly drifting star nodes that form gossamer lines when passing nearby
        final pts = <Offset>[];
        for (int i = 0; i < 24; i++) {
          final bx = rng.nextDouble() * size.width;
          final by = rng.nextDouble() * size.height;
          final ph = rng.nextDouble() * math.pi * 2;
          final dx = math.cos(t * 2 * math.pi + ph) * 26;
          final dy = math.sin(t * 2 * math.pi + ph) * 26;
          pts.add(Offset((bx + dx) % size.width, (by + dy) % size.height));
        }
        final lineP = Paint()..strokeWidth = 0.85;
        for (int i = 0; i < pts.length; i++) {
          for (int j = i + 1; j < pts.length; j++) {
            final d = (pts[i] - pts[j]).distance;
            if (d < 135) {
              lineP.color = accent.withOpacity((1 - d / 135) * 0.28);
              canvas.drawLine(pts[i], pts[j], lineP);
            }
          }
          canvas.drawCircle(
            pts[i],
            2.1,
            Paint()..color = accent.withOpacity(0.55),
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

      case LiveWallpaperType.obsidianHorizon:
        // Minimalist futuristic perspective grid shimmer
        final horizonY = size.height * 0.62;
        final glow = Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.transparent,
              accent.withOpacity(0.10),
              Colors.transparent,
            ],
          ).createShader(Rect.fromLTWH(0, horizonY - 60, size.width, 180));
        canvas.drawRect(Rect.fromLTWH(0, horizonY - 60, size.width, 180), glow);
        final gridP = Paint()
          ..strokeWidth = 0.8
          ..color = accent.withOpacity(0.14);
        for (int i = 0; i < 8; i++) {
          final prog = ((i / 8) + t * 2) % 1.0;
          final y = horizonY + (prog * prog) * (size.height - horizonY);
          canvas.drawLine(Offset(0, y), Offset(size.width, y), gridP);
        }
        for (int c = -5; c <= 5; c++) {
          canvas.drawLine(
            Offset(size.width * 0.5 + c * 22, horizonY),
            Offset(size.width * 0.5 + c * 155, size.height),
            gridP,
          );
        }
        return;

      case LiveWallpaperType.aurora:
        for (int b = 0; b < 3; b++) {
          final cx =
              size.width * (0.25 + b * 0.25) + math.sin(t * 2 * math.pi + b) * 45;
          final cy =
              size.height * (0.22 + b * 0.14) + math.cos(t * 2 * math.pi + b) * 30;
          final p = Paint()
            ..shader = RadialGradient(
              colors: [
                (b == 1 ? const Color(0xFF5EEAD4) : accent).withOpacity(0.14),
                Colors.transparent,
              ],
            ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: 260));
          canvas.drawCircle(Offset(cx, cy), 260, p);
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

      case LiveWallpaperType.fireflies:
        for (int i = 0; i < 24; i++) {
          final x = (rng.nextDouble() * size.width +
                  math.sin(t * 2 * math.pi + i) * 32) %
              size.width;
          final y = (rng.nextDouble() * size.height +
                  math.cos(t * 2 * math.pi + i * 1.3) * 28) %
              size.height;
          final glow = 0.2 + 0.5 * (0.5 + 0.5 * math.sin(t * 4 * math.pi + i));
          canvas.drawCircle(
            Offset(x, y),
            8,
            Paint()
              ..shader = RadialGradient(
                colors: [
                  const Color(0xFFFBBF24).withOpacity(glow * 0.45),
                  Colors.transparent,
                ],
              ).createShader(Rect.fromCircle(center: Offset(x, y), radius: 8)),
          );
          canvas.drawCircle(
            Offset(x, y),
            1.8,
            Paint()..color = const Color(0xFFFEF3C7).withOpacity(glow),
          );
        }
        return;

      case LiveWallpaperType.cyberGrid:
        // Futuristic neon horizon grid with subtle traveling pulse wave
        final horizonY = size.height * 0.48;
        final gridPaint = Paint()
          ..color = accent.withOpacity(isDark ? 0.16 : 0.12)
          ..strokeWidth = 0.9;
        final vpX = size.width * 0.5;
        for (int i = -6; i <= 6; i++) {
          final bx = vpX + i * size.width * 0.17;
          canvas.drawLine(Offset(vpX, horizonY), Offset(bx, size.height), gridPaint);
        }
        for (int j = 0; j < 10; j++) {
          final frac = ((j / 10.0) + t) % 1.0;
          final y = horizonY + frac * frac * (size.height - horizonY);
          gridPaint.color = accent.withOpacity((0.04 + frac * 0.22).clamp(0.0, 0.28));
          canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
        }
        final glow = Paint()
          ..shader = RadialGradient(
            colors: [accent.withOpacity(0.18), Colors.transparent],
          ).createShader(Rect.fromCircle(center: Offset(vpX, horizonY), radius: size.width * 0.55));
        canvas.drawRect(Offset.zero & size, glow);
        return;

      case LiveWallpaperType.nebulaDust:
        // Weightless cosmic mist ribbons + fine drifting stardust
        for (int b = 0; b < 3; b++) {
          final cx = size.width * (0.25 + b * 0.28) + math.sin(t * 2 * math.pi + b) * 35;
          final cy = size.height * (0.28 + b * 0.22) + math.cos(t * 2 * math.pi + b) * 28;
          final r = size.width * (0.45 + b * 0.08);
          final paint = Paint()
            ..shader = RadialGradient(
              colors: [
                accent.withOpacity(isDark ? 0.14 : 0.08),
                Colors.transparent,
              ],
            ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: r));
          canvas.drawCircle(Offset(cx, cy), r, paint);
        }
        for (int i = 0; i < 42; i++) {
          final x = (rng.nextDouble() * size.width + t * 24) % size.width;
          final y = (rng.nextDouble() * size.height - t * 18) % size.height;
          final a = 0.14 + 0.35 * (0.5 + 0.5 * math.sin(t * 4 * math.pi + i));
          canvas.drawCircle(
            Offset(x < 0 ? x + size.width : x, y < 0 ? y + size.height : y),
            1.1 + (i % 2) * 0.6,
            Paint()..color = accent.withOpacity(a),
          );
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
