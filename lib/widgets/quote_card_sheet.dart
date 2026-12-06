import 'dart:io';
import 'dart:ui' as ui;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import '../models/novel_models.dart';
import '../services/app_icon_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// Upgraded Poem & Quote Card Studio supporting:
/// - Full Poem Poster (all stanzas rendered cleanly with adjustable font size!)
/// - Stanza Picker pills (Stanza 1, Stanza 2, ... + Full Poem)
/// - Multi-Slide Carousel indicator (1 / N) for Instagram posts
/// - Custom Photo Background with Blur & Dimmer + 1-Tap Save PNG & Native Share
class QuoteCardSheet {
  static Future<void> show(
    BuildContext context, {
    required AppState appState,
    required NovelProject novel,
    required StoryNode node,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _QuoteCardBody(
        appState: appState,
        novel: novel,
        node: node,
      ),
    );
  }
}

class _QuoteCardBody extends StatefulWidget {
  final AppState appState;
  final NovelProject novel;
  final StoryNode node;

  const _QuoteCardBody({
    required this.appState,
    required this.novel,
    required this.node,
  });

  @override
  State<_QuoteCardBody> createState() => _QuoteCardBodyState();
}

class _QuoteCardBodyState extends State<_QuoteCardBody> {
  final GlobalKey _cardKey = GlobalKey();
  late final TextEditingController _quoteCtrl;
  late final List<String> _stanzas;
  late final String _fullText;

  int _selectedMode = -1; // -1 = Full Poem, 0..N-1 = Stanza index
  int _styleIdx = 0; // 0 = Obsidian, 1 = Gold, 2 = Paper
  bool _centered = true;
  bool _showSlideCounter = false;
  bool _saving = false;
  double _fontSize = 15.5;
  String? _bgPhotoPath;
  double _photoDim = 0.52;

  @override
  void initState() {
    super.initState();
    _fullText = widget.node.plainText
        .replaceAll(inlineImageTokenRegex, '')
        .trim();
    _stanzas = _fullText
        .split(RegExp(r'\n\s*\n'))
        .map((b) => b.trim())
        .where((b) => b.isNotEmpty)
        .toList();
    // Default to Full Poem if short/medium, or Stanza 1 if very long
    if (_stanzas.length > 1 && _fullText.length > 420) {
      _selectedMode = 0;
      _showSlideCounter = true;
      _quoteCtrl = TextEditingController(text: _stanzas.first);
    } else {
      _selectedMode = -1;
      _quoteCtrl = TextEditingController(
        text: _fullText.isEmpty ? 'Write a line worth remembering…' : _fullText,
      );
    }
    _centered = widget.novel.projectType == WritingProjectType.poetry ||
        widget.node.centerAligned;
  }

  @override
  void dispose() {
    _quoteCtrl.dispose();
    super.dispose();
  }

