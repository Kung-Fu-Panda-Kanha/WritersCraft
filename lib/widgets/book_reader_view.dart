import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/studio_tts_service.dart';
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
  static final Map<String, int> _savedPageByNovel = {};
  late final PageController _pageController;
  int _pageIndex = 0;
  bool _liveReadActive = false;
  bool _autoTurnPages = true;
  bool _isAutoAdvancing = false;
  bool _useAppTheme = true;
  bool _immersiveChrome = false;
  _EpubPaper _paper = _EpubPaper.cream;
  double _fontSize = 17.5;
  double _lineHeight = 1.85;
  String _bookFontPreset = 'editorial';
  bool _dropCap = true;
  bool _indentParagraphs = false;
  bool _justify = true;
  bool _showAa = false;
  final Map<String, TextSpan> _spanCache = {};
  double _ttsRate = 0.48;
  String _ttsLang = 'auto';
  int? _sleepTimerMinutes; // null=off, 15, 30, -1=end of page
  Timer? _sleepTimer;
  bool _exportingAudio = false;

  @override
  void initState() {
    super.initState();
    final nid = widget.appState.activeNovel?.id;
    _pageIndex = nid != null ? (_savedPageByNovel[nid] ?? 0) : 0;
    _pageController = PageController(initialPage: _pageIndex);
    // Pre-warm Kokoro offline worker Isolate in the background so tapping Play
    // starts with zero ONNX model-load latency.
    unawaited(widget.appState.tts.kokoro.warmUp());
  }

  @override
  void dispose() {
    _sleepTimer?.cancel();
    if (_liveReadActive) {
      widget.appState.tts.stop();
    }
    _pageController.dispose();
    super.dispose();
  }

  void _cycleSleepTimer() {
    _sleepTimer?.cancel();
    int? next;
    if (_sleepTimerMinutes == null) {
      next = 15;
    } else if (_sleepTimerMinutes == 15) {
      next = 30;
    } else if (_sleepTimerMinutes == 30) {
      next = -1;
    } else {
      next = null;
    }
    setState(() => _sleepTimerMinutes = next);
    if (next != null && next > 0) {
      _sleepTimer = Timer(Duration(minutes: next), () {
        if (mounted && _liveReadActive) {
          _stopSpeech();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Sleep timer ended — paused reading.')),
          );
        }
      });
    }
  }

  void _cycleQuickSpeed() {
    const presets = [0.40, 0.48, 0.56, 0.64];
    int idx = 0;
    for (int i = 0; i < presets.length; i++) {
      if ((_ttsRate - presets[i]).abs() < 0.04) {
        idx = (i + 1) % presets.length;
        break;
      }
    }
    setState(() => _ttsRate = presets[idx]);
    widget.appState.tts.setBaseRateOffset(_ttsRate - 0.48);
  }

  String _speedDisplayLabel() {
    if (_ttsRate <= 0.42) return '0.85x';
    if (_ttsRate <= 0.51) return '1.0x';
    if (_ttsRate <= 0.59) return '1.15x';
    return '1.3x';
  }

  Future<void> _exportCurrentPageAudiobook(
    NovelProject novel,
    _BookPageEntry entry,
  ) async {
    if (_exportingAudio) return;
    final speakText = _extractPageSpeechText(novel, entry);
    if (speakText.isEmpty) return;
    setState(() => _exportingAudio = true);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Exporting chapter audiobook (.wav)...'),
          duration: Duration(seconds: 3),
        ),
      );
    }
    try {
      final path = await widget.appState.tts.exportChapterAudiobook(
        text: speakText,
        novel: novel,
        node: entry.node,
        apiKey: widget.appState.prefs.geminiApiKey,
        preferredModel: widget.appState.prefs.preferredAiModel,
        narratorKokoroSid: widget.appState.prefs.narratorKokoroSid,
        appVoiceEngine: widget.appState.prefs.appVoiceEngine,
        aiSpeakerDetectionEnabled: widget.appState.prefs.aiSpeakerDetectionEnabled,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            path != null
                ? 'Audiobook saved: $path'
                : 'Download Kokoro pack or set a Google Cloud TTS key first.',
          ),
          duration: const Duration(seconds: 5),
        ),
      );
    } finally {
      if (mounted) setState(() => _exportingAudio = false);
    }
  }

  Future<void> _stopSpeech() async {
    _sleepTimer?.cancel();
    _liveReadActive = false;
    _isAutoAdvancing = false;
    await widget.appState.tts.stop();
    if (mounted) setState(() {});
  }

  String _extractPageSpeechText(NovelProject novel, _BookPageEntry entry) {
    if (entry.isFrontCover) {
      return '${novel.title}${novel.author.isNotEmpty ? ', by ${novel.author}' : ''}.';
    }
    if (entry.isBackCover) {
      return novel.backCoverBlurb.trim().isNotEmpty
          ? novel.backCoverBlurb.trim()
          : novel.synopsis.trim();
    }
    final raw = (entry.node?.plainText ?? '')
        .replaceAll(inlineImageTokenRegex, ' ')
        .trim();
    if (raw.isEmpty) return '';
    return '${entry.node?.title ?? ''}.\n$raw'.trim();
  }

  Future<void> _startLiveReadForPage(
    NovelProject novel,
    List<_BookPageEntry> entries,
    int pageIdx,
  ) async {
    if (pageIdx < 0 || pageIdx >= entries.length) {
      await _stopSpeech();
      return;
    }
    final entry = entries[pageIdx];
    final speakText = _extractPageSpeechText(novel, entry);
    if (speakText.isEmpty) {
      if (_autoTurnPages && pageIdx + 1 < entries.length) {
        _advanceToNextPageLive(novel, entries, pageIdx + 1);
      } else {
        await _stopSpeech();
      }
      return;
    }

    final tts = widget.appState.tts;
    tts.setBaseRateOffset(_ttsRate - 0.48);
    _liveReadActive = true;
    if (mounted) setState(() {});

    await tts.playLivePageStream(
      text: speakText,
      apiKey: widget.appState.prefs.geminiApiKey,
      novel: novel,
      node: entry.node,
      preferredModel: widget.appState.prefs.preferredAiModel,
      languageCode: _ttsLang == 'auto' ? null : _ttsLang,
      narratorKokoroSid: widget.appState.prefs.narratorKokoroSid,
      appVoiceEngine: widget.appState.prefs.appVoiceEngine,
      aiSpeakerDetectionEnabled: widget.appState.prefs.aiSpeakerDetectionEnabled,
      onPageFinished: () {
        if (!mounted || !_liveReadActive) return;
        if (_sleepTimerMinutes == -1) {
          setState(() {
            _liveReadActive = false;
            _sleepTimerMinutes = null;
          });
          return;
        }
        if (_autoTurnPages && pageIdx + 1 < entries.length) {
          _advanceToNextPageLive(novel, entries, pageIdx + 1);
        } else {
          setState(() => _liveReadActive = false);
        }
      },
    );
  }

  void _advanceToNextPageLive(
    NovelProject novel,
    List<_BookPageEntry> entries,
    int nextIdx,
  ) {
    if (!mounted || !_liveReadActive || nextIdx >= entries.length) return;
    _isAutoAdvancing = true;
    _pageController.animateToPage(
      nextIdx,
      duration: const Duration(milliseconds: 340),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _toggleReadAloud(
    NovelProject novel,
    List<_BookPageEntry> entries,
    int pageIdx,
  ) async {
    HapticFeedback.selectionClick();
    if (Platform.isLinux && !widget.appState.tts.kokoro.isInstalled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Download the Kokoro Offline Voice Pack in Studio Settings to use Voice Read on Linux.'),
        ),
      );
      return;
    }
    final st = widget.appState.tts.stateNotifier.value;
    if (_liveReadActive || st.isPlaying || st.isPreparing) {
      await _stopSpeech();
      return;
    }
    await _startLiveReadForPage(novel, entries, pageIdx);
  }

  void _goToPage(int target) {
    HapticFeedback.selectionClick();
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
    final brightness = fg.computeLuminance() > 0.5 ? Brightness.dark : Brightness.light;
    final textStyle = TextStyle(
      fontSize: _fontSize,
      height: _lineHeight,
      color: fg,
      fontFamily: AppTheme.primaryFontFamilyForPreset(_bookFontPreset),
      fontFamilyFallback: AppTheme.fontFallbacksForPreset(_bookFontPreset),
    );
    bool appliedDropCap = false;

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
          _buildProseWidget(
            chunk: chunk,
            chunkOffset: lastEnd + leadTrim,
            page: page,
            baseStyle: textStyle,
            brightness: brightness,
            useDropCap: _dropCap && !appliedDropCap,
          ),
        );
        appliedDropCap = true;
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
        _buildProseWidget(
          chunk: tail,
          chunkOffset: lastEnd + tailLeadTrim,
          page: page,
          baseStyle: textStyle,
          brightness: brightness,
          useDropCap: _dropCap && !appliedDropCap,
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

  Widget _buildProseWidget({
    required String chunk,
    required int chunkOffset,
    required StoryNode page,
    required TextStyle baseStyle,
    required Brightness brightness,
    required bool useDropCap,
  }) {
    final accent = AppTheme.adaptiveInkColor(page.accentColorValue, brightness);
    final startsWithHeading = chunk.startsWith('#') ||
        page.spans.any((s) =>
            s.headingLevel > 0 &&
            s.start <= chunkOffset &&
            s.end > chunkOffset);
    final canDropCap = useDropCap &&
        !startsWithHeading &&
        chunk.length > 40 &&
        RegExp(r'^[A-Za-z]').hasMatch(chunk);

    if (canDropCap) {
      final firstChar = chunk.substring(0, 1);
      final rest = chunk.substring(1);
      final cacheKey =
        '${page.id}:${page.updatedAt.millisecondsSinceEpoch}:$chunkOffset:${chunk.length}:$_fontSize:$_lineHeight:$_bookFontPreset:$_dropCap:$_indentParagraphs:${baseStyle.color?.value}:${accent.value}';
      if (_spanCache.length > 90) _spanCache.clear();
      final builtSpan = _spanCache.putIfAbsent(cacheKey, () {
        final restSpan = MarkdownRichTextConverter.buildRichTextSpan(
          chunk: rest,
          chunkOffsetInPage: chunkOffset + 1,
          pageSpans: page.spans,
          baseStyle: baseStyle,
          accentColor: accent,
          brightness: brightness,
          indentParagraphs: _indentParagraphs,
        );
        return TextSpan(
          children: [
            TextSpan(
              text: firstChar,
              style: baseStyle.copyWith(
                fontSize: (_fontSize * 2.35).clamp(32.0, 52.0),
                fontWeight: FontWeight.w700,
                height: 0.95,
                color: accent,
              ),
            ),
            restSpan,
          ],
        );
      });
      return Text.rich(
        builtSpan,
        textAlign: _justify ? TextAlign.justify : TextAlign.left,
      );
    }

    final cacheKey =
        '${page.id}:${page.updatedAt.millisecondsSinceEpoch}:$chunkOffset:${chunk.length}:$_fontSize:$_lineHeight:$_bookFontPreset:false:$_indentParagraphs:${baseStyle.color?.value}:${accent.value}';
    if (_spanCache.length > 90) _spanCache.clear();
    final builtSpan = _spanCache.putIfAbsent(
      cacheKey,
      () => MarkdownRichTextConverter.buildRichTextSpan(
        chunk: chunk,
        chunkOffsetInPage: chunkOffset,
        pageSpans: page.spans,
        baseStyle: baseStyle,
        accentColor: accent,
        brightness: brightness,
        indentParagraphs: _indentParagraphs,
      ),
    );
    if (!_liveReadActive) {
      return Text.rich(
        builtSpan,
        textAlign: _justify ? TextAlign.justify : TextAlign.left,
      );
    }
    return ValueListenableBuilder<TtsPlaybackState>(
      valueListenable: widget.appState.tts.stateNotifier,
      builder: (_, ttsState, __) {
        final snip = ttsState.isPlaying ? ttsState.currentSnippet.trim() : '';
        if (snip.length >= 6) {
          final probe = snip.length > 42 ? snip.substring(0, 42) : snip;
          final idx = chunk.toLowerCase().indexOf(probe.toLowerCase());
          if (idx >= 0) {
            final end = (idx + snip.length).clamp(idx, chunk.length);
            return Text.rich(
              TextSpan(
                style: baseStyle,
                children: [
                  if (idx > 0) TextSpan(text: chunk.substring(0, idx)),
                  TextSpan(
                    text: chunk.substring(idx, end),
                    style: baseStyle.copyWith(
                      backgroundColor: accent.withOpacity(0.20),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (end < chunk.length) TextSpan(text: chunk.substring(end)),
                ],
              ),
              textAlign: _justify ? TextAlign.justify : TextAlign.left,
            );
          }
        }
        return Text.rich(
          builtSpan,
          textAlign: _justify ? TextAlign.justify : TextAlign.left,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final novel = widget.appState.activeNovel;
    if (novel == null) return const SizedBox.shrink();

    final entries = _buildBookSequence(novel);
    final idx = _pageIndex.clamp(0, entries.length - 1);
    final currentEntry = entries[idx];
    final progress = (idx + 1) / entries.length;

    final appTheme = Theme.of(context);
    final appCs = appTheme.colorScheme;
    final appBg = Color(
      widget.appState.prefs.customBgColorValue ??
          widget.appState.prefs.themePreset.bgHex,
    );
    final bg = _useAppTheme ? appBg : Color(_paper.bg);
    final fg = _useAppTheme ? appCs.onSurface : Color(_paper.text);
    final muted = _useAppTheme
        ? appCs.onSurface.withOpacity(0.56)
        : Color(_paper.muted);
    final border = _useAppTheme ? appTheme.dividerColor : Color(_paper.border);
    final isDarkPaper = bg.computeLuminance() < 0.35;
    final pageWords = currentEntry.node?.ownWordCount ?? 0;
    final readMins = pageWords <= 0 ? 0 : (pageWords / 220).ceil();

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      color: bg,
      child: SafeArea(
        top: true,
        bottom: false,
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Running Book Header (glides away in immersive reading mode)
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            child: _immersiveChrome
                ? const SizedBox.shrink()
                : Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: border.withOpacity(0.7))),
                    ),
                    child: Row(
                      children: [
                        TextButton.icon(
                          onPressed: () => _openTocSheet(context, entries, idx),
                          icon: Icon(Icons.menu_book_rounded, size: 15, color: muted),
                          label: Text('Pages', style: TextStyle(fontSize: 12, color: muted)),
                        ),
                        Expanded(
                          child: Text(
                            novel.title.toUpperCase(),
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10,
                              letterSpacing: 1.8,
                              fontWeight: FontWeight.w600,
                              color: muted,
                            ),
                          ),
                        ),
                        ValueListenableBuilder<TtsPlaybackState>(
                          valueListenable: widget.appState.tts.stateNotifier,
                          builder: (_, ttsState, __) {
                            final active = _liveReadActive ||
                                ttsState.isPlaying ||
                                ttsState.isPreparing;
                            return IconButton(
                              tooltip: active
                                  ? 'Stop Live Voice AI'
                                  : 'Live Voice AI (Auto Emotion & Cast)',
                              icon: Icon(
                                active
                                    ? Icons.stop_circle_rounded
                                    : Icons.record_voice_over_rounded,
                                size: 18,
                                color: active ? appCs.primary : muted,
                              ),
                              onPressed: () =>
                                  _toggleReadAloud(novel, entries, idx),
                            );
                          },
                        ),
                        IconButton(
                          tooltip: 'Book Covers & Export (.PDF / .EPUB / .HTML)',
                          icon: Icon(Icons.download_rounded, size: 17, color: muted),
                          onPressed: () =>
                              BookPublishSheet.show(context, widget.appState, novel: novel),
                        ),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(34, 28),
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
          ),

          // Collapsible Typography Bar
          if (_showAa && !_immersiveChrome)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: border)),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2.5),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => setState(() => _useAppTheme = true),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 7),
                              decoration: BoxDecoration(
                                color: appBg,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: _useAppTheme
                                      ? appCs.primary
                                      : appTheme.dividerColor,
                                  width: _useAppTheme ? 2 : 1,
                                ),
                              ),
                              child: Text(
                                'Theme',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: appCs.onSurface,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      ..._EpubPaper.values.map((p) {
                        final active = !_useAppTheme && p == _paper;
                        return Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2.5),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () => setState(() {
                                _useAppTheme = false;
                                _paper = p;
                              }),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 7),
                                decoration: BoxDecoration(
                                  color: Color(p.bg),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: active ? appCs.primary : Color(p.border),
                                    width: active ? 2 : 1,
                                  ),
                                ),
                                child: Text(
                                  p.label,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: Color(p.text),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                    ],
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
                      for (final lh in const [('1.5×', 1.55), ('1.8×', 1.85), ('2.1×', 2.15)])
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: ChoiceChip(
                            label: Text(lh.$1, style: const TextStyle(fontSize: 10.5)),
                            selected: (_lineHeight - lh.$2).abs() < 0.05,
                            onSelected: (_) => setState(() => _lineHeight = lh.$2),
                          ),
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
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final fp in const [
                          ('editorial', 'Editorial'),
                          ('garamond', 'Classic'),
                          ('serif', 'Serif'),
                          ('sans', 'Sans'),
                          ('mono', 'Mono'),
                        ])
                          Padding(
                            padding: const EdgeInsets.only(right: 5),
                            child: ChoiceChip(
                              label: Text(fp.$2, style: const TextStyle(fontSize: 11)),
                              selected: _bookFontPreset == fp.$1,
                              onSelected: (_) =>
                                  setState(() => _bookFontPreset = fp.$1),
                            ),
                          ),
                        const SizedBox(width: 4),
                        FilterChip(
                          label: const Text('Drop Cap', style: TextStyle(fontSize: 10.5)),
                          selected: _dropCap,
                          onSelected: (v) => setState(() => _dropCap = v),
                        ),
                        const SizedBox(width: 5),
                        FilterChip(
                          label: const Text('Indent', style: TextStyle(fontSize: 10.5)),
                          selected: _indentParagraphs,
                          onSelected: (v) => setState(() => _indentParagraphs = v),
                        ),
                      ],
                    ),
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
                            onSelected: (_) {
                              setState(() => _ttsRate = sp.$2);
                              widget.appState.tts.setBaseRateOffset(sp.$2 - 0.48);
                            },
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

          // Live Contextual Voice AI Bar (auto-appears during live voice read; zero setup needed)
          ValueListenableBuilder<TtsPlaybackState>(
            valueListenable: widget.appState.tts.stateNotifier,
            builder: (_, ttsState, __) {
              if (!_liveReadActive && !ttsState.isPlaying && !ttsState.isPreparing) {
                return const SizedBox.shrink();
              }
              final emoColor = Color(ttsState.currentEmotion.colorHex);
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                decoration: BoxDecoration(
                  color: bg,
                  border: Border(bottom: BorderSide(color: border.withOpacity(0.6), width: 0.7)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: emoColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          ttsState.isPreparing
                              ? 'LIVE AI · ANALYZING'
                              : ttsState.currentSpeaker,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: fg,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: emoColor.withOpacity(0.11),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              '${ttsState.currentEmotion.label} · ${ttsState.currentVoiceBadge}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: emoColor,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: _cycleQuickSpeed,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: appCs.primary.withOpacity(0.10),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              _speedDisplayLabel(),
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: appCs.primary,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: _cycleSleepTimer,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: (_sleepTimerMinutes != null ? const Color(0xFFF59E0B) : muted).withOpacity(0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              _sleepTimerMinutes == null
                                  ? 'Sleep'
                                  : (_sleepTimerMinutes == -1 ? '1 Pg' : '${_sleepTimerMinutes}m'),
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: _sleepTimerMinutes != null ? const Color(0xFFF59E0B) : muted,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () =>
                              setState(() => _autoTurnPages = !_autoTurnPages),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 2),
                            child: Text(
                              _autoTurnPages ? 'Auto ↻' : '1 Page',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: _autoTurnPages ? appCs.primary : muted,
                              ),
                            ),
                          ),
                        ),
                        InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: _exportingAudio
                              ? null
                              : () => _exportCurrentPageAudiobook(novel, currentEntry),
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Icon(
                              _exportingAudio
                                  ? Icons.hourglass_top_rounded
                                  : Icons.download_for_offline_outlined,
                              size: 16,
                              color: appCs.primary,
                            ),
                          ),
                        ),
                        InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => widget.appState.tts.skipToNext(),
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Icon(Icons.skip_next_rounded,
                                size: 17, color: fg),
                          ),
                        ),
                        InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: _stopSpeech,
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Icon(Icons.stop_rounded,
                                size: 17, color: emoColor),
                          ),
                        ),
                      ],
                    ),
                    if (ttsState.currentSnippet.isNotEmpty ||
                        (ttsState.statusMessage ?? '').isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        ttsState.isPreparing
                            ? (ttsState.statusMessage ??
                                'Analyzing page words & emotional context...')
                            : ttsState.currentSnippet,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontStyle: FontStyle.italic,
                          color: muted,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),

          // Swipe-to-Flip Interactive Book PageView with subtle spine shadow & tap-to-immerse
          Expanded(
            child: Stack(
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTapUp: (details) {
                    final w = MediaQuery.of(context).size.width;
                    final dx = details.globalPosition.dx;
                    if (dx < w * 0.24 && idx > 0) {
                      _goToPage(idx - 1);
                    } else if (dx > w * 0.76 && idx < entries.length - 1) {
                      _goToPage(idx + 1);
                    } else {
                      setState(() {
                        _immersiveChrome = !_immersiveChrome;
                        if (_immersiveChrome) _showAa = false;
                      });
                    }
                  },
                  child: PageView.builder(
                    controller: _pageController,
                    itemCount: entries.length,
                    onPageChanged: (newIdx) {
                      HapticFeedback.selectionClick();
                      final keepLiveReading = _liveReadActive || _isAutoAdvancing;
                      _isAutoAdvancing = false;
                      _savedPageByNovel[novel.id] = newIdx;
                      setState(() => _pageIndex = newIdx);
                      if (keepLiveReading) {
                        _startLiveReadForPage(novel, entries, newIdx);
                      }
                      final node = entries[newIdx].node;
                      if (node != null) {
                        final audio = widget.appState.audio;
                        if (node.moodTrackId != null) {
                          final allTracks =
                              audio.combinedQueue(widget.appState.prefs.soundtracks);
                          for (final tr in allTracks) {
                            if (tr.id == node.moodTrackId &&
                                audio.currentTrack?.id != tr.id) {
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
                      return RepaintBoundary(
                        child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 640),
                          child: entry.isFrontCover
                              ? _buildFrontCoverPage(context, novel, fg, muted, border)
                              : entry.isBackCover
                                  ? _buildBackCoverPage(context, novel, fg, muted, border)
                                  : ListView(
                                      padding:
                                          const EdgeInsets.fromLTRB(28, 30, 28, 56),
                                      children: [
                                        Text(
                                          novel.labelForType(entry.node!.type).toUpperCase(),
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: 10,
                                            letterSpacing: 2.4,
                                            fontWeight: FontWeight.w600,
                                            color: muted,
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                        Text(
                                          entry.node!.title,
                                          textAlign: TextAlign.center,
                                          style: AppTheme.styledNodeTitle(
                                            fontPreset: entry.node!.titleFontPreset == 'system'
                                                ? _bookFontPreset
                                                : entry.node!.titleFontPreset,
                                            italic: entry.node!.titleItalic,
                                            bold: entry.node!.titleBold,
                                            fontSize: 25,
                                            color: fg,
                                          ),
                                        ),
                                        const SizedBox(height: 12),
                                        Text(
                                          '— ✦ —',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                              fontSize: 12,
                                              letterSpacing: 4,
                                              color: muted.withOpacity(0.75)),
                                        ),
                                        const SizedBox(height: 24),
                                        ..._buildIllustratedContent(
                                          context,
                                          entry.node!,
                                          fg,
                                          muted,
                                          border,
                                        ),
                                        const SizedBox(height: 36),
                                        Text(
                                          '— ${i + 1} —',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: 11,
                                            letterSpacing: 1.4,
                                            color: muted.withOpacity(0.55),
                                          ),
                                        ),
                                      ],
                                    ),
                        ),
                        ),
                      );
                    },
                  ),
                ),
                // Subtle left-edge book spine shadow for printed-page depth
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: 14,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.black.withOpacity(isDarkPaper ? 0.28 : 0.06),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Quiet Book Folio (when immersed) or Full Footer & Progress Bar
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            child: _immersiveChrome
                ? GestureDetector(
                    onTap: () => setState(() => _immersiveChrome = false),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                      child: Row(
                        children: [
                          Text(
                            '${idx + 1} / ${entries.length}',
                            style: TextStyle(
                              fontSize: 11,
                              color: muted.withOpacity(0.7),
                            ),
                          ),
                          if (readMins > 0) ...[
                            Text(
                              ' · $readMins min',
                              style: TextStyle(
                                fontSize: 11,
                                color: muted.withOpacity(0.55),
                              ),
                            ),
                          ],
                          const Spacer(),
                          Text(
                            'Tap page for controls',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: muted.withOpacity(0.5),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : Container(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
                    decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: border.withOpacity(0.7))),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                side: BorderSide(color: border),
                                minimumSize: const Size(62, 30),
                              ),
                              onPressed: idx > 0 ? () => _goToPage(idx - 1) : null,
                              child: Text('‹ Prev',
                                  style: TextStyle(fontSize: 12, color: fg)),
                            ),
                            Expanded(
                              child: Text(
                                _liveReadActive
                                    ? 'Live Voice AI · ${idx + 1} / ${entries.length}'
                                    : readMins > 0
                                        ? '${idx + 1} / ${entries.length} · $readMins min'
                                        : '${idx + 1} / ${entries.length} · Tap to immerse',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 11.5, color: muted),
                              ),
                            ),
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                side: BorderSide(color: border),
                                minimumSize: const Size(62, 30),
                              ),
                              onPressed: idx < entries.length - 1
                                  ? () => _goToPage(idx + 1)
                                  : null,
                              child: Text('Next ›',
                                  style: TextStyle(fontSize: 12, color: fg)),
                            ),
                          ],
                        ),
                        if (entries.length > 1)
                          SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              trackHeight: 2.5,
                              thumbShape:
                                  const RoundSliderThumbShape(enabledThumbRadius: 6),
                              overlayShape:
                                  const RoundSliderOverlayShape(overlayRadius: 12),
                            ),
                            child: Slider(
                              value: idx.toDouble(),
                              min: 0,
                              max: (entries.length - 1).toDouble(),
                              onChanged: (v) {
                                final target = v.round();
                                if (target != _pageIndex) {
                                  _pageController.jumpToPage(target);
                                }
                              },
                            ),
                          )
                        else ...[
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: progress,
                              minHeight: 2.5,
                              backgroundColor: border.withOpacity(0.6),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
          ),
        ],
      ),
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
                AppTheme.fontFallbacksForPreset(_bookFontPreset),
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
                  AppTheme.fontFallbacksForPreset(_bookFontPreset),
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
