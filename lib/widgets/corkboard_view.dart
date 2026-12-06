import 'package:flutter/material.dart';
import '../models/novel_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// Ultra-minimalist Corkboard with live search, type filter chips, and
/// Compact List / 2-Col Grid toggle so writers can scan and jump effortlessly.
class CorkboardView extends StatefulWidget {
  final AppState appState;
  final VoidCallback onOpenCard;

  const CorkboardView({
    super.key,
    required this.appState,
    required this.onOpenCard,
  });

  @override
  State<CorkboardView> createState() => _CorkboardViewState();
}

class _CorkboardViewState extends State<CorkboardView> {
  NodeType? _filterType; // null = All
  bool _isGrid = false; // Default to ultra-compact minimalist list
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<StoryNode> _flatten(List<StoryNode> nodes) {
    final result = <StoryNode>[];
    for (final n in nodes) {
      result.add(n);
      result.addAll(_flatten(n.children));
    }
    return result;
  }

  bool _matchesQuery(StoryNode n, String q) {
    if (q.isEmpty) return true;
    return n.title.toLowerCase().contains(q) ||
        n.plainText.toLowerCase().contains(q) ||
        n.povCharacter.toLowerCase().contains(q) ||
        n.setting.toLowerCase().contains(q) ||
        n.notes.toLowerCase().contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final novel = widget.appState.activeNovel;
    if (novel == null) return const SizedBox.shrink();

    final q = _query.trim().toLowerCase();
    final allCards = _flatten(novel.nodes);
    final cards = allCards.where((n) {
      final typeOk = _filterType == null || n.type == _filterType;
      return typeOk && _matchesQuery(n, q);
    }).toList();
    final colorScheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Minimalist Header + List/Grid Toggle
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              Text(
                'Corkboard (${cards.length})',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              const Spacer(),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                    value: false,
                    icon: Icon(Icons.view_list_rounded, size: 16),
                  ),
                  ButtonSegment(
                    value: true,
                    icon: Icon(Icons.grid_view_rounded, size: 16),
                  ),
                ],
                selected: {_isGrid},
                onSelectionChanged: (s) => setState(() => _isGrid = s.first),
              ),
            ],
          ),
        ),

        // Live Corkboard Search Bar
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(
            controller: _searchCtrl,
            onChanged: (val) => setState(() => _query = val),
            decoration: InputDecoration(
              hintText: 'Search cards by title, scene text, POV, or notes...',
              prefixIcon: const Icon(Icons.search_rounded, size: 18),
              suffixIcon: _query.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close_rounded, size: 17),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() => _query = '');
                      },
                    )
                  : null,
              isDense: true,
              filled: true,
              fillColor: colorScheme.surfaceContainerHighest.withOpacity(0.32),
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: Theme.of(context).dividerColor),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: Theme.of(context).dividerColor),
              ),
            ),
            style: const TextStyle(fontSize: 13),
          ),
        ),

        // Compact Type Filter Chips
        SizedBox(
          height: 38,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: const Text('All', style: TextStyle(fontSize: 12)),
                  selected: _filterType == null,
                  onSelected: (_) => setState(() => _filterType = null),
                ),
              ),
              ...NodeType.values.map((t) => Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(novel.labelForType(t),
                          style: const TextStyle(fontSize: 12)),
                      selected: _filterType == t,
                      onSelected: (_) => setState(() => _filterType = t),
                    ),
                  )),
            ],
          ),
        ),
        const SizedBox(height: 6),

        // Minimalist List, 2-Column Mini Tiles, or Empty State
        Expanded(
          child: cards.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _query.isNotEmpty
                              ? Icons.search_off_rounded
                              : Icons.dashboard_outlined,
                          size: 42,
                          color: colorScheme.onSurface.withOpacity(0.32),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _query.isNotEmpty
                              ? 'No cards match "$_query"'
                              : 'Your Corkboard is empty',
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _query.isNotEmpty
                              ? 'Try another keyword or clear your search filter.'
                              : 'Add an Arc, Sub-Arc, Chapter, or Unit to see it here.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: colorScheme.onSurface.withOpacity(0.55),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : _isGrid
                  ? GridView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 10,
                        childAspectRatio: 1.65,
                      ),
                      itemCount: cards.length,
                      itemBuilder: (context, idx) {
                        final card = cards[idx];
                        final accent = Color(card.accentColorValue);
                        return Card(
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () {
                              widget.appState.selectNode(card.id);
                              widget.onOpenCard();
                            },
                            child: Container(
                              decoration: BoxDecoration(
                                border: Border(
                                    left: BorderSide(color: accent, width: 3.5)),
                              ),
                              padding: const EdgeInsets.all(10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        novel.shortTagForType(card.type),
                                        style: TextStyle(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w800,
                                          color: accent,
                                        ),
                                      ),
                                      const Spacer(),
                                      CircleAvatar(
                                        radius: 3.5,
                                        backgroundColor:
                                            Color(card.status.colorValue),
                                      ),
                                    ],
                                  ),
                                  Text(
                                    card.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTheme.styledNodeTitle(
                                      fontPreset: card.titleFontPreset,
                                      italic: card.titleItalic,
                                      bold: card.titleBold,
                                      fontSize: 12.5,
                                      boldWeight: FontWeight.w700,
                                      normalWeight: FontWeight.w400,
                                    ),
                                  ),
                                  Text(
                                    '${card.totalWordCount}w',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: colorScheme.onSurface
                                          .withOpacity(0.55),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    )
                  : (_filterType == null && q.isEmpty && novel.nodes.length > 1 && cards.length == novel.nodes.length)
                      ? ReorderableListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                          itemCount: cards.length,
                          onReorder: (oldIndex, newIndex) {
                            widget.appState.reorderRootNode(oldIndex, newIndex);
                          },
                          itemBuilder: (context, idx) {
                            final card = cards[idx];
                            final accent = Color(card.accentColorValue);
                            final excerpt = card.plainText
                                .replaceAll(inlineImageTokenRegex, '')
                                .trim();
                            return Card(
                              key: ValueKey(card.id),
                              margin: const EdgeInsets.only(bottom: 8),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () {
                                  widget.appState.selectNode(card.id);
                                  widget.onOpenCard();
                                },
                                child: Container(
                                  decoration: BoxDecoration(
                                    border: Border(
                                      left: BorderSide(color: accent, width: 3.5),
                                    ),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 11),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Text(
                                                  novel.shortTagForType(card.type),
                                                  style: TextStyle(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w800,
                                                    color: accent,
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Container(
                                                  width: 6,
                                                  height: 6,
                                                  decoration: BoxDecoration(
                                                    color: Color(
                                                        card.status.colorValue),
                                                    shape: BoxShape.circle,
                                                  ),
                                                ),
                                                const SizedBox(width: 4),
                                                Text(
                                                  card.status.label,
                                                  style: TextStyle(
                                                    fontSize: 10,
                                                    color: colorScheme.onSurface
                                                        .withOpacity(0.55),
                                                  ),
                                                ),
                                                const Spacer(),
                                                Text(
                                                  '${card.totalWordCount}w',
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w600,
                                                    color: colorScheme.onSurface
                                                        .withOpacity(0.55),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              card.title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppTheme.styledNodeTitle(
                                                fontPreset: card.titleFontPreset,
                                                italic: card.titleItalic,
                                                bold: card.titleBold,
                                                fontSize: 14,
                                                boldWeight: FontWeight.w700,
                                                normalWeight: FontWeight.w500,
                                              ),
                                            ),
                                            if (excerpt.isNotEmpty) ...[
                                              const SizedBox(height: 3),
                                              Text(
                                                excerpt,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: colorScheme.onSurface
                                                      .withOpacity(0.6),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Icon(
                                        Icons.drag_indicator_rounded,
                                        size: 18,
                                        color: colorScheme.onSurface
                                            .withOpacity(0.32),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        )
                      : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                      itemCount: cards.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 6),
                      itemBuilder: (context, idx) {
                        final card = cards[idx];
                        final accent = Color(card.accentColorValue);
                        return Card(
                          margin: EdgeInsets.zero,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () {
                              widget.appState.selectNode(card.id);
                              widget.onOpenCard();
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 10),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                      radius: 4, backgroundColor: accent),
                                  const SizedBox(width: 10),
                                  SizedBox(
                                    width: 34,
                                    child: Text(
                                      novel.shortTagForType(card.type),
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        color: accent,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: Text(
                                      card.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTheme.styledNodeTitle(
                                        fontPreset: card.titleFontPreset,
                                        italic: card.titleItalic,
                                        bold: card.titleBold,
                                        fontSize: 13.5,
                                        boldWeight: FontWeight.w600,
                                        normalWeight: FontWeight.w400,
                                      ),
                                    ),
                                  ),
                                  CircleAvatar(
                                    radius: 3.5,
                                    backgroundColor:
                                        Color(card.status.colorValue),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '${card.totalWordCount}w',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: colorScheme.onSurface
                                          .withOpacity(0.55),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    size: 16,
                                    color:
                                        colorScheme.onSurface.withOpacity(0.4),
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
    );
  }
}
