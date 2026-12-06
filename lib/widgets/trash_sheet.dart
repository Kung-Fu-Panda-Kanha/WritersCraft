import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../state/app_state.dart';

/// 30-Day Recently Deleted (Trash) Vault so accidentally deleted novels,
/// poems, or chapters can be restored in 1 tap.
class TrashSheet extends StatelessWidget {
  final AppState appState;

  const TrashSheet({super.key, required this.appState});

  static Future<void> show(BuildContext context, AppState appState) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => TrashSheet(appState: appState),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: appState,
      builder: (context, _) {
        final prefs = appState.prefs;
        final cs = Theme.of(context).colorScheme;
        final items = appState.trashItems;

        return Container(
          height: MediaQuery.of(context).size.height * 0.72,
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
                padding: const EdgeInsets.fromLTRB(20, 4, 12, 8),
                child: Row(
                  children: [
                    Icon(Icons.delete_sweep_outlined, color: cs.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Recently Deleted',
                            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                          ),
                          Text(
                            'Items stay here for 30 days before permanent removal',
                            style: TextStyle(
                              fontSize: 11,
                              color: cs.onSurface.withOpacity(0.55),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (items.isNotEmpty)
                      TextButton(
                        onPressed: () {
                          HapticFeedback.mediumImpact();
                          appState.emptyTrash();
                        },
                        style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
                        child: const Text('Empty'),
                      ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 20),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: items.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.auto_delete_outlined,
                              size: 46,
                              color: cs.onSurface.withOpacity(0.28),
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'Trash is Empty',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Deleted works or pages will appear here safely for 30 days.',
                              style: TextStyle(
                                fontSize: 12,
                                color: cs.onSurface.withOpacity(0.5),
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                        itemCount: items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, idx) {
                          final item = items[idx];
                          final daysLeft = (30 -
                                  DateTime.now().difference(item.deletedAt).inDays)
                              .clamp(1, 30);
                          return Card(
                            margin: EdgeInsets.zero,
                            child: ListTile(
                              leading: Icon(
                                item.isProject
                                    ? Icons.auto_stories_outlined
                                    : Icons.article_outlined,
                                color: cs.primary,
                              ),
                              title: Text(
                                item.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                              subtitle: Text(
                                '${item.isProject ? 'Project' : 'Page'} · $daysLeft days left',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: cs.onSurface.withOpacity(0.55),
                                ),
                              ),
                              trailing: FilledButton.tonal(
                                onPressed: () {
                                  HapticFeedback.selectionClick();
                                  appState.restoreTrashItem(item.id);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('Restored "${item.title}"')),
                                  );
                                },
                                child: const Text('Restore'),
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
}
