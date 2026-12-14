import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/novel_models.dart';
import '../state/app_state.dart';

/// Quick Capture Scratchpad for sudden dialogue lines, metaphors, and plot sparks.
/// Auto-saves immediately to StudioPreferences.studioScratchpad and lets you
/// append your notes directly into any work in 1 tap.
class ScratchpadSheet extends StatefulWidget {
  final AppState appState;

  const ScratchpadSheet({super.key, required this.appState});

  static Future<void> show(BuildContext context, AppState appState) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ScratchpadSheet(appState: appState),
    );
  }

  @override
  State<ScratchpadSheet> createState() => _ScratchpadSheetState();
}

class _ScratchpadSheetState extends State<ScratchpadSheet> {
  late final TextEditingController _ctrl;
  String? _selectedNovelId;

  AppState get appState => widget.appState;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: appState.prefs.studioScratchpad);
    if (appState.novels.isNotEmpty) {
      _selectedNovelId = appState.activeNovel?.id ?? appState.novels.first.id;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  int _wordCount(String text) {
    final t = text.trim();
    if (t.isEmpty) return 0;
    return t.split(RegExp(r'\s+')).length;
  }

  void _onChanged(String val) {
    appState.updatePreferences(studioScratchpad: val);
    setState(() {});
  }

  Future<void> _sendToWork() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty) return;
    if (appState.novels.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Create a work first to send notes into it.')),
      );
      return;
    }
    final novel = appState.novels.firstWhere(
      (n) => n.id == _selectedNovelId,
      orElse: () => appState.novels.first,
    );
    appState.openNovel(novel.id);
    final activeTrail = appState.activeNodePath?.trail;
    StoryNode? targetNode = (activeTrail != null && activeTrail.isNotEmpty) ? activeTrail.last : null;
    if (targetNode == null && novel.nodes.isNotEmpty) {
      targetNode = novel.nodes.last;
    }
    if (targetNode != null) {
      appState.selectNode(targetNode.id);
      final existing = targetNode.plainText.trimRight();
      final updated = existing.isEmpty ? text : '$existing\n\n$text';
      appState.updateNodeContent(
        targetNode,
        plainText: updated,
        spans: List<StyleSpan>.from(targetNode.spans),
      );
      await appState.saveNow();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Appended scratchpad to "${novel.title}" → ${targetNode.title}'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final prefs = appState.prefs;
    final words = _wordCount(_ctrl.text);
    final chars = _ctrl.text.length;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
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
                margin: const EdgeInsets.only(top: 10, bottom: 6),
                decoration: BoxDecoration(
                  color: cs.onSurface.withOpacity(0.22),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 10, 8),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: cs.primary.withOpacity(0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.sticky_note_2_outlined,
                        color: cs.primary, size: 19),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Quick Capture Scratchpad',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '$words ${words == 1 ? 'word' : 'words'} · $chars chars · Auto-saved',
                          style: TextStyle(
                            fontSize: 11,
                            color: cs.onSurface.withOpacity(0.56),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Copy all',
                    icon: const Icon(Icons.copy_rounded, size: 19),
                    onPressed: _ctrl.text.trim().isEmpty
                        ? null
                        : () async {
                            await Clipboard.setData(
                                ClipboardData(text: _ctrl.text));
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('Scratchpad copied to clipboard.')),
                            );
                          },
                  ),
                  IconButton(
                    tooltip: 'Clear scratchpad',
                    icon: const Icon(Icons.delete_sweep_outlined, size: 20),
                    onPressed: _ctrl.text.isEmpty
                        ? null
                        : () {
                            _ctrl.clear();
                            _onChanged('');
                          },
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 21),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: TextField(
                  controller: _ctrl,
                  onChanged: _onChanged,
                  maxLines: null,
                  expands: true,
                  textAlignVertical: TextAlignVertical.top,
                  style: const TextStyle(fontSize: 14.5, height: 1.55),
                  decoration: InputDecoration(
                    hintText:
                        'Jot down a sudden line of dialogue, a poem stanza, or a plot spark...\nEverything saves automatically.',
                    filled: true,
                    fillColor: cs.surfaceContainerHighest.withOpacity(0.22),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(
                          color: cs.outlineVariant.withOpacity(0.3)),
                    ),
                    contentPadding: const EdgeInsets.all(14),
                  ),
                ),
              ),
            ),
            if (appState.novels.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _selectedNovelId,
                        isDense: true,
                        decoration: InputDecoration(
                          labelText: 'Send to Work',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                        ),
                        items: appState.novels
                            .map((n) => DropdownMenuItem(
                                  value: n.id,
                                  child: Text(
                                    n.title,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 13),
                                  ),
                                ))
                            .toList(),
                        onChanged: (v) => setState(() => _selectedNovelId = v),
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton.icon(
                      onPressed: _ctrl.text.trim().isEmpty ? null : _sendToWork,
                      icon: const Icon(Icons.send_rounded, size: 16),
                      label: const Text('Append'),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
