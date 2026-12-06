import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../state/app_state.dart';
import 'soundtrack_sheet.dart';

/// Silky 120fps, zero-stickiness Floating Music Disc & Control Pill:
/// - Uses a single GestureDetector + ValueNotifier<Offset> (no nested gesture fights,
///   no AnimatedPositioned lag, no audio-tick interference) so BOTH the circular disc
///   and the expanded pill glide 1:1 with your finger anywhere on screen!
/// - Stays freely wherever you place it, adapting cleanly across Portrait & Landscape.
/// - Left untouched for 4.5s -> morphs into a spinning, vibing vinyl disc with live progress ring.
/// - Tap the disc -> expands into a pill with Prev, Play/Pause, Next, and Open Player.
class FloatingMusicOrb extends StatefulWidget {
  final AppState appState;
  final Size viewport;

  const FloatingMusicOrb({
    super.key,
    required this.appState,
    required this.viewport,
  });

  @override
  State<FloatingMusicOrb> createState() => _FloatingMusicOrbState();
}

class _FloatingMusicOrbState extends State<FloatingMusicOrb>
    with TickerProviderStateMixin {
  late final AnimationController _spinCtrl;
  late final AnimationController _vibeCtrl;
  final ValueNotifier<Offset> _posNotifier = ValueNotifier<Offset>(Offset.zero);
  Timer? _collapseTimer;

  bool _expanded = false;
  bool _dragging = false;
  bool _posInitialized = false;
  Size _lastViewport = Size.zero;

  // Preserved normalized coordinates only for Portrait <-> Landscape rotation
  double _normX = 0.90;
  double _normY = 0.78;

  @override
  void initState() {
    super.initState();
    _spinCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    );
    _vibeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1050),
    );
    widget.appState.audio.addListener(_syncAnimations);
    _syncAnimations();
  }

  void _syncAnimations() {
    final playing = widget.appState.audio.isPlaying;
    if (playing) {
      if (!_spinCtrl.isAnimating) _spinCtrl.repeat();
      if (!_vibeCtrl.isAnimating) _vibeCtrl.repeat(reverse: true);
    } else {
      if (_spinCtrl.isAnimating) _spinCtrl.stop();
      if (_vibeCtrl.isAnimating) _vibeCtrl.stop();
    }
  }

  void _scheduleCollapse() {
    _collapseTimer?.cancel();
    _collapseTimer = Timer(const Duration(milliseconds: 4500), () {
      if (mounted && _expanded && !_dragging) {
        setState(() => _expanded = false);
      }
    });
  }

  void _expandPill() {
    HapticFeedback.selectionClick();
    setState(() => _expanded = true);
    _scheduleCollapse();
  }

  Offset _clampOffset(Offset raw, double w, double h, EdgeInsets safePad) {
    const double minX = 8.0;
    final double maxX = math.max(minX, widget.viewport.width - w - 8.0);
    final double minY = safePad.top + 48.0;
    final double maxY =
        math.max(minY, widget.viewport.height - h - safePad.bottom - 52.0);
    return Offset(raw.dx.clamp(minX, maxX), raw.dy.clamp(minY, maxY));
  }

  void _syncViewportPosition(double w, double h, EdgeInsets safePad) {
    const double minX = 8.0;
    final double maxX = math.max(minX, widget.viewport.width - w - 8.0);
    final double minY = safePad.top + 48.0;
    final double maxY =
        math.max(minY, widget.viewport.height - h - safePad.bottom - 52.0);
    if (!_posInitialized || _lastViewport != widget.viewport) {
      _posInitialized = true;
      _lastViewport = widget.viewport;
      _posNotifier.value = Offset(
        (minX + _normX * (maxX - minX)).clamp(minX, maxX),
        (minY + _normY * (maxY - minY)).clamp(minY, maxY),
      );
    } else {
      // Keep inside bounds when morphing between 50px disc and 268px pill
      final clamped = _clampOffset(_posNotifier.value, w, h, safePad);
      if (clamped != _posNotifier.value) {
        _posNotifier.value = clamped;
      }
    }
  }

  void _saveNormalized(Offset pos, double w, double h, EdgeInsets safePad) {
    const double minX = 8.0;
    final double maxX = math.max(minX, widget.viewport.width - w - 8.0);
    final double minY = safePad.top + 48.0;
    final double maxY =
        math.max(minY, widget.viewport.height - h - safePad.bottom - 52.0);
    _normX = (maxX - minX) > 1.0 ? ((pos.dx - minX) / (maxX - minX)).clamp(0.0, 1.0) : 0.5;
    _normY = (maxY - minY) > 1.0 ? ((pos.dy - minY) / (maxY - minY)).clamp(0.0, 1.0) : 0.75;
  }

  @override
  void dispose() {
    _collapseTimer?.cancel();
    widget.appState.audio.removeListener(_syncAnimations);
    _posNotifier.dispose();
    _spinCtrl.dispose();
    _vibeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final audio = widget.appState.audio;
    final cs = Theme.of(context).colorScheme;
    final cardColor =
        Color(widget.appState.prefs.themePreset.cardHex).withOpacity(0.95);
    final safePad = MediaQuery.of(context).padding;

    return AnimatedBuilder(
      animation: audio,
      builder: (context, _) {
        final track = audio.currentTrack;
        if (track == null) return const SizedBox.shrink();

        final double w = _expanded ? 268.0 : 50.0;
        const double h = 50.0;
        _syncViewportPosition(w, h, safePad);

        return ValueListenableBuilder<Offset>(
          valueListenable: _posNotifier,
          builder: (context, pos, child) {
            return Positioned(
              left: pos.dx,
              top: pos.dy,
              child: child!,
            );
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            dragStartBehavior: DragStartBehavior.down,
            onTap: _expanded ? null : _expandPill,
            onPanStart: (_) {
              _dragging = true;
              _collapseTimer?.cancel();
              if (mounted) setState(() {});
            },
            onPanUpdate: (details) {
              // Pure ValueNotifier update -> 0 widget-tree rebuilds, 1:1 butter-smooth movement!
              final next = _clampOffset(
                _posNotifier.value + details.delta,
                w,
                h,
                safePad,
              );
              _posNotifier.value = next;
            },
            onPanEnd: (_) {
              _dragging = false;
              _saveNormalized(_posNotifier.value, w, h, safePad);
              if (mounted) setState(() {});
              if (_expanded) _scheduleCollapse();
            },
            onPanCancel: () {
              _dragging = false;
              _saveNormalized(_posNotifier.value, w, h, safePad);
              if (mounted) setState(() {});
              if (_expanded) _scheduleCollapse();
            },
            child: AnimatedScale(
              scale: _dragging ? 1.07 : 1.0,
              duration: const Duration(milliseconds: 110),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                width: w,
                height: h,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: cardColor,
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(
                    color: _dragging
                        ? cs.primary
                        : audio.isPlaying
                            ? cs.primary.withOpacity(0.6)
                            : Theme.of(context).dividerColor,
                    width: _dragging ? 1.6 : 1.1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: (audio.isPlaying || _dragging ? cs.primary : Colors.black)
                          .withOpacity(audio.isPlaying || _dragging ? 0.30 : 0.38),
                      blurRadius: _dragging ? 20 : (audio.isPlaying ? 15 : 10),
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: _expanded
                    ? OverflowBox(
                        minWidth: 268,
                        maxWidth: 268,
                        alignment: Alignment.centerLeft,
                        child: _buildExpandedPill(context, track.title, cs),
                      )
                    : _buildVibingDisc(cs),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildVibingDisc(ColorScheme cs) {
    final audio = widget.appState.audio;
    final isPlaying = audio.isPlaying;
    return Stack(
      alignment: Alignment.center,
      children: [
        // Isolated progress ring — listens ONLY to positionNotifier
        ValueListenableBuilder<Duration>(
          valueListenable: audio.positionNotifier,
          builder: (_, __, ___) {
            final p = audio.progress;
            return SizedBox(
              width: 44,
              height: 44,
              child: CircularProgressIndicator(
                value: p > 0 ? p : (isPlaying ? 0.02 : 0.0),
                strokeWidth: 2.0,
                backgroundColor: cs.onSurface.withOpacity(0.08),
                valueColor: AlwaysStoppedAnimation<Color>(cs.primary.withOpacity(0.85)),
              ),
            );
          },
        ),
        AnimatedBuilder(
          animation: _vibeCtrl,
          builder: (_, child) {
            final pulse = isPlaying ? (0.94 + _vibeCtrl.value * 0.11) : 1.0;
            return Transform.scale(scale: pulse, child: child);
          },
          child: RotationTransition(
            turns: _spinCtrl,
            child: Container(
              width: 35,
              height: 35,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    cs.primary.withOpacity(0.92),
                    const Color(0xFF141821),
                    const Color(0xFF232836),
                    const Color(0xFF0A0B0E),
                  ],
                  stops: const [0.18, 0.34, 0.76, 1.0],
                ),
                border: Border.all(
                  color: cs.primary.withOpacity(isPlaying ? 0.65 : 0.25),
                  width: 1.1,
                ),
              ),
              child: Center(
                child: Icon(
                  isPlaying ? Icons.music_note_rounded : Icons.pause_rounded,
                  size: 13,
                  color: const Color(0xFF0A0B0E),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildExpandedPill(
    BuildContext context,
    String title,
    ColorScheme cs,
  ) {
    final audio = widget.appState.audio;
    final userTracks = widget.appState.prefs.soundtracks;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(
        children: [
          Icon(
            Icons.drag_indicator_rounded,
            size: 14,
            color: cs.onSurface.withOpacity(0.32),
          ),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () {
                HapticFeedback.selectionClick();
                _collapseTimer?.cancel();
                setState(() => _expanded = false);
                SoundtrackSheet.show(context, widget.appState);
              },
              child: Row(
                children: [
                  RotationTransition(
                    turns: _spinCtrl,
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: cs.primary.withOpacity(0.18),
                        border: Border.all(color: cs.primary.withOpacity(0.5)),
                      ),
                      child: Icon(
                        Icons.album_outlined,
                        size: 15,
                        color: cs.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(
            width: 28,
            height: 28,
            child: IconButton(
              padding: EdgeInsets.zero,
              iconSize: 18,
              tooltip: 'Previous Track',
              icon: const Icon(Icons.skip_previous_rounded),
              onPressed: () {
                HapticFeedback.selectionClick();
                _scheduleCollapse();
                audio.playAdjacent(userTracks, -1);
              },
            ),
          ),
          SizedBox(
            width: 30,
            height: 30,
            child: IconButton(
              padding: EdgeInsets.zero,
              iconSize: 22,
              tooltip: audio.isPlaying ? 'Pause' : 'Play',
              color: cs.primary,
              icon: Icon(
                audio.isPlaying
                    ? Icons.pause_circle_filled_rounded
                    : Icons.play_circle_filled_rounded,
              ),
              onPressed: () {
                HapticFeedback.selectionClick();
                _scheduleCollapse();
                audio.togglePlayPause();
              },
            ),
          ),
          SizedBox(
            width: 28,
            height: 28,
            child: IconButton(
              padding: EdgeInsets.zero,
              iconSize: 18,
              tooltip: 'Next Track',
              icon: const Icon(Icons.skip_next_rounded),
              onPressed: () {
                HapticFeedback.selectionClick();
                _scheduleCollapse();
                audio.playAdjacent(userTracks, 1);
              },
            ),
          ),
          SizedBox(
            width: 24,
            height: 24,
            child: IconButton(
              padding: EdgeInsets.zero,
              iconSize: 15,
              tooltip: 'Stop',
              icon: Icon(
                Icons.close_rounded,
                color: cs.onSurface.withOpacity(0.5),
              ),
              onPressed: () {
                HapticFeedback.selectionClick();
                _collapseTimer?.cancel();
                setState(() => _expanded = false);
                audio.stop();
              },
            ),
          ),
        ],
      ),
    );
  }
}
