import 'package:flutter/material.dart';
import '../models/novel_models.dart';
import '../state/app_state.dart';

class _SearchHit {
  final NovelProject novel;
  final StoryNode? node;
  final String snippet;

  const _SearchHit({
    required this.novel,
    this.node,
    required this.snippet,
  });
}

/// Global full-library search across all Novels, Poems, Short Stories, Scripts, and Journals.
/// Finds matching titles, prose excerpts, POV characters, and notes and jumps directly to the page.
class GlobalSearchSheet extends StatefulWidget {
  final AppState appState;

  const GlobalSearchSheet({super.key, required this.appState});

  static Future<void> show(BuildContext context, AppState appState) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => GlobalSearchSheet(appState: appState),
    );
  }

  @override
  State<GlobalSearchSheet> createState() => _GlobalSearchSheetState();
}

class _GlobalSearchSheetState extends State<GlobalSearchSheet> {
  final TextEditingController _ctrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  List<_SearchHit> _runSearch(String raw) {
    final q = raw.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final hits = <_SearchHit>[];

    void walk(NovelProject novel, List<StoryNode> nodes) {
      for (final n in nodes) {
        final titleMatch = n.title.toLowerCase().contains(q);
        final bodyIdx = n.plainText.toLowerCase().indexOf(q);
        final noteMatch = n.notes.toLowerCase().contains(q);
        final povMatch = n.povCharacter.toLowerCase().contains(q);
        if (titleMatch || bodyIdx >= 0 || noteMatch || povMatch) {
          String snippet;
          if (bodyIdx >= 0) {
            final start = (bodyIdx - 32).clamp(0, n.plainText.length);
            final end = (bodyIdx + q.length + 68).clamp(0, n.plainText.length);
            snippet = n.plainText.substring(start, end).replaceAll('\n', ' ').trim();
            if (start > 0) snippet = '…$snippet';
            if (end < n.plainText.length) snippet = '$snippet…';
          } else if (povMatch) {
            snippet = 'POV: ${n.povCharacter}';
          } else if (noteMatch) {
            snippet = 'Note: ${n.notes}';
          } else {
            snippet = '${novel.labelForType(n.type)} · ${n.totalWordCount} words';
          }
          hits.add(_SearchHit(novel: novel, node: n, snippet: snippet));
        }
        walk(novel, n.children);
      }
    }

    for (final novel in widget.appState.novels) {
      if (novel.title.toLowerCase().contains(q) ||
          novel.synopsis.toLowerCase().contains(q) ||
          novel.genre.toLowerCase().contains(q)) {
        hits.add(_SearchHit(
          novel: novel,
          snippet: '${novel.projectType.label} · ${novel.genre} · ${novel.totalWordCount}w',
        ));
      }
      walk(novel, novel.nodes);
    }
    return hits;
  }

  @override
  Widget build(BuildContext context) {
    final prefs = widget.appState.prefs;
    final cs = Theme.of(context).colorScheme;
    final hits = _runSearch(_query);

    return Container(
      height: MediaQuery.of(context).size.height * 0.82,
      decoration: BoxDecoration(
        color: Color(prefs.themePreset.cardHex).withOpacity(0.98),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(top: 10, bottom: 8),
              decoration: BoxDecoration(
                color: cs.onSurface.withOpacity(0.22),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: TextField(
              controller: _ctrl,
              autofocus: true,
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: 'Search all novels, poems, lines, characters...',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          _ctrl.clear();
                          setState(() => _query = '');
                        },
                      )
                    : IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () => Navigator.pop(context),
                      ),
                filled: true,
                fillColor: cs.surfaceContainerHighest.withOpacity(0.32),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          Expanded(
            child: _query.trim().isEmpty
                ? Center(
                    child: Text(
                      'Type any word, poem line, or character name\nto search across your entire library.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: cs.onSurface.withOpacity(0.5),
                      ),
                    ),
                  )
                : hits.isEmpty
                    ? Center(
                        child: Text(
                          'No matches for "$_query"',
                          style: TextStyle(
                            fontSize: 13.5,
                            color: cs.onSurface.withOpacity(0.55),
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                        itemCount: hits.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 6),
                        itemBuilder: (_, i) {
                          final hit = hits[i];
                          return Card(
                            margin: EdgeInsets.zero,
                            child: ListTile(
                              dense: true,
                              leading: Icon(
                                hit.node == null
                                    ? Icons.auto_stories_rounded
                                    : Icons.article_outlined,
                                color: cs.primary,
                                size: 20,
                              ),
                              title: Text(
                                hit.node != null
                                    ? '${hit.node!.title}  ·  ${hit.novel.title}'
                                    : hit.novel.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                              subtitle: Text(
                                hit.snippet,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: cs.onSurface.withOpacity(0.62),
                                ),
                              ),
                              trailing: const Icon(Icons.chevron_right_rounded, size: 18),
                              onTap: () {
                                Navigator.pop(context);
                                widget.appState.openNovel(hit.novel.id);
                                if (hit.node != null) {
                                  widget.appState.selectNode(hit.node!.id);
                                }
                              },
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
