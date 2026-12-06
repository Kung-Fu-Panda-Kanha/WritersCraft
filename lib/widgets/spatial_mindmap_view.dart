import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/novel_models.dart';
import '../state/app_state.dart';

class _MindLink {
  final String fromId;
  final String toId;
  final String label;
  final int colorHex;

  const _MindLink({
    required this.fromId,
    required this.toId,
    required this.label,
    required this.colorHex,
  });
}

/// Infinite 2D Spatial Mind-Map & Storyboard Canvas (Obsidian Canvas / Milanote style).
/// Pan & zoom freely, drag chapter/poem cards anywhere, draw colored labeled relationship
/// arrows between cards, and tap any card to open it directly in the editor.
class SpatialMindMapView extends StatefulWidget {
  final AppState appState;
  final VoidCallback onOpenNode;

  const SpatialMindMapView({
    super.key,
    required this.appState,
    required this.onOpenNode,
  });

  @override
  State<SpatialMindMapView> createState() => _SpatialMindMapViewState();
}

class _SpatialMindMapViewState extends State<SpatialMindMapView> {
  final TransformationController _transformCtrl = TransformationController();
  final Map<String, Offset> _positions = {};
  final List<_MindLink> _links = [];
  String? _linkSourceId;
  bool _linkingMode = false;

  @override
  void dispose() {
    _transformCtrl.dispose();
    super.dispose();
  }

  List<StoryNode> _flatten(List<StoryNode> nodes) {
    final out = <StoryNode>[];
    for (final n in nodes) {
      out.add(n);
      out.addAll(_flatten(n.children));
    }
    return out;
  }

  void _ensurePositions(List<StoryNode> nodes) {
    for (int i = 0; i < nodes.length; i++) {
      final n = nodes[i];
      _positions.putIfAbsent(n.id, () {
        final col = i % 3;
        final row = i ~/ 3;
        return Offset(120.0 + col * 240.0, 110.0 + row * 170.0);
      });
    }
  }

