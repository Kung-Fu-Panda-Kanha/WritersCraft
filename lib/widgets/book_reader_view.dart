import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import '../models/novel_models.dart';
import '../services/markdown_rich_text_converter.dart';
import '../services/studio_audio_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'book_publish_sheet.dart';

enum _EpubPaper {
  amoled('Night', 0xFF0A0B0E, 0xFFE2E5EC, 0xFF8A94A6, 0xFF232630),
  slate('Slate', 0xFF1A1E27, 0xFFD9DFE9, 0xFF8A94A6, 0xFF2D3340),
  sepia('Sepia', 0xFFF2E5C9, 0xFF342718, 0xFF7D684E, 0xFFDFCDA9),
  cream('Paper', 0xFFFAF6EE, 0xFF26221C, 0xFF7A7062, 0xFFE8DFCF);

  const _EpubPaper(this.label, this.bg, this.text, this.muted, this.border);
  final String label;
  final int bg;
  final int text;
  final int muted;
  final int border;
}

class _BookPageEntry {
  final bool isFrontCover;
  final bool isBackCover;
  final StoryNode? node;

  const _BookPageEntry({
    this.isFrontCover = false,
    this.isBackCover = false,
    this.node,
  });

  String get tocTitle {
    if (isFrontCover) return 'Front Cover';
    if (isBackCover) return 'Back Cover';
    return node?.title ?? 'Untitled';
  }
}

/// Swipe-to-Flip Interactive Illustrated Book Reader with real native Text-to-Speech (Read Aloud),
/// Front Cover, Mid-Page Illustrations (tap to pinch-zoom), and Back Cover.
class BookReaderView extends StatefulWidget {
  final AppState appState;

  const BookReaderView({super.key, required this.appState});

  @override
  State<BookReaderView> createState() => _BookReaderViewState();
}

class _BookReaderViewState extends State<BookReaderView> {
  final PageController _pageController = PageController();
  final FlutterTts _tts = FlutterTts();
  int _pageIndex = 0;
  _EpubPaper _paper = _EpubPaper.amoled;
  double _fontSize = 17.5;
  bool _serif = true;
  bool _justify = true;
  bool _showAa = false;
  bool _isSpeaking = false;
  double _ttsRate = 0.48;
  String _ttsLang = 'auto';

  @override
  void initState() {
    super.initState();
    if (!Platform.isLinux) {
      _tts.setCompletionHandler(() {
        if (mounted) setState(() => _isSpeaking = false);
      });
      _tts.setCancelHandler(() {
        if (mounted) setState(() => _isSpeaking = false);
      });
      _tts.setErrorHandler((_) {
        if (mounted) setState(() => _isSpeaking = false);
      });
    }
  }

  @override
  void dispose() {
    if (!Platform.isLinux) {
      _tts.stop();
    }
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _stopSpeech() async {
    if (!Platform.isLinux) {
      try {
        await _tts.stop();
      } catch (_) {}
    }
    if (mounted && _isSpeaking) {
      setState(() => _isSpeaking = false);
    }
  }

  Future<void> _toggleReadAloud(NovelProject novel, _BookPageEntry entry) async {
    HapticFeedback.selectionClick();
    if (Platform.isLinux) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Read Aloud TTS is available on Android, iOS, macOS, and Windows.')),
      );
      return;
    }
    if (_isSpeaking) {
      await _stopSpeech();
      return;
    }

    String speakText;
    if (entry.isFrontCover) {
      speakText = '${novel.title}${novel.author.isNotEmpty ? ', by ${novel.author}' : ''}.';
    } else if (entry.isBackCover) {
      speakText = novel.backCoverBlurb.trim().isNotEmpty
          ? novel.backCoverBlurb.trim()
          : novel.synopsis.trim();
    } else {
      final raw = (entry.node?.plainText ?? '')
          .replaceAll(inlineImageTokenRegex, ' ')
          .trim();
      speakText = '${entry.node?.title ?? ''}. $raw'.trim();
    }

