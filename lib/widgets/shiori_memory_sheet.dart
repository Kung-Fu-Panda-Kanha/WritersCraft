import 'package:flutter/material.dart';
import '../state/app_state.dart';
import 'anime_assistant_sheet.dart';

/// Transparent manager for Shiori's Adaptive Memory ("Shiori's Notebook").
/// Shows what Shiori has learned from chatting with you, lets you teach her
/// new preferences directly, or delete/reset memories anytime.
class ShioriMemorySheet extends StatefulWidget {
  final AppState appState;

  const ShioriMemorySheet({super.key, required this.appState});

  static Future<void> show(BuildContext context, AppState appState) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ShioriMemorySheet(appState: appState),
    );
  }

  @override
  State<ShioriMemorySheet> createState() => _ShioriMemorySheetState();
}

class _ShioriMemorySheetState extends State<ShioriMemorySheet> {
  final TextEditingController _teachCtrl = TextEditingController();

  AppState get appState => widget.appState;

  @override
  void dispose() {
    _teachCtrl.dispose();
    super.dispose();
  }

  void _addNote() {
    final text = _teachCtrl.text.trim();
    if (text.isEmpty) return;
    appState.addShioriMemory(text);
    _teachCtrl.clear();
    FocusScope.of(context).unfocus();
  }

  Future<void> _confirmReset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Clear Shiori's Memory?"),
        content: const Text(
          'Shiori will forget everything she learned from past chats and start fresh. Your novels and settings will not be affected.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear All'),
          ),
        ],
      ),
    );
    if (ok == true) {
      appState.clearShioriMemories();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: appState,
      builder: (context, _) {
        final prefs = appState.prefs;
        final cs = Theme.of(context).colorScheme;
        final memories = prefs.shioriMemories;
        final chats = prefs.shioriChatCount;
        final bond = appState.shioriBondLabel;

        return Padding(
          padding:
              EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
          child: DraggableScrollableSheet(
            initialChildSize: 0.80,
            minChildSize: 0.55,
            maxChildSize: 0.94,
            expand: false,
            builder: (ctx, scrollCtrl) {
              return Container(
                decoration: BoxDecoration(
                  color: Color(prefs.themePreset.cardHex).withOpacity(0.98),
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(26)),
                  border: Border.all(color: Theme.of(ctx).dividerColor),
                ),
                child: Column(
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(top: 10, bottom: 6),
                        decoration: BoxDecoration(
                          color: cs.onSurface.withOpacity(0.22),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 4, 10, 10),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: cs.primary.withOpacity(0.65),
                                width: 1.5,
                              ),
                            ),
                            child: const ClipOval(
                              child: Image(
                                image: AssetImage(
                                  AnimeAssistantSheet.avatarAsset,
                                ),
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  "Shiori's Adaptive Memory",
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  '$bond · $chats ${chats == 1 ? 'chat' : 'chats'} · ${memories.length}/24 notes',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: cs.onSurface.withOpacity(0.6),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (memories.isNotEmpty)
                            IconButton(
                              tooltip: 'Reset Memory',
                              icon: const Icon(Icons.delete_sweep_outlined,
                                  size: 20),
                              onPressed: _confirmReset,
                            ),
                          IconButton(
                            icon: const Icon(Icons.close_rounded, size: 21),
                            onPressed: () => Navigator.pop(context),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _teachCtrl,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => _addNote(),
                              decoration: InputDecoration(
                                hintText:
                                    'Teach Shiori (e.g. "I love dark twists & blunt feedback")',
                                isDense: true,
                                filled: true,
                                fillColor: cs.surfaceContainerHighest
                                    .withOpacity(0.28),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed: _addNote,
                            child: const Text('Add'),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: memories.isEmpty
                          ? Center(
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 28),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.auto_stories_outlined,
                                      size: 40,
                                      color: cs.primary.withOpacity(0.55),
                                    ),
                                    const SizedBox(height: 10),
                                    const Text(
                                      'Shiori\'s notebook is empty for now',
                                      style: TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      'As you chat with Shiori, she\'ll naturally learn your writing tastes, humor, favorite tropes, and how you like feedback—adapting to you over time. Everything stays privately on your device.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        height: 1.45,
                                        color: cs.onSurface.withOpacity(0.62),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : ListView.separated(
                              controller: scrollCtrl,
                              padding:
                                  const EdgeInsets.fromLTRB(16, 6, 16, 24),
                              itemCount: memories.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (ctx, idx) {
                                final note = memories[idx];
                                return Container(
                                  padding: const EdgeInsets.fromLTRB(
                                      14, 10, 8, 10),
                                  decoration: BoxDecoration(
                                    color: cs.surfaceContainerHighest
                                        .withOpacity(0.24),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color:
                                          cs.outlineVariant.withOpacity(0.24),
                                    ),
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Padding(
                                        padding: const EdgeInsets.only(top: 2),
                                        child: Icon(
                                          Icons.bookmark_rounded,
                                          size: 16,
                                          color: cs.primary,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          note,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            height: 1.4,
                                          ),
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Forget this note',
                                        visualDensity: VisualDensity.compact,
                                        icon: Icon(
                                          Icons.close_rounded,
                                          size: 17,
                                          color: cs.onSurface.withOpacity(0.45),
                                        ),
                                        onPressed: () =>
                                            appState.removeShioriMemoryAt(idx),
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
            },
          ),
        );
      },
    );
  }
}