  Future<void> _createLink(StoryNode from, StoryNode to) async {
    const presets = [
      ('Leads to', 0xFF38BDF8),
      ('Conflict', 0xFFEF4444),
      ('Loves', 0xFFF472B6),
      ('Reveals', 0xFFF59E0B),
      ('Echoes', 0xFFA855F7),
    ];
    final picked = await showDialog<(String, int)>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text('Connect "${from.title}" → "${to.title}"',
            style: const TextStyle(fontSize: 15)),
        children: presets
            .map((p) => SimpleDialogOption(
                  onPressed: () => Navigator.pop(ctx, p),
                  child: Row(
                    children: [
                      CircleAvatar(radius: 5, backgroundColor: Color(p.$2)),
                      const SizedBox(width: 10),
                      Text(p.$1),
                    ],
                  ),
                ))
            .toList(),
      ),
    );
    if (picked != null) {
      HapticFeedback.mediumImpact();
      setState(() {
        _links.add(_MindLink(
          fromId: from.id,
          toId: to.id,
          label: picked.$1,
          colorHex: picked.$2,
        ));
        _linkSourceId = null;
        _linkingMode = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final novel = widget.appState.activeNovel;
    if (novel == null) return const SizedBox.shrink();

    final nodes = _flatten(novel.nodes);
    _ensurePositions(nodes);
    final cs = Theme.of(context).colorScheme;

    return Stack(
      children: [
        // Infinite Pannable & Zoomable 2D Spatial Canvas
        InteractiveViewer(
          transformationController: _transformCtrl,
          constrained: false,
          boundaryMargin: const EdgeInsets.all(600),
          minScale: 0.45,
          maxScale: 2.0,
          child: SizedBox(
            width: 1800,
            height: 1400,
            child: Stack(
              children: [
                // Subtle Dot-Grid Background + Connection Arrows
                Positioned.fill(
                  child: CustomPaint(
                    painter: _MindMapCanvasPainter(
                      positions: _positions,
                      links: _links,
                      dotColor: cs.onSurface.withOpacity(0.10),
                    ),
                  ),
                ),

                // Draggable Story Cards
                for (final node in nodes)
                  Positioned(
                    left: _positions[node.id]!.dx,
                    top: _positions[node.id]!.dy,
                    child: GestureDetector(
                      onPanUpdate: (d) {
                        setState(() {
                          final cur = _positions[node.id]!;
                          _positions[node.id] = Offset(
                            (cur.dx + d.delta.dx).clamp(20.0, 1580.0),
                            (cur.dy + d.delta.dy).clamp(20.0, 1240.0),
                          );
                        });
                      },
                      onTap: () {
                        if (_linkingMode) {
                          if (_linkSourceId == null) {
                            HapticFeedback.selectionClick();
                            setState(() => _linkSourceId = node.id);
                          } else if (_linkSourceId != node.id) {
                            final src = nodes.firstWhere((n) => n.id == _linkSourceId);
                            _createLink(src, node);
                          }
                        } else {
                          widget.appState.selectNode(node.id);
                          widget.onOpenNode();
                        }
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 140),
                        width: 196,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Color(widget.appState.prefs.themePreset.cardHex)
                              .withOpacity(0.96),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: _linkSourceId == node.id
                                ? cs.primary
                                : Color(node.accentColorValue).withOpacity(0.55),
                            width: _linkSourceId == node.id ? 2.2 : 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.32),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Color(node.accentColorValue)
                                        .withOpacity(0.18),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    novel.shortTagForType(node.type),
                                    style: TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w800,
                                      color: Color(node.accentColorValue),
                                    ),
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  '${node.totalWordCount}w',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: cs.onSurface.withOpacity(0.5),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              node.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            if (node.plainText.trim().isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                node.plainText
                                    .replaceAll(inlineImageTokenRegex, '')
                                    .trim(),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: cs.onSurface.withOpacity(0.55),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),

        // Floating Minimalist Mind-Map Controls
        Positioned(
          top: 12,
          left: 14,
          right: 14,
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Color(widget.appState.prefs.themePreset.cardHex)
                      .withOpacity(0.92),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Theme.of(context).dividerColor),
                ),
                child: Text(
                  _linkingMode
                      ? (_linkSourceId == null
                          ? 'Tap first card to connect'
                          : 'Tap second card to draw link')
                      : 'Drag cards · Pinch to zoom',
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                ),
              ),
              const Spacer(),
              FilledButton.tonalIcon(
                onPressed: () {
                  HapticFeedback.selectionClick();
                  setState(() {
                    _linkingMode = !_linkingMode;
                    _linkSourceId = null;
                  });
                },
                icon: Icon(
                  _linkingMode ? Icons.close_rounded : Icons.hub_outlined,
                  size: 16,
                ),
                label: Text(_linkingMode ? 'Cancel' : 'Link',
                    style: const TextStyle(fontSize: 11.5)),
              ),
              const SizedBox(width: 6),
              IconButton.filledTonal(
                tooltip: 'Recenter Canvas',
                icon: const Icon(Icons.center_focus_strong_rounded, size: 18),
                onPressed: () => _transformCtrl.value = Matrix4.identity(),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MindMapCanvasPainter extends CustomPainter {
  final Map<String, Offset> positions;
  final List<_MindLink> links;
  final Color dotColor;

  const _MindMapCanvasPainter({
    required this.positions,
    required this.links,
    required this.dotColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Dot grid
    final dotPaint = Paint()..color = dotColor;
    for (double x = 32; x < size.width; x += 48) {
      for (double y = 32; y < size.height; y += 48) {
        canvas.drawCircle(Offset(x, y), 1.2, dotPaint);
      }
    }

    // Colored Connection Arrows + Labels
    for (final link in links) {
      final p1 = positions[link.fromId];
      final p2 = positions[link.toId];
      if (p1 == null || p2 == null) continue;
      final c1 = p1 + const Offset(98, 52);
      final c2 = p2 + const Offset(98, 52);
      final color = Color(link.colorHex);
      final paint = Paint()
        ..color = color.withOpacity(0.75)
        ..strokeWidth = 2.0
        ..style = PaintingStyle.stroke;

      final mid = Offset((c1.dx + c2.dx) / 2, (c1.dy + c2.dy) / 2 - 24);
      final path = Path()
        ..moveTo(c1.dx, c1.dy)
        ..quadraticBezierTo(mid.dx, mid.dy, c2.dx, c2.dy);
      canvas.drawPath(path, paint);

      // Arrowhead
      final angle = math.atan2(c2.dy - mid.dy, c2.dx - mid.dx);
      final a1 = c2 - Offset(math.cos(angle - 0.5) * 10, math.sin(angle - 0.5) * 10);
      final a2 = c2 - Offset(math.cos(angle + 0.5) * 10, math.sin(angle + 0.5) * 10);
      canvas.drawLine(c2, a1, paint);
      canvas.drawLine(c2, a2, paint);

      // Pill Label
      final tp = TextPainter(
        text: TextSpan(
          text: link.label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: color,
            backgroundColor: const Color(0xCC0A0B0E),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, mid - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _MindMapCanvasPainter old) => true;
}