  void _selectMode(int mode) {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedMode = mode;
      if (mode == -1) {
        _showSlideCounter = false;
        _quoteCtrl.text = _fullText.isEmpty ? 'Write a line worth remembering…' : _fullText;
        if (_fullText.length > 360) _fontSize = 13.5;
      } else if (mode >= 0 && mode < _stanzas.length) {
        _showSlideCounter = _stanzas.length > 1;
        _quoteCtrl.text = _stanzas[mode];
        _fontSize = 16.0;
      }
    });
  }

  Future<void> _pickBgPhoto() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.image);
    final path = res?.files.single.path;
    if (path != null && File(path).existsSync()) {
      setState(() => _bgPhotoPath = path);
    }
  }

  Future<String?> _renderPngFile() async {
    final boundary =
        _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final image = await boundary.toImage(pixelRatio: 3.0);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) return null;
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(
      '${docs.path}${Platform.pathSeparator}NovelCraft${Platform.pathSeparator}Exports',
    );
    if (!await dir.exists()) await dir.create(recursive: true);
    final suffix = _selectedMode >= 0 ? 'Slide${_selectedMode + 1}' : 'Full';
    final outPath =
        '${dir.path}${Platform.pathSeparator}WritersCraft_${suffix}_${DateTime.now().millisecondsSinceEpoch}.png';
    await File(outPath).writeAsBytes(data.buffer.asUint8List(), flush: true);
    return outPath;
  }

  Future<void> _exportPng({bool shareAfter = false}) async {
    setState(() => _saving = true);
    try {
      final outPath = await _renderPngFile();
      if (outPath == null || !mounted) return;
      HapticFeedback.mediumImpact();
      if (shareAfter) {
        final shared = await AppIconService.shareFile(
          outPath,
          text: "Created with Writer's Craft",
        );
        if (!mounted) return;
        if (!shared) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Saved Quote Card PNG to Exports!')),
          );
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Saved Quote Card PNG to Exports!')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Export failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefs = widget.appState.prefs;
    final cs = Theme.of(context).colorScheme;
    final author = widget.novel.author.trim().isNotEmpty
        ? widget.novel.author.trim()
        : prefs.authorName;
    final sig = prefs.authorSignature.trim();

    final List<Color> bgColors;
    final Color fgColor;
    final Color accentColor;
    if (_styleIdx == 1) {
      bgColors = const [Color(0xFF1A150B), Color(0xFF0C0A07)];
      fgColor = const Color(0xFFF9F1DC);
      accentColor = const Color(0xFFD4AF37);
    } else if (_styleIdx == 2) {
      bgColors = const [Color(0xFFFAF6EE), Color(0xFFF0E6D2)];
      fgColor = const Color(0xFF231F1A);
      accentColor = const Color(0xFF8C4A27);
    } else {
      bgColors = [
        const Color(0xFF0D111A),
        Color.lerp(const Color(0xFF090B10), Color(prefs.accentColorValue), 0.16)!,
      ];
      fgColor = const Color(0xFFEAEFF8);
      accentColor = Color(prefs.accentColorValue);
    }

    return Container(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      decoration: BoxDecoration(
        color: Color(prefs.themePreset.cardHex).withOpacity(0.98),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: cs.onSurface.withOpacity(0.22),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            Row(
              children: [
                Icon(Icons.format_quote_rounded, color: cs.primary),
                const SizedBox(width: 8),
                const Text(
                  'Poem & Quote Card Studio',
                  style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),

            // Stanza Picker + Full Poem Mode Strip (handles long poems effortlessly!)
            if (_stanzas.length > 1) ...[
              const SizedBox(height: 6),
              SizedBox(
                height: 36,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: const Text('Full Poem', style: TextStyle(fontSize: 11.5)),
                        selected: _selectedMode == -1,
                        showCheckmark: false,
                        onSelected: (_) => _selectMode(-1),
                      ),
                    ),
                    for (int i = 0; i < _stanzas.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text('Slide ${i + 1}',
                              style: const TextStyle(fontSize: 11.5)),
                          selected: _selectedMode == i,
                          showCheckmark: false,
                          onSelected: (_) => _selectMode(i),
                        ),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 10),

            // Live Exportable Card Preview
            RepaintBoundary(
              key: _cardKey,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: (_bgPhotoPath != null && File(_bgPhotoPath!).existsSync())
                          ? ImageFiltered(
                              imageFilter: ui.ImageFilter.blur(sigmaX: 2.5, sigmaY: 2.5),
                              child: Image.file(
                                File(_bgPhotoPath!),
                                fit: BoxFit.cover,
                                cacheWidth: 900,
                              ),
                            )
                          : DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: bgColors,
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                              ),
                            ),
                    ),
                    if (_bgPhotoPath != null && File(_bgPhotoPath!).existsSync())
                      Positioned.fill(
                        child: ColoredBox(
                          color: Colors.black.withOpacity(_photoDim),
                        ),
                      ),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: accentColor.withOpacity(0.45)),
                      ),
                      child: Column(
                        crossAxisAlignment: _centered
                            ? CrossAxisAlignment.center
                            : CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.node.title.toUpperCase(),
                            textAlign: _centered ? TextAlign.center : TextAlign.start,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.8,
                              color: accentColor,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            _quoteCtrl.text.trim().isEmpty
                                ? 'Your quote or stanza appears here…'
                                : _quoteCtrl.text.trim(),
                            textAlign: _centered ? TextAlign.center : TextAlign.start,
                            style: AppTheme.styledNodeTitle(
                              fontPreset: 'serif',
                              italic: widget.novel.projectType == WritingProjectType.poetry,
                              bold: false,
                              fontSize: _fontSize,
                              height: 1.65,
                              color: fgColor,
                            ),
                          ),
                          const SizedBox(height: 18),
                          Container(
                            width: 34,
                            height: 1.5,
                            color: accentColor.withOpacity(0.55),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            author,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: fgColor.withOpacity(0.9),
                            ),
                          ),
                          if (sig.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              sig,
                              style: TextStyle(
                                fontSize: 10.5,
                                color: fgColor.withOpacity(0.55),
                              ),
                            ),
                          ],
                          if (_showSlideCounter && _selectedMode >= 0 && _stanzas.length > 1) ...[
                            const SizedBox(height: 10),
                            Text(
                              '${_selectedMode + 1} / ${_stanzas.length}',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.2,
                                color: accentColor.withOpacity(0.8),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Font Size + Photo BG Controls
            Row(
              children: [
                const Icon(Icons.format_size_rounded, size: 16),
                Expanded(
                  child: Slider(
                    value: _fontSize,
                    min: 11.5,
                    max: 22.0,
                    onChanged: (v) => setState(() => _fontSize = v),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _pickBgPhoto,
                  icon: const Icon(Icons.photo_outlined, size: 15),
                  label: Text(_bgPhotoPath != null ? 'Photo ✓' : 'Photo BG',
                      style: const TextStyle(fontSize: 11.5)),
                ),
                if (_bgPhotoPath != null)
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 17),
                    onPressed: () => setState(() => _bgPhotoPath = null),
                  ),
              ],
            ),

            // Style & Alignment Row
            Row(
              children: [
                Expanded(
                  child: SegmentedButton<int>(
                    segments: const [
                      ButtonSegment(value: 0, label: Text('Obsidian')),
                      ButtonSegment(value: 1, label: Text('Gold')),
                      ButtonSegment(value: 2, label: Text('Paper')),
                    ],
                    selected: {_styleIdx},
                    onSelectionChanged: (s) => setState(() => _styleIdx = s.first),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.outlined(
                  tooltip: _centered ? 'Align Left' : 'Center Text',
                  onPressed: () => setState(() => _centered = !_centered),
                  icon: Icon(
                    _centered
                        ? Icons.format_align_center_rounded
                        : Icons.format_align_left_rounded,
                    size: 18,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            TextField(
              controller: _quoteCtrl,
              maxLines: 3,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Edit Card Text',
                filled: true,
                fillColor: cs.surfaceContainerHighest.withOpacity(0.24),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 14),

            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _saving ? null : () => _exportPng(shareAfter: false),
                    icon: const Icon(Icons.download_rounded, size: 17),
                    label: const Text('Save PNG'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _saving ? null : () => _exportPng(shareAfter: true),
                    icon: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.share_rounded, size: 17),
                    label: const Text('Share Card'),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
