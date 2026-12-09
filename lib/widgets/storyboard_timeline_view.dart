import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/novel_models.dart';
import '../state/app_state.dart';

/// Interactive Storyboard & Plot Timeline grouped by classic narrative beats.
class StoryboardTimelineView extends StatelessWidget {
  final AppState appState;
  final VoidCallback onOpenInEditor;

  const StoryboardTimelineView({
    super.key,
    required this.appState,
    required this.onOpenInEditor,
  });

  static const List<(String id, String label, int colorHex)> storyBeats = [
    ('', 'Unassigned', 0xFF64748B),
    ('act1', 'Act I · Setup', 0xFF38BDF8),
    ('inciting', 'Inciting Incident', 0xFFF59E0B),
    ('rising', 'Rising Action', 0xFF10B981),
    ('midpoint', 'Midpoint', 0xFFA855F7),
    ('climax', 'Climax', 0xFFF43F5E),
    ('resolution', 'Resolution', 0xFFD4AF37),
  ];

  @override
  Widget build(BuildContext context) {
    final novel = appState.activeNovel;
    if (novel == null) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final allNodes = _flattenNodes(novel.nodes);

    return ListView.builder(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
      itemCount: storyBeats.length,
      itemBuilder: (context, colIdx) {
        final beat = storyBeats[colIdx];
        final beatNodes = allNodes
            .where((n) => n.storyBeat == beat.$1)
            .toList();
        final beatColor = Color(beat.$3);

        return Container(
          width: 256,
          margin: const EdgeInsets.only(right: 12),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest.withOpacity(0.28),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: beatColor.withOpacity(0.28)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Column Header
              Container(
                padding: const EdgeInsets.fromLTRB(14, 12, 12, 10),
                decoration: BoxDecoration(
                  color: beatColor.withOpacity(0.12),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(17),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: beatColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        beat.$2,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: cs.onSurface,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: beatColor.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${beatNodes.length}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: beatColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: beatNodes.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            beat.$1.isEmpty
                                ? 'All scenes are assigned to plot beats!'
                                : 'Tap ⋮ on any scene card to move it to ${beat.$2}.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurface.withOpacity(0.45),
                            ),
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(10, 10, 10, 72),
                        itemCount: beatNodes.length,
                        itemBuilder: (context, idx) {
                          final node = beatNodes[idx];
                          final accent = Color(node.accentColorValue);
                          return Container(
                            margin: const EdgeInsets.only(bottom: 9),
                            decoration: BoxDecoration(
                              color: cs.surface.withOpacity(0.88),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: accent.withOpacity(0.35),
                              ),
                            ),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () {
                                appState.selectNode(node.id);
                                onOpenInEditor();
                              },
                              child: Padding(
                                padding: const EdgeInsets.all(11),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          width: 4,
                                          height: 16,
                                          decoration: BoxDecoration(
                                            color: accent,
                                            borderRadius: BorderRadius.circular(2),
                                          ),
                                        ),
                                        const SizedBox(width: 7),
                                        Expanded(
                                          child: Text(
                                            node.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        PopupMenuButton<String>(
                                          padding: EdgeInsets.zero,
                                          iconSize: 18,
                                          tooltip: 'Assign Plot Beat',
                                          onSelected: (newBeat) {
                                            HapticFeedback.selectionClick();
                                            node.storyBeat = newBeat;
                                            appState.notifyNodeContentChanged();
                                          },
                                          itemBuilder: (_) => storyBeats
                                              .map((b) => PopupMenuItem<String>(
                                                    value: b.$1,
                                                    child: Row(
                                                      children: [
                                                        Container(
                                                          width: 8,
                                                          height: 8,
                                                          decoration: BoxDecoration(
                                                            color: Color(b.$3),
                                                            shape: BoxShape.circle,
                                                          ),
                                                        ),
                                                        const SizedBox(width: 8),
                                                        Text(
                                                          b.$2,
                                                          style: TextStyle(
                                                            fontSize: 13,
                                                            fontWeight: node.storyBeat == b.$1
                                                                ? FontWeight.w700
                                                                : FontWeight.w400,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ))
                                              .toList(),
                                        ),
                                      ],
                                    ),
                                    if (node.plainText.trim().isNotEmpty) ...[
                                      const SizedBox(height: 5),
                                      Text(
                                        node.plainText.trim(),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          height: 1.35,
                                          color: cs.onSurface.withOpacity(0.68),
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        if (node.povCharacter.trim().isNotEmpty)
                                          Container(
                                            margin: const EdgeInsets.only(right: 6),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: cs.primary.withOpacity(0.12),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              node.povCharacter.trim(),
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w600,
                                                color: cs.primary,
                                              ),
                                            ),
                                          ),
                                        Text(
                                          '${node.wordCount}w · ${node.status.label}',
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            color: cs.onSurface.withOpacity(0.55),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  List<StoryNode> _flattenNodes(List<StoryNode> roots) {
    final out = <StoryNode>[];
    void visit(List<StoryNode> list) {
      for (final n in list) {
        out.add(n);
        if (n.children.isNotEmpty) visit(n.children);
      }
    }
    visit(roots);
    return out;
  }
}
