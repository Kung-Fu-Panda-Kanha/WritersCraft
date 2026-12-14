import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import '../models/novel_models.dart';
import '../state/app_state.dart';

/// Editorial Quote Card Studio — turn favorite novel lines or poem stanzas
/// into high-resolution PNG cards styled with your work title & pen name.
class QuoteCardSheet extends StatefulWidget {
  final AppState appState;
  final NovelProject? novel;
  final StoryNode? node;
  final String? initialQuote;
  final String? initialWorkTitle;

  const QuoteCardSheet({
    super.key,
    required this.appState,
    this.novel,
    this.node,
    this.initialQuote,
    this.initialWorkTitle,
  });

  static Future<void> show(
    BuildContext context, {
    required AppState appState,
    NovelProject? novel,
    StoryNode? node,
    String? initialQuote,
    String? initialWorkTitle,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => QuoteCardSheet(
        appState: appState,
        novel: novel,
        node: node,
        initialQuote: initialQuote,
        initialWorkTitle: initialWorkTitle,
      ),
    );
  }

  @override
  State<QuoteCardSheet> createState() => _QuoteCardSheetState();
}

class _QuoteCardStyle {
  final String name;
  final List<Color> gradient;
  final Color textColor;
  final Color accentColor;

  const _QuoteCardStyle({
    required this.name,
    required this.gradient,
    required this.textColor,
    required this.accentColor,
  });
}

class _QuoteCardSheetState extends State<QuoteCardSheet> {
  final GlobalKey _cardKey = GlobalKey();
  late final TextEditingController _quoteCtrl;
  late final TextEditingController _workCtrl;
  int _styleIndex = 0;
  bool _centered = true;
  bool _saving = false;

  static const List<_QuoteCardStyle> _styles = [
    _QuoteCardStyle(
      name: 'Obsidian Gold',
      gradient: [Color(0xFF10131A), Color(0xFF1B1F2A)],
      textColor: Color(0xFFF3EFE6),
      accentColor: Color(0xFFD4AF37),
    ),
    _QuoteCardStyle(
      name: 'Warm Parchment',
      gradient: [Color(0xFFF7F1E3), Color(0xFFEDE2CC)],
      textColor: Color(0xFF2B241B),
      accentColor: Color(0xFF9A5B25),
    ),
    _QuoteCardStyle(
      name: 'Midnight Velvet',
      gradient: [Color(0xFF141126), Color(0xFF241B3E)],
      textColor: Color(0xFFF2EEFF),
      accentColor: Color(0xFFA78BFA),
    ),
    _QuoteCardStyle(
      name: 'Sakura Study',
      gradient: [Color(0xFF24191F), Color(0xFF3A242D)],
      textColor: Color(0xFFFDF2F4),
      accentColor: Color(0xFFF4A2B5),
    ),
  ];

  @override
  void initState() {
    super.initState();
    final defaultWork = widget.initialWorkTitle ??
        widget.novel?.title ??
        widget.appState.activeNovel?.title ??
        (widget.appState.novels.isNotEmpty
            ? widget.appState.novels.first.title
            : "Writer's Craft");
    String? nodeSnippet;
    final rawNode = widget.node?.plainText.trim() ?? '';
    if (rawNode.isNotEmpty) {
      final firstPara = rawNode.split(RegExp(r'\n\s*\n')).first.trim();
      nodeSnippet = firstPara.length > 260
          ? '${firstPara.substring(0, 257).trimRight()}…'
          : firstPara;
    }
    _quoteCtrl = TextEditingController(
      text: widget.initialQuote ??
          nodeSnippet ??
          'Some stories wait quietly in the dark until someone is brave enough to turn the lamp on.',
    );
    _workCtrl = TextEditingController(text: defaultWork);
  }

  @override
  void dispose() {
    _quoteCtrl.dispose();
    _workCtrl.dispose();
    super.dispose();
  }

