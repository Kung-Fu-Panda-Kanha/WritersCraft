import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/novel_models.dart';
import '../state/app_state.dart';

/// Draft Snapshots (Time Machine): Save, preview, and restore earlier drafts of any page.
class SnapshotsSheet extends StatefulWidget {
  final AppState appState;

  const SnapshotsSheet({super.key, required this.appState});

  static Future<void> show(BuildContext context, AppState appState) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SnapshotsSheet(appState: appState),
    );
  }

  @override
  State<SnapshotsSheet> createState() => _SnapshotsSheetState();
}

class _SnapshotsSheetState extends State<SnapshotsSheet> {
  String? _diffSnapId;

  List<({bool isAdded, bool isRemoved, String line})> _computeLineDiff(
    String oldText,
    String newText,
  ) {
    final oldLines = oldText.trim().split('\n').where((l) => l.trim().isNotEmpty).toList();
    final newLines = newText.trim().split('\n').where((l) => l.trim().isNotEmpty).toList();
    final oldSet = oldLines.toSet();
    final newSet = newLines.toSet();
    final out = <({bool isAdded, bool isRemoved, String line})>[];
    for (final l in oldLines) {
      if (!newSet.contains(l)) {
        out.add((isAdded: false, isRemoved: true, line: l));
      }
    }
    for (final l in newLines) {
      if (!oldSet.contains(l)) {
        out.add((isAdded: true, isRemoved: false, line: l));
      } else {
        out.add((isAdded: false, isRemoved: false, line: l));
      }
    }
    return out;
  }
  Future<void> _saveNewSnapshot(StoryNode node) async {
    final ctrl = TextEditingController(
      text: 'Draft ${node.snapshots.length + 1}',
    );
    final label = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Save Draft Snapshot'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Snapshot Name',
            hintText: 'e.g., Before ending rewrite',
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (label != null && label.trim().isNotEmpty) {
      HapticFeedback.selectionClick();
      widget.appState.savePageSnapshot(node, label.trim());
      if (mounted) setState(() {});
    }
  }

  String _fmtDate(DateTime dt) {
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$d/$m · $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final node = widget.appState.activeNodePath?.node;
    if (node == null) return const SizedBox.shrink();
    final prefs = widget.appState.prefs;
    final cs = Theme.of(context).colorScheme;

    return Container(
      height: MediaQuery.of(context).size.height * 0.76,
      decoration: BoxDecoration(
        color: Color(prefs.themePreset.cardHex).withOpacity(0.98),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
            child: Row(
              children: [
                Icon(Icons.history_rounded, color: cs.primary, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Draft Snapshots',
                        style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        node.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: cs.onSurface.withOpacity(0.55),
                        ),
                      ),
                    ],
                  ),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => _saveNewSnapshot(node),
                  icon: const Icon(Icons.bookmark_add_outlined, size: 16),
                  label: const Text('Save Now', style: TextStyle(fontSize: 12)),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Expanded(
            child: node.snapshots.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Text(
                        'No snapshots saved for this page yet.\nTap "Save Now" before big rewrites so you can always restore an earlier draft.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.5,
                          color: cs.onSurface.withOpacity(0.5),
                        ),
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                    itemCount: node.snapshots.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) {
                      final snap = node.snapshots[node.snapshots.length - 1 - i];
                      return Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: cs.onSurface.withOpacity(0.04),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Theme.of(context).dividerColor),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    snap.label,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${snap.wordCount}w · ${_fmtDate(snap.savedAt)}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: cs.onSurface.withOpacity(0.55),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              snap.plainText.trim().isEmpty
                                  ? '(Empty draft)'
                                  : snap.plainText.trim(),
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                height: 1.45,
                                color: cs.onSurface.withOpacity(0.7),
                              ),
                            ),
                            const SizedBox(height: 10),
                            if (_diffSnapId == snap.id) ...[
                              const SizedBox(height: 10),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.black.withOpacity(0.22),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                      color: Theme.of(context).dividerColor),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    for (final d in _computeLineDiff(
                                            snap.plainText, node.plainText)
                                        .take(12))
                                      Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 3),
                                        child: Text(
                                          d.isRemoved
                                              ? '- ${d.line}'
                                              : d.isAdded
                                                  ? '+ ${d.line}'
                                                  : '  ${d.line}',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: d.isRemoved
                                                ? Colors.redAccent.shade100
                                                : d.isAdded
                                                    ? const Color(0xFF34D399)
                                                    : cs.onSurface
                                                        .withOpacity(0.55),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                OutlinedButton(
                                  onPressed: () {
                                    setState(() {
                                      _diffSnapId =
                                          _diffSnapId == snap.id ? null : snap.id;
                                    });
                                  },
                                  child: Text(
                                    _diffSnapId == snap.id
                                        ? 'Hide Diff'
                                        : 'Compare Diff',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                FilledButton.tonal(
                                  onPressed: () {
                                    HapticFeedback.mediumImpact();
                                    widget.appState.restorePageSnapshot(node, snap);
                                    Navigator.pop(context);
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('Restored "${snap.label}"'),
                                      ),
                                    );
                                  },
                                  child: const Text('Restore Draft',
                                      style: TextStyle(fontSize: 12)),
                                ),
                                const Spacer(),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline_rounded,
                                      size: 18),
                                  onPressed: () {
                                    widget.appState
                                        .deletePageSnapshot(node, snap.id);
                                    setState(() {});
                                  },
                                ),
                              ],
                            ),
                          ],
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
