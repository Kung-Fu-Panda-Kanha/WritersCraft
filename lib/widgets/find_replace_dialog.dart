import 'package:flutter/material.dart';
import '../models/novel_models.dart';
import '../state/app_state.dart';

/// Global Find & Replace dialog across all Arcs, Sub-Arcs, Chapters, and Units.
class FindReplaceDialog {
  static Future<void> show(BuildContext context, AppState appState) async {
    final novel = appState.activeNovel;
    if (novel == null) return;

    final findCtrl = TextEditingController();
    final replaceCtrl = TextEditingController();

    int replaceInNodes(List<StoryNode> nodes, String find, String rep) {
      int hits = 0;
      for (final node in nodes) {
        if (node.plainText.contains(find)) {
          final parts = node.plainText.split(find);
          hits += parts.length - 1;
          node.plainText = parts.join(rep);
        }
        if (node.title.contains(find)) {
          hits++;
          node.title = node.title.replaceAll(find, rep);
        }
        hits += replaceInNodes(node.children, find, rep);
      }
      return hits;
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Global Find & Replace'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Rename a character, place, or term across every page in this novel.',
              style: TextStyle(fontSize: 12.5),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: findCtrl,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Find',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: replaceCtrl,
              decoration: const InputDecoration(
                labelText: 'Replace with',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final find = findCtrl.text;
              if (find.isEmpty) return;
              final count = replaceInNodes(novel.nodes, find, replaceCtrl.text);
              appState.saveNow();
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    count > 0
                        ? 'Replaced $count occurrence(s) across "${novel.title}".'
                        : 'No matches found for "$find".',
                  ),
                ),
              );
            },
            child: const Text('Replace All'),
          ),
        ],
      ),
    );
  }
}