  Future<void> _exportPng() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final boundary =
          _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) {
        throw Exception('Preview not ready yet.');
      }
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) throw Exception('Failed to encode PNG.');
      final bytes = byteData.buffer.asUint8List();

      final docs = await getApplicationDocumentsDirectory();
      final dir = Directory(
        '${docs.path}${Platform.pathSeparator}NovelCraft${Platform.pathSeparator}QuoteCards',
      );
      if (!await dir.exists()) await dir.create(recursive: true);
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final outFile = File(
        '${dir.path}${Platform.pathSeparator}quote_card_$stamp.png',
      );
      await outFile.writeAsBytes(bytes, flush: true);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Saved HD Quote Card to ${outFile.path}'),
          duration: const Duration(seconds: 4),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not export quote card: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final prefs = widget.appState.prefs;
    final style = _styles[_styleIndex];
    final author = prefs.authorName.trim().isEmpty ? 'Author' : prefs.authorName;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: DraggableScrollableSheet(
        initialChildSize: 0.86,
        minChildSize: 0.6,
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
                        child: Icon(Icons.format_quote_rounded,
                            color: cs.primary, size: 20),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Shareable Quote Cards',
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              'Export HD aesthetic cards for your lines & poems',
                              style: TextStyle(fontSize: 11),
                            ),
                          ],
                        ),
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
                  child: ListView(
                    controller: scrollCtrl,
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
                    children: [
                      // Live Card Preview
                      RepaintBoundary(
                        key: _cardKey,
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 26, vertical: 28),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: style.gradient,
                            ),
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(
                              color: style.accentColor.withOpacity(0.35),
                              width: 1.2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.28),
                                blurRadius: 20,
                                offset: const Offset(0, 10),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: _centered
                                ? CrossAxisAlignment.center
                                : CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.format_quote_rounded,
                                color: style.accentColor.withOpacity(0.85),
                                size: 30,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                _quoteCtrl.text.trim().isEmpty
                                    ? 'Type your favorite line below...'
                                    : _quoteCtrl.text.trim(),
                                textAlign:
                                    _centered ? TextAlign.center : TextAlign.left,
                                style: TextStyle(
                                  fontFamily: 'serif',
                                  fontSize: 17,
                                  height: 1.6,
                                  fontStyle: FontStyle.italic,
                                  color: style.textColor,
                                ),
                              ),
                              const SizedBox(height: 20),
                              Container(
                                width: 38,
                                height: 1.5,
                                color: style.accentColor.withOpacity(0.65),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                _workCtrl.text.trim().isEmpty
                                    ? "Writer's Craft"
                                    : _workCtrl.text.trim(),
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.4,
                                  color: style.accentColor,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '— $author',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: style.textColor.withOpacity(0.72),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Theme Selector Row
                      Row(
                        children: [
                          Expanded(
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: List.generate(_styles.length, (idx) {
                                final s = _styles[idx];
                                final active = idx == _styleIndex;
                                return ChoiceChip(
                                  label: Text(s.name,
                                      style: const TextStyle(fontSize: 11.5)),
                                  selected: active,
                                  onSelected: (_) =>
                                      setState(() => _styleIndex = idx),
                                );
                              }),
                            ),
                          ),
                          IconButton(
                            tooltip: _centered
                                ? 'Switch to Left Align'
                                : 'Switch to Center Align',
                            icon: Icon(
                              _centered
                                  ? Icons.format_align_center_rounded
                                  : Icons.format_align_left_rounded,
                            ),
                            onPressed: () =>
                                setState(() => _centered = !_centered),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      TextField(
                        controller: _quoteCtrl,
                        minLines: 2,
                        maxLines: 5,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: 'Quote or Poem Stanza',
                          filled: true,
                          fillColor: cs.surfaceContainerHighest.withOpacity(0.24),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _workCtrl,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: 'Work / Book Title',
                          filled: true,
                          fillColor: cs.surfaceContainerHighest.withOpacity(0.24),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: _saving ? null : _exportPng,
                        icon: _saving
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.black),
                              )
                            : const Icon(Icons.download_rounded, size: 18),
                        label: Text(
                            _saving ? 'Rendering HD Card…' : 'Save HD Quote Card (PNG)'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
