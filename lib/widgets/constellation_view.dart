import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/novel_models.dart';
import '../state/app_state.dart';

class _StarNode {
  final StoryNode node;
  final Offset pos;
  final Offset parentPos;
  final int depth;

  const _StarNode({
    required this.node,
    required this.pos,
    required this.parentPos,
    required this.depth,
  });
}

enum _CosmosFilter { all, drafting, incomplete }

/// Cosmos 2.0: Interactive Deep-Space Story Constellation
/// Features auto-centering, 2-layer parallax starfield, animated Story-Path comet pulse,
/// focus filters (All / Drafting / Incomplete), and tap-to-inspect Star Preview Card.
class ConstellationView extends StatefulWidget {
  final AppState appState;
  final VoidCallback onOpenNode;

  const ConstellationView({
    super.key,
    required this.appState,
    required this.onOpenNode,
  });

  @override
  State<ConstellationView> createState() => _ConstellationViewState();
}

class _ConstellationViewState extends State<ConstellationView>
    with SingleTickerProviderStateMixin {
  static const double _canvasSize = 1800;
  static const Offset _center = Offset(_canvasSize / 2, _canvasSize / 2);

  final TransformationController _txCtrl = TransformationController();
  late final AnimationController _pulseCtrl;
  bool _centeredOnce = false;
  StoryNode? _selectedStar;
  bool _tracePath = false;
  _CosmosFilter _filter = _CosmosFilter.all;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 9),
    );
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _txCtrl.dispose();
    super.dispose();
  }

  void _recenter(Size viewport) {
    const double initialScale = 0.72;
    final dx = (viewport.width / 2) - (_center.dx * initialScale);
    final dy = (viewport.height / 2) - (_center.dy * initialScale);
    _txCtrl.value = Matrix4.identity()
      ..translate(dx, dy)
      ..scale(initialScale);
  }

  void _toggleTrace() {
    HapticFeedback.selectionClick();
    setState(() {
      _tracePath = !_tracePath;
      if (_tracePath) {
        _pulseCtrl.repeat();
      } else {
        _pulseCtrl.stop();
      }
    });
  }

  List<_StarNode> _buildStars(NovelProject novel) {
    final stars = <_StarNode>[];
    final roots = novel.nodes;
    if (roots.isEmpty) return stars;

    void placeChildren(
      List<StoryNode> children,
      Offset parentPos,
      double baseAngle,
      double spread,
      double radius,
      int depth,
    ) {
      if (children.isEmpty) return;
      for (int i = 0; i < children.length; i++) {
        final frac = children.length == 1
            ? 0.0
            : (i / (children.length - 1)) - 0.5;
        final angle = baseAngle + frac * spread;
        final pos = Offset(
          parentPos.dx + math.cos(angle) * radius,
          parentPos.dy + math.sin(angle) * radius,
        );
        stars.add(_StarNode(
          node: children[i],
          pos: pos,
          parentPos: parentPos,
          depth: depth,
        ));
        placeChildren(
          children[i].children,
          pos,
          angle,
          (spread * 0.65).clamp(0.45, 1.4),
          (radius * 0.72).clamp(95, 165),
          depth + 1,
        );
      }
    }

    for (int i = 0; i < roots.length; i++) {
      final angle = -math.pi / 2 + (2 * math.pi * i / roots.length);
      final pos = Offset(
        _center.dx + math.cos(angle) * 210,
        _center.dy + math.sin(angle) * 210,
      );
      stars.add(_StarNode(
        node: roots[i],
        pos: pos,
        parentPos: _center,
        depth: 0,
      ));
      placeChildren(
        roots[i].children,
        pos,
        angle,
        1.15,
        150,
        1,
      );
    }
    return stars;
  }

  bool _matchesFilter(StoryNode n) {
    switch (_filter) {
      case _CosmosFilter.all:
        return true;
      case _CosmosFilter.drafting:
        return n.status == WritingStatus.drafting ||
            n.status == WritingStatus.revising;
      case _CosmosFilter.incomplete:
        return n.status != WritingStatus.complete;
    }
  }

  @override
  Widget build(BuildContext context) {
    final novel = widget.appState.activeNovel;
    if (novel == null) return const SizedBox.shrink();
    final stars = _buildStars(novel);
    final cs = Theme.of(context).colorScheme;

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = Size(constraints.maxWidth, constraints.maxHeight);
        if (!_centeredOnce && viewport.width > 0 && viewport.height > 0) {
          _centeredOnce = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _recenter(viewport);
          });
        }

        return Container(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -0.1),
              radius: 1.15,
              colors: [Color(0xFF101522), Color(0xFF07080D), Color(0xFF040508)],
            ),
          ),
          child: Stack(
            children: [
              InteractiveViewer(
                transformationController: _txCtrl,
                constrained: false,
                boundaryMargin: const EdgeInsets.all(600),
                minScale: 0.35,
                maxScale: 2.6,
                child: SizedBox(
                  width: _canvasSize,
                  height: _canvasSize,
                  child: Stack(
                    children: [
                      AnimatedBuilder(
                        animation: _pulseCtrl,
                        builder: (_, __) => CustomPaint(
                          size: const Size(_canvasSize, _canvasSize),
                          painter: _CosmosPainter(
                            stars: stars,
                            center: _center,
                            tracePath: _tracePath,
                            pulseT: _pulseCtrl.value,
                            selectedId: _selectedStar?.id,
                          ),
                        ),
                      ),
                      // Central Novel Core Star
                      Positioned(
                        left: _center.dx - 52,
                        top: _center.dy - 52,
                        child: Container(
                          width: 104,
                          height: 104,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              colors: [
                                const Color(0xFFF1F5F9),
                                cs.primary.withOpacity(0.55),
                                Colors.transparent,
                              ],
                              stops: const [0.18, 0.42, 1.0],
                            ),
                          ),
                          child: Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xE00A0B0E),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                    color: Colors.white.withOpacity(0.18)),
                              ),
                              child: Text(
                                novel.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFFE6EAF2),
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      // Interactive Story Stars
                      ...stars.map((s) {
                        final matched = _matchesFilter(s.node);
                        final isSelected = _selectedStar?.id == s.node.id;
                        final double r = s.depth == 0
                            ? 22
                            : s.depth == 1
                                ? 17
                                : 13;
                        final col = Color(s.node.accentColorValue);
                        return Positioned(
                          left: s.pos.dx - 64,
                          top: s.pos.dy - r - 6,
                          child: GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _selectedStar = s.node);
                            },
                            child: Opacity(
                              opacity: matched ? 1.0 : 0.25,
                              child: SizedBox(
                                width: 128,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: r * 2,
                                      height: r * 2,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        gradient: RadialGradient(
                                          colors: [
                                            Colors.white,
                                            col,
                                            col.withOpacity(0.08),
                                          ],
                                          stops: const [0.2, 0.55, 1.0],
                                        ),
                                        border: isSelected
                                            ? Border.all(
                                                color: Colors.white, width: 2)
                                            : null,
                                        boxShadow: [
                                          BoxShadow(
                                            color: col.withOpacity(
                                                isSelected ? 0.85 : 0.45),
                                            blurRadius: isSelected ? 22 : 12,
                                          ),
                                        ],
                                      ),
                                      child: Center(
                                        child: Text(
                                          novel.shortTagForType(s.node.type),
                                          style: TextStyle(
                                            fontSize: s.depth == 0 ? 8.5 : 7,
                                            fontWeight: FontWeight.w800,
                                            color: const Color(0xFF0A0B0E),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 7, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: const Color(0xCC0A0B0E),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        s.node.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          color: Color(0xFFE2E8F0),
                                          fontSize: 10,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),

              // Top Minimalist HUD: Filter Chips + Trace Path + Recenter
              Positioned(
                top: 10,
                left: 12,
                right: 12,
                child: Row(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _HudPill(
                              label: 'All',
                              active: _filter == _CosmosFilter.all,
                              onTap: () =>
                                  setState(() => _filter = _CosmosFilter.all),
                            ),
                            const SizedBox(width: 6),
                            _HudPill(
                              label: 'Drafting',
                              active: _filter == _CosmosFilter.drafting,
                              onTap: () => setState(
                                  () => _filter = _CosmosFilter.drafting),
                            ),
                            const SizedBox(width: 6),
                            _HudPill(
                              label: 'Unfinished',
                              active: _filter == _CosmosFilter.incomplete,
                              onTap: () => setState(
                                  () => _filter = _CosmosFilter.incomplete),
                            ),
                            const SizedBox(width: 6),
                            _HudPill(
                              label: _tracePath ? '✦ Tracing' : 'Trace Path',
                              active: _tracePath,
                              onTap: _toggleTrace,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Material(
                      color: const Color(0xD812141A),
                      shape: const CircleBorder(
                        side: BorderSide(color: Color(0xFF282D3A)),
                      ),
                      child: IconButton(
                        tooltip: 'Recenter Cosmos',
                        icon: const Icon(Icons.my_location_rounded,
                            size: 18, color: Color(0xFF9BA8C7)),
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          _recenter(viewport);
                        },
                      ),
                    ),
                  ],
                ),
              ),

              // Star Preview Card
              if (_selectedStar != null)
                Positioned(
                  left: 14,
                  right: 14,
                  bottom: 14,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                    decoration: BoxDecoration(
                      color: const Color(0xF012141A),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFF2A2F3D)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${novel.labelForType(_selectedStar!.type).toUpperCase()} · ${_selectedStar!.status.label}',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.0,
                                  color: Color(_selectedStar!.accentColorValue),
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                _selectedStar!.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFFE6EAF2),
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '${_selectedStar!.totalWordCount} words · ${_selectedStar!.children.length} sub-pages',
                                style: const TextStyle(
                                  color: Color(0xFF8E98AE),
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        FilledButton(
                          onPressed: () {
                            widget.appState.selectNode(_selectedStar!.id);
                            widget.onOpenNode();
                          },
                          child: const Text('Open & Write',
                              style: TextStyle(fontSize: 12)),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _HudPill extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _HudPill({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF232938) : const Color(0xCC12141A),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: active ? const Color(0xFF9BA8C7) : const Color(0xFF252936),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: active ? const Color(0xFFE6EAF2) : const Color(0xFF8E98AE),
          ),
        ),
      ),
    );
  }
}

class _CosmosPainter extends CustomPainter {
  final List<_StarNode> stars;
  final Offset center;
  final bool tracePath;
  final double pulseT;
  final String? selectedId;

  const _CosmosPainter({
    required this.stars,
    required this.center,
    required this.tracePath,
    required this.pulseT,
    this.selectedId,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Subtle deep-space nebula clouds
    final neb1 = Paint()
      ..shader = RadialGradient(
        colors: [const Color(0xFF1E293B).withOpacity(0.28), Colors.transparent],
      ).createShader(Rect.fromCircle(
          center: Offset(center.dx - 160, center.dy - 120), radius: 380));
    canvas.drawCircle(Offset(center.dx - 160, center.dy - 120), 380, neb1);

    final neb2 = Paint()
      ..shader = RadialGradient(
        colors: [const Color(0xFF134E4A).withOpacity(0.18), Colors.transparent],
      ).createShader(Rect.fromCircle(
          center: Offset(center.dx + 200, center.dy + 150), radius: 340));
    canvas.drawCircle(Offset(center.dx + 200, center.dy + 150), 340, neb2);

    // 2. 260 Deterministic background stars
    final rng = math.Random(2026);
    final starPaint = Paint();
    for (int i = 0; i < 260; i++) {
      final sx = rng.nextDouble() * size.width;
      final sy = rng.nextDouble() * size.height;
      final sr = 0.6 + rng.nextDouble() * 1.5;
      final alpha = 0.14 + rng.nextDouble() * 0.42;
      starPaint.color = const Color(0xFFE2E8F0).withOpacity(alpha);
      canvas.drawCircle(Offset(sx, sy), sr, starPaint);
    }

    // 3. Concentric orbital rings
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9
      ..color = const Color(0xFF9BA8C7).withOpacity(0.11);
    for (final r in [210.0, 360.0, 500.0]) {
      canvas.drawCircle(center, r, ringPaint);
    }

    // 4. Constellation filaments
    for (final s in stars) {
      final col = Color(s.node.accentColorValue);
      final linePaint = Paint()
        ..strokeWidth = s.node.id == selectedId ? 2.0 : 1.1
        ..color = col.withOpacity(s.node.id == selectedId ? 0.8 : 0.34);
      canvas.drawLine(s.parentPos, s.pos, linePaint);

      // 4-point starlight flare on Arc / Sub-Arc stars
      if (s.depth <= 1) {
        final flare = Paint()
          ..color = Colors.white.withOpacity(0.35)
          ..strokeWidth = 1.0;
        final len = s.depth == 0 ? 30.0 : 20.0;
        canvas.drawLine(
            Offset(s.pos.dx - len, s.pos.dy), Offset(s.pos.dx + len, s.pos.dy), flare);
        canvas.drawLine(
            Offset(s.pos.dx, s.pos.dy - len), Offset(s.pos.dx, s.pos.dy + len), flare);
      }
    }

    // 5. Animated Story-Path Comet Pulse when Trace Path is active
    if (tracePath && stars.length >= 2) {
      final pathPts = <Offset>[center, ...stars.map((e) => e.pos)];
      final segTotal = pathPts.length - 1;
      final scaled = pulseT * segTotal;
      final idx = scaled.floor().clamp(0, segTotal - 1);
      final localT = scaled - idx;
      final cometPos = Offset.lerp(pathPts[idx], pathPts[idx + 1], localT)!;

      final cometGlow = Paint()
        ..color = const Color(0xFF5EEAD4).withOpacity(0.45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
      canvas.drawCircle(cometPos, 14, cometGlow);
      canvas.drawCircle(
          cometPos, 5, Paint()..color = const Color(0xFFFFFFFF));
    }
  }

  @override
  bool shouldRepaint(covariant _CosmosPainter old) =>
      old.tracePath != tracePath ||
      old.pulseT != pulseT ||
      old.selectedId != selectedId ||
      old.stars.length != stars.length;
}