    if (speakText.isEmpty) return;
    try {
      if (_ttsLang != 'auto') {
        await _tts.setLanguage(_ttsLang);
      }
      await _tts.setSpeechRate(_ttsRate);
      await _tts.setVolume(1.0);
      await _tts.setPitch(1.0);
      setState(() => _isSpeaking = true);
      await _tts.speak(speakText);
    } catch (e) {
      if (mounted) {
        setState(() => _isSpeaking = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not start Text-to-Speech: $e')),
        );
      }
    }
  }

  void _goToPage(int target) {
    HapticFeedback.selectionClick();
    _stopSpeech();
    _pageController.animateToPage(
      target,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  List<StoryNode> _collectReadableNodes(List<StoryNode> nodes) {
    final out = <StoryNode>[];
    for (final n in nodes) {
      if (n.plainText.trim().isNotEmpty || n.illustrations.isNotEmpty) {
        out.add(n);
      }
      out.addAll(_collectReadableNodes(n.children));
    }
    return out;
  }

  List<_BookPageEntry> _buildBookSequence(NovelProject novel) {
    final entries = <_BookPageEntry>[
      const _BookPageEntry(isFrontCover: true),
      ..._collectReadableNodes(novel.nodes).map((n) => _BookPageEntry(node: n)),
    ];
    final hasBackImg =
        novel.backCoverPath != null && File(novel.backCoverPath!).existsSync();
    final hasBlurb = novel.backCoverBlurb.trim().isNotEmpty ||
        novel.synopsis.trim().isNotEmpty;
    if (hasBackImg || hasBlurb) {
      entries.add(const _BookPageEntry(isBackCover: true));
    }
    return entries;
  }

  void _openImageLightbox(BuildContext context, String imagePath, String caption) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withOpacity(0.94),
      builder: (ctx) => Stack(
        children: [
          Center(
            child: InteractiveViewer(
              minScale: 0.8,
              maxScale: 4.5,
              child: Image.file(File(imagePath), fit: BoxFit.contain),
            ),
          ),
          if (caption.trim().isNotEmpty)
            Positioned(
              left: 20,
              right: 20,
              bottom: 28,
              child: Material(
                color: Colors.black.withOpacity(0.7),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Text(
                    caption,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            top: 14,
            right: 14,
            child: IconButton(
              icon: const Icon(Icons.close_rounded, color: Colors.white, size: 28),
              onPressed: () => Navigator.pop(ctx),
            ),
          ),
        ],
      ),
    );
  }

  void _openTocSheet(
    BuildContext context,
    List<_BookPageEntry> entries,
    int current,
  ) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 12),
        itemCount: entries.length,
        itemBuilder: (_, i) => ListTile(
          leading: Icon(
            entries[i].isFrontCover || entries[i].isBackCover
                ? Icons.auto_stories_outlined
                : Icons.article_outlined,
            size: 18,
          ),
          title: Text(
            entries[i].tocTitle,
            style: TextStyle(
              fontWeight: i == current ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
          trailing: Text('${i + 1}'),
          onTap: () {
            Navigator.pop(ctx);
            _goToPage(i);
          },
        ),
      ),
    );
  }

  List<Widget> _buildIllustratedContent(
    BuildContext context,
    StoryNode page,
    Color fg,
    Color muted,
    Color border,
  ) {
    final widgets = <Widget>[];
    final usedIds = <String>{};
    final textStyle = TextStyle(
      fontSize: _fontSize,
      height: 1.9,
      color: fg,
      fontFamilyFallback:
          AppTheme.fontFallbacksForPreset(_serif ? 'serif' : 'sans'),
    );

    Widget buildFigure(PageIllustration illus) {
      final f = File(illus.imagePath);
      if (!f.existsSync()) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: GestureDetector(
          onTap: () => _openImageLightbox(context, illus.imagePath, illus.caption),
          child: Column(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: border),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Image.file(
                    f,
                    fit: BoxFit.contain,
                    cacheWidth: 1080,
                  ),
                ),
              ),
              if (illus.caption.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  illus.caption.trim(),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontStyle: FontStyle.italic,
                    color: muted,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    int lastEnd = 0;
    for (final m in inlineImageTokenRegex.allMatches(page.plainText)) {
      final rawChunk = page.plainText.substring(lastEnd, m.start);
      final leadTrim = rawChunk.length - rawChunk.trimLeft().length;
      final chunk = rawChunk.trim();
      if (chunk.isNotEmpty) {
        widgets.add(
          SelectableText.rich(
            MarkdownRichTextConverter.buildRichTextSpan(
              chunk: chunk,
              chunkOffsetInPage: lastEnd + leadTrim,
              pageSpans: page.spans,
              baseStyle: textStyle,
              accentColor: Color(page.accentColorValue),
            ),
            textAlign: _justify ? TextAlign.justify : TextAlign.left,
          ),
        );
      }
      final illus = page.illustrationById(m.group(1) ?? '');
      if (illus != null) {
        usedIds.add(illus.id);
        widgets.add(buildFigure(illus));
      }
      lastEnd = m.end;
    }

    final rawTail = page.plainText.substring(lastEnd);
    final tailLeadTrim = rawTail.length - rawTail.trimLeft().length;
    final tail = rawTail.trim();
    if (tail.isNotEmpty) {
      widgets.add(
        SelectableText.rich(
          MarkdownRichTextConverter.buildRichTextSpan(
            chunk: tail,
            chunkOffsetInPage: lastEnd + tailLeadTrim,
            pageSpans: page.spans,
            baseStyle: textStyle,
            accentColor: Color(page.accentColorValue),
          ),
          textAlign: _justify ? TextAlign.justify : TextAlign.left,
        ),
      );
    }

    for (final illus in page.illustrations) {
      if (!usedIds.contains(illus.id)) {
        widgets.add(buildFigure(illus));
      }
    }

    return widgets;
  }

  @override
  Widget build(BuildContext context) {
    final novel = widget.appState.activeNovel;
    if (novel == null) return const SizedBox.shrink();

    final entries = _buildBookSequence(novel);
    final idx = _pageIndex.clamp(0, entries.length - 1);
    final currentEntry = entries[idx];
    final progress = (idx + 1) / entries.length;

    final bg = Color(_paper.bg);
    final fg = Color(_paper.text);
    final muted = Color(_paper.muted);
    final border = Color(_paper.border);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      color: bg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Running Book Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: border)),
            ),
            child: Row(
              children: [
                TextButton.icon(
                  onPressed: () => _openTocSheet(context, entries, idx),
                  icon: Icon(Icons.list_rounded, size: 16, color: muted),
                  label: Text('Pages', style: TextStyle(fontSize: 12, color: muted)),
                ),
                Expanded(
                  child: Text(
                    novel.title.toUpperCase(),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      letterSpacing: 1.8,
                      fontWeight: FontWeight.w600,
                      color: muted,
                    ),
                  ),
                ),
                // Real Native Text-to-Speech (Read Aloud) Button
                IconButton(
                  tooltip: _isSpeaking ? 'Stop Read Aloud' : 'Read Aloud (TTS)',
                  icon: Icon(
                    _isSpeaking
                        ? Icons.stop_circle_outlined
                        : Icons.volume_up_outlined,
                    size: 19,
                    color: _isSpeaking
                        ? Theme.of(context).colorScheme.primary
                        : muted,
                  ),
                  onPressed: () => _toggleReadAloud(novel, currentEntry),
                ),
                IconButton(
                  tooltip: 'Book Covers & Export (.PDF / .EPUB / .HTML)',
                  icon: Icon(Icons.download_rounded, size: 18, color: muted),
                  onPressed: () =>
                      BookPublishSheet.show(context, widget.appState, novel: novel),
                ),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(36, 28),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    side: BorderSide(color: border),
                  ),
                  onPressed: () => setState(() => _showAa = !_showAa),
                  child: Text(
                    'Aa',
                    style: TextStyle(
                        color: fg, fontWeight: FontWeight.w700, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),

          // Collapsible Typography Bar
          if (_showAa)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: border)),
              ),
              child: Column(
                children: [
                  Row(
                    children: _EpubPaper.values.map((p) {
                      final active = p == _paper;
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => setState(() => _paper = p),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 7),
                              decoration: BoxDecoration(
                                color: Color(p.bg),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: active
                                      ? Theme.of(context).colorScheme.primary
                                      : Color(p.border),
                                  width: active ? 2 : 1,
                                ),
                              ),
                              child: Text(
                                p.label,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(p.text),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      IconButton(
                        icon: Icon(Icons.text_decrease_rounded, size: 18, color: fg),
                        onPressed: () => setState(
                            () => _fontSize = (_fontSize - 1).clamp(14, 26)),
                      ),
                      Text(
                        '${_fontSize.round()}',
                        style: TextStyle(color: fg, fontWeight: FontWeight.w700),
                      ),
                      IconButton(
                        icon: Icon(Icons.text_increase_rounded, size: 18, color: fg),
                        onPressed: () => setState(
                            () => _fontSize = (_fontSize + 1).clamp(14, 26)),
                      ),
                      const Spacer(),
                      ChoiceChip(
                        label: const Text('Serif', style: TextStyle(fontSize: 11.5)),
                        selected: _serif,
                        onSelected: (_) => setState(() => _serif = true),
                      ),
                      const SizedBox(width: 6),
                      ChoiceChip(
                        label: const Text('Sans', style: TextStyle(fontSize: 11.5)),
                        selected: !_serif,
                        onSelected: (_) => setState(() => _serif = false),
                      ),
                      IconButton(
                        tooltip: 'Toggle Justified Alignment',
                        icon: Icon(
                          _justify
                              ? Icons.format_align_justify_rounded
                              : Icons.format_align_left_rounded,
                          size: 18,
                          color: fg,
                        ),
                        onPressed: () => setState(() => _justify = !_justify),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(Icons.volume_up_outlined, size: 16, color: muted),
                      const SizedBox(width: 6),
                      for (final sp in const [
                        ('0.8×', 0.38),
                        ('1.0×', 0.48),
                        ('1.25×', 0.60),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 5),
                          child: ChoiceChip(
                            label: Text(sp.$1, style: const TextStyle(fontSize: 10.5)),
                            selected: (_ttsRate - sp.$2).abs() < 0.03,
                            onSelected: (_) => setState(() => _ttsRate = sp.$2),
                          ),
                        ),
                      const Spacer(),
                      DropdownButton<String>(
                        value: _ttsLang,
                        underline: const SizedBox.shrink(),
                        isDense: true,
                        style: TextStyle(fontSize: 11.5, color: fg),
                        dropdownColor: bg,
                        items: const [
                          DropdownMenuItem(value: 'auto', child: Text('Auto')),
                          DropdownMenuItem(value: 'en-US', child: Text('English')),
                          DropdownMenuItem(value: 'hi-IN', child: Text('हिन्दी')),
                          DropdownMenuItem(value: 'bn-IN', child: Text('বাংলা')),
                          DropdownMenuItem(value: 'or-IN', child: Text('ଓଡ଼ିଆ')),
                          DropdownMenuItem(value: 'ar-SA', child: Text('العربية')),
                          DropdownMenuItem(value: 'ja-JP', child: Text('日本語')),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _ttsLang = v);
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),

          // Swipe-to-Flip Interactive PageView
          Expanded(
            child: PageView.builder(
              controller: _pageController,
              itemCount: entries.length,
              onPageChanged: (newIdx) {
                HapticFeedback.selectionClick();
                _stopSpeech();
                setState(() => _pageIndex = newIdx);
                final node = entries[newIdx].node;
                if (node != null) {
                  final audio = widget.appState.audio;
                  if (node.moodTrackId != null) {
                    final allTracks = audio.combinedQueue(widget.appState.prefs.soundtracks);
                    for (final tr in allTracks) {
                      if (tr.id == node.moodTrackId && audio.currentTrack?.id != tr.id) {
                        audio.playTrack(tr);
                        break;
                      }
                    }
                  }
                  if (node.moodAmbient != audio.ambientMode &&
                      (node.moodTrackId != null || node.moodAmbient != 'off')) {
                    audio.setAmbientMode(node.moodAmbient);
                  }
                }
              },
              itemBuilder: (context, i) {
                final entry = entries[i];
                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 660),
                    child: entry.isFrontCover
                        ? _buildFrontCoverPage(context, novel, fg, muted, border)
                        : entry.isBackCover
                            ? _buildBackCoverPage(context, novel, fg, muted, border)
                            : ListView(
                                padding: const EdgeInsets.fromLTRB(24, 28, 24, 42),
                                children: [
                                  Text(
                                    novel.labelForType(entry.node!.type).toUpperCase(),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      letterSpacing: 2.2,
                                      color: muted,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    entry.node!.title,
                                    textAlign: TextAlign.center,
                                    style: AppTheme.styledNodeTitle(
                                      fontPreset: entry.node!.titleFontPreset == 'system'
                                          ? (_serif ? 'serif' : 'sans')
                                          : entry.node!.titleFontPreset,
                                      italic: entry.node!.titleItalic,
                                      bold: entry.node!.titleBold,
                                      fontSize: 24,
                                      color: fg,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    '— ✦ —',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                        fontSize: 13, letterSpacing: 4, color: muted),
                                  ),
                                  const SizedBox(height: 22),
                                  ..._buildIllustratedContent(
                                    context,
                                    entry.node!,
                                    fg,
                                    muted,
                                    border,
                                  ),
                                ],
                              ),
                  ),
                );
              },
            ),
          ),

          // Footer & Progress Bar
          Container(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: border)),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: border),
                        minimumSize: const Size(64, 32),
                      ),
                      onPressed: idx > 0 ? () => _goToPage(idx - 1) : null,
                      child: Text('‹ Prev', style: TextStyle(fontSize: 12, color: fg)),
                    ),
                    Expanded(
                      child: Text(
                        _isSpeaking
                            ? 'Speaking · ${idx + 1} / ${entries.length}'
                            : '${idx + 1} / ${entries.length} · Swipe to flip',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 11.5, color: muted),
                      ),
                    ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: border),
                        minimumSize: const Size(64, 32),
                      ),
                      onPressed:
                          idx < entries.length - 1 ? () => _goToPage(idx + 1) : null,
                      child: Text('Next ›', style: TextStyle(fontSize: 12, color: fg)),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 3,
                    backgroundColor: border,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFrontCoverPage(
    BuildContext context,
    NovelProject novel,
    Color fg,
    Color muted,
    Color border,
  ) {
    final frontPath = novel.frontCoverPath;
    final hasFront = frontPath != null && File(frontPath).existsSync();
    return ListView(
      padding: const EdgeInsets.fromLTRB(26, 28, 26, 40),
      children: [
        if (hasFront) ...[
          GestureDetector(
            onTap: () => _openImageLightbox(context, frontPath, novel.title),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 420),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.file(
                    File(frontPath),
                    fit: BoxFit.contain,
                    cacheWidth: 960,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 22),
        ] else ...[
          const SizedBox(height: 44),
          Center(child: Container(width: 56, height: 2, color: border)),
          const SizedBox(height: 28),
        ],
        Text(
          novel.genre.toUpperCase(),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 10.5, letterSpacing: 2.4, color: muted),
        ),
        const SizedBox(height: 10),
        Text(
          novel.title,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 30,
            fontWeight: FontWeight.w800,
            color: fg,
            height: 1.2,
            fontFamilyFallback:
                AppTheme.fontFallbacksForPreset(_serif ? 'serif' : 'sans'),
          ),
        ),
        if (novel.author.trim().isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            'by ${novel.author.trim()}',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, color: muted),
          ),
        ],
        const SizedBox(height: 26),
        Center(
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(side: BorderSide(color: border)),
            onPressed: () => BookPublishSheet.show(
              context,
              widget.appState,
              novel: novel,
              initialTab: 0,
            ),
            icon: Icon(Icons.image_outlined, size: 16, color: muted),
            label: Text(
              hasFront ? 'Edit Front / Back Cover' : 'Add Front & Back Cover',
              style: TextStyle(fontSize: 12, color: muted),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBackCoverPage(
    BuildContext context,
    NovelProject novel,
    Color fg,
    Color muted,
    Color border,
  ) {
    final backPath = novel.backCoverPath;
    final hasBack = backPath != null && File(backPath).existsSync();
    final blurb = novel.backCoverBlurb.trim().isNotEmpty
        ? novel.backCoverBlurb.trim()
        : novel.synopsis.trim();
    return ListView(
      padding: const EdgeInsets.fromLTRB(26, 28, 26, 40),
      children: [
        if (hasBack) ...[
          GestureDetector(
            onTap: () => _openImageLightbox(context, backPath, 'Back Cover'),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 360),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.file(
                    File(backPath),
                    fit: BoxFit.contain,
                    cacheWidth: 960,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 22),
        ] else
          const SizedBox(height: 48),
        Text(
          'ABOUT THE BOOK',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 10.5, letterSpacing: 2.2, color: muted),
        ),
        const SizedBox(height: 14),
        if (blurb.isNotEmpty)
          Text(
            blurb,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15.5,
              height: 1.8,
              color: fg,
              fontFamilyFallback:
                  AppTheme.fontFallbacksForPreset(_serif ? 'serif' : 'sans'),
            ),
          ),
        const SizedBox(height: 36),
        Text(
          'Crafted with NovelCraft™',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11, color: muted),
        ),
      ],
    );
  }
}
