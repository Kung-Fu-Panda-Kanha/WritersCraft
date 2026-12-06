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

class _ConstellationViewState extends State<ConstellationView> {
  static const double _canvasSize = 1800;
  static const Offset _center = Offset(_canvasSize / 2, _canvasSize / 2);

  final TransformationController _txCtrl = TransformationController();
  bool _centeredOnce = false;
  StoryNode? _selectedStar;
  _CosmosFilter _filter = _CosmosFilter.all;

  @override
  void dispose() {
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
                      CustomPaint(
                        size: const Size(_canvasSize, _canvasSize),
                        painter: _CosmosPainter(
                          stars: stars,
                          center: _center,
                          tracePath: false,
                          selectedId: _selectedStar?.id,
                        ),
                      ),
                      // Central Novel Core Star
                      Positioned(
                        left: _center.dx - 40,
                        top: _center.dy - 40,
                        child: Container(
                          width: 80,
                          height: 80,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: cs.primary.withOpacity(0.12),
                            border: Border.all(color: cs.primary, width: 2),
                          ),
                          child: Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: cs.primary,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                novel.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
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
                          left: s.pos.dx - 56,
                          top: s.pos.dy - r - 6,
                          child: GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _selectedStar = s.node);
                            },
                            child: Opacity(
                              opacity: matched ? 1.0 : 0.3,
                              child: SizedBox(
                                width: 112,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: r * 2,
                                      height: r * 2,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: isSelected ? col : col.withOpacity(0.6),
                                        border: isSelected
                                            ? Border.all(color: Colors.white, width: 2)
                                            : null,
                                      ),
                                      child: Center(
                                        child: Text(
                                          novel.shortTagForType(s.node.type),
                                          style: TextStyle(
                                            fontSize: s.depth == 0 ? 8 : 7,
                                            fontWeight: FontWeight.w600,
                                            color: isSelected ? Colors.white : const Color(0xFF0A0B0E),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 1),
                                      decoration: BoxDecoration(
                                        color: cs.surface.withOpacity(0.8),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        s.node.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: cs.onSurface,
                                          fontSize: 9,
                                          fontWeight: FontWeight.w500,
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
  final String? selectedId;

  const _CosmosPainter({
    required this.stars,
    required this.center,
    required this.tracePath,
    this.selectedId,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Subtle background stars
    final rng = math.Random(2026);
    final starPaint = Paint();
    for (int i = 0; i < 120; i++) {
      final sx = rng.nextDouble() * size.width;
      final sy = rng.nextDouble() * size.height;
      final sr = 0.5 + rng.nextDouble() * 1.2;
      final alpha = 0.08 + rng.nextDouble() * 0.18;
      starPaint.color = const Color(0xFFE2E8F0).withOpacity(alpha);
      canvas.drawCircle(Offset(sx, sy), sr, starPaint);
    }

    // Constellation filaments
    for (final s in stars) {
      final col = Color(s.node.accentColorValue);
      final linePaint = Paint()
        ..strokeWidth = s.node.id == selectedId ? 1.5 : 0.8
        ..color = col.withOpacity(s.node.id == selectedId ? 0.6 : 0.2);
      canvas.drawLine(s.parentPos, s.pos, linePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _CosmosPainter old) =>
      old.selectedId != selectedId ||
      old.stars.length != stars.length;
}
