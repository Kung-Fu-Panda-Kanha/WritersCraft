import 'dart:async';
import 'dart:io';
import '../services/craft_ai_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/studio_tts_service.dart';
import 'beta_reader_sheet.dart';
import 'package:path_provider/path_provider.dart';
import '../editor/formatting_toolbar.dart';
import '../editor/rich_text_controller.dart';
import '../models/novel_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'hierarchy_sidebar.dart';
import 'page_style_sheet.dart';
import '../services/app_icon_service.dart';
import 'craft_ai_sheet.dart';
import 'quote_card_sheet.dart';

class UnitEditorView extends StatefulWidget {
  final AppState appState;

  const UnitEditorView({super.key, required this.appState});

  @override
  State<UnitEditorView> createState() => _UnitEditorViewState();
}

class _UnitEditorViewState extends State<UnitEditorView> {
  late final RichTextEditingController _bodyController;
  late final TextEditingController _titleController;
  late final ScrollController _editorScrollController;
  final ValueNotifier<bool> _hasSelection = ValueNotifier<bool>(false);
  String? _loadedNodeId;
  bool _showRhymeChecker = false;
  bool _showSubPages = true;
  bool _pinFormattingBar = false;
  bool _toolPillExpanded = false;
  bool _typewriterLock = false;
  bool _markdownPreviewMode = false;
  bool _aiMultiVoiceTts = true;
  bool _rewritingSelection = false;
  bool _liveAiEnabled = false;
  String? _lastAiUndoText;
  TextSelection? _lastAiUndoSelection;
  String? _lastAiRewrittenText;
  TextSelection? _lastAiRewrittenSelection;
  bool _showingOriginalDiff = false;
  String? _lastAiCommandLabel;
  bool _showEditorialLens = false;
  int _focusSecondsLeft = 25 * 60;
  bool _focusTimerRunning = false;
  Timer? _focusTimer;
  bool _loadingInlineAi = false;
  InlineAiSuggestion? _inlineSuggestion;
  Timer? _inlineAiTimer;
  Timer? _pillCollapseTimer;

  @override
  void initState() {
    super.initState();
    _bodyController = RichTextEditingController();
    _titleController = TextEditingController();
    _editorScrollController = ScrollController();
    _bodyController.addListener(_onBodyControllerChanged);
  }

  void _onBodyControllerChanged() {
    final sel = _bodyController.selection;
    final selected = sel.isValid &&
        !sel.isCollapsed &&
        (sel.end - sel.start).abs() >= 2;
    if (_hasSelection.value != selected) {
      _hasSelection.value = selected;
    }
  }

  @override
  void dispose() {
    _inlineAiTimer?.cancel();
    _pillCollapseTimer?.cancel();
    _focusTimer?.cancel();
    _bodyController.removeListener(_onBodyControllerChanged);
    widget.appState.tts.stop();
    _hasSelection.dispose();
    _editorScrollController.dispose();
    _bodyController.dispose();
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _toggleReadAloud(StoryNode node) async {
    final tts = widget.appState.tts;
    final st = tts.stateNotifier.value;
    if (st.isPlaying || st.isPreparing) {
      await tts.stop();
      return;
    }
    final sel = _bodyController.selection;
    String textToRead;
    if (sel.isValid && !sel.isCollapsed && sel.end <= _bodyController.text.length) {
      final start = sel.start < sel.end ? sel.start : sel.end;
      final end = sel.start < sel.end ? sel.end : sel.start;
      textToRead = _bodyController.text.substring(start, end).trim();
    } else {
      textToRead = _bodyController.text
          .replaceAll(inlineImageTokenRegex, '')
          .trim();
    }
    if (textToRead.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Write some text first to read aloud.')),
        );
      }
      return;
    }
    final novel = widget.appState.activeNovel;
    if (novel == null) return;
    await tts.playPassage(
      text: textToRead,
      apiKey: widget.appState.prefs.geminiApiKey,
      novel: novel,
      node: node,
      preferredModel: widget.appState.prefs.preferredAiModel,
      expressiveMultiVoice: _aiMultiVoiceTts,
      narratorKokoroSid: widget.appState.prefs.narratorKokoroSid,
    );
  }

  Future<void> _showTtsVoiceSettingsSheet(BuildContext context, StoryNode node) async {
    final tts = widget.appState.tts;
    await tts.loadVoices();
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final voices = tts.availableVoices;
          return Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'AI Voice & Emotion Studio',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Craft AI Multi-Voice & Emotion',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    'Casts distinct character voices & shifts pitch/pace for tense, sad, whisper & excited lines',
                    style: TextStyle(fontSize: 11.5),
                  ),
                  value: _aiMultiVoiceTts,
                  onChanged: (v) {
                    setState(() => _aiMultiVoiceTts = v);
                    setSheetState(() {});
                  },
                ),
                Row(
                  children: [
                    const Text('Pace', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                    Expanded(
                      child: Slider(
                        min: -0.15,
                        max: 0.15,
                        value: tts.baseRateOffset,
                        onChanged: (v) {
                          tts.setBaseRateOffset(v);
                          setSheetState(() {});
                        },
                      ),
                    ),
                    Text(
                      '${tts.baseRateOffset >= 0 ? '+' : ''}${(tts.baseRateOffset * 100).round()}%',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                  ],
                ),
                if (voices.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  const Text(
                    'Primary Narrator Voice',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 38,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: const Text('Auto', style: TextStyle(fontSize: 11.5)),
                            selected: tts.pinnedNarratorVoice == null,
                            onSelected: (_) {
                              tts.setPinnedNarratorVoice(null);
                              setSheetState(() {});
                            },
                          ),
                        ),
                        for (final v in voices.take(12))
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(v.label, style: const TextStyle(fontSize: 11.5)),
                              selected: tts.pinnedNarratorVoice == v.name,
                              onSelected: (_) {
                                tts.setPinnedNarratorVoice(v.name);
                                setSheetState(() {});
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _toggleReadAloud(node);
                  },
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Start Expressive Read Aloud'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _undoLastAiEdit(StoryNode node) {
    final prev = _lastAiUndoText;
    if (prev == null) return;
    _bodyController.value = TextEditingValue(
      text: prev,
      selection: _lastAiUndoSelection ?? TextSelection.collapsed(offset: prev.length),
    );
    _persistEditorChanges(node);
    setState(() {
      _lastAiUndoText = null;
      _lastAiUndoSelection = null;
      _lastAiRewrittenText = null;
      _lastAiRewrittenSelection = null;
      _showingOriginalDiff = false;
      _lastAiCommandLabel = null;
    });
  }

  void _toggleAiDiffPreview(StoryNode node) {
    if (_lastAiUndoText == null || _lastAiRewrittenText == null) return;
    HapticFeedback.selectionClick();
    final nextShowOriginal = !_showingOriginalDiff;
    final targetText = nextShowOriginal ? _lastAiUndoText! : _lastAiRewrittenText!;
    final targetSel = nextShowOriginal
        ? (_lastAiUndoSelection ?? TextSelection.collapsed(offset: targetText.length))
        : (_lastAiRewrittenSelection ?? TextSelection.collapsed(offset: targetText.length));
    _bodyController.value = TextEditingValue(text: targetText, selection: targetSel);
    _persistEditorChanges(node);
    setState(() => _showingOriginalDiff = nextShowOriginal);
  }

  Future<void> _showReferencePeek(
    BuildContext context,
    NovelProject novel,
    StoryNode currentNode,
  ) async {
    final cs = Theme.of(context).colorScheme;
    final allPages = <StoryNode>[];
    void collect(List<StoryNode> list) {
      for (final n in list) {
        if (n.id != currentNode.id) allPages.add(n);
        collect(n.children);
      }
    }
    collect(novel.nodes);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => DefaultTabController(
        length: 3,
        child: Container(
          height: MediaQuery.of(ctx).size.height * 0.56,
          decoration: BoxDecoration(
            color: Color(widget.appState.prefs.themePreset.cardHex).withOpacity(0.98),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(color: Theme.of(ctx).dividerColor),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: cs.onSurface.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 2),
                child: Row(
                  children: [
                    Icon(Icons.splitscreen_rounded, size: 17, color: cs.primary),
                    const SizedBox(width: 8),
                    const Text(
                      'Reference Peek',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 20),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              const TabBar(
                tabs: [
                  Tab(text: 'Lorebook'),
                  Tab(text: 'Notes'),
                  Tab(text: 'Pages'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    // Tab 1: Lorebook
                    novel.loreEntries.isEmpty
                        ? Center(
                            child: Text(
                              'No Lorebook entries yet. Try Auto-Lore in Craft AI!',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: cs.onSurface.withOpacity(0.55),
                              ),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(14),
                            itemCount: novel.loreEntries.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 8),
                            itemBuilder: (_, i) {
                              final l = novel.loreEntries[i];
                              return Container(
                                padding: const EdgeInsets.all(11),
                                decoration: BoxDecoration(
                                  color: cs.surfaceContainerHighest.withOpacity(0.22),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: Theme.of(ctx).dividerColor),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${l.name}${l.role.isNotEmpty ? " · ${l.role}" : ""}',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    if (l.traits.isNotEmpty) ...[
                                      const SizedBox(height: 3),
                                      Text(
                                        l.traits,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: cs.onSurface.withOpacity(0.76),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              );
                            },
                          ),
                    // Tab 2: Scene Notes & Synopsis
                    ListView(
                      padding: const EdgeInsets.all(14),
                      children: [
                        if (novel.synopsis.trim().isNotEmpty) ...[
                          Text(
                            'WORK SYNOPSIS',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                              color: cs.primary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(novel.synopsis.trim(),
                              style: const TextStyle(fontSize: 12.5, height: 1.45)),
                          const Divider(height: 22),
                        ],
                        Text(
                          'SCENE NOTES & CONTINUITY',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: cs.primary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          currentNode.notes.trim().isEmpty
                              ? 'No scene notes yet. Use Craft AI → Continuity to auto-summarize this chapter.'
                              : currentNode.notes.trim(),
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.45,
                            color: cs.onSurface.withOpacity(0.82),
                          ),
                        ),
                      ],
                    ),
                    // Tab 3: Other Pages Excerpts
                    allPages.isEmpty
                        ? Center(
                            child: Text(
                              'No other pages in this work yet.',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: cs.onSurface.withOpacity(0.55),
                              ),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(14),
                            itemCount: allPages.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 8),
                            itemBuilder: (_, i) {
                              final p = allPages[i];
                              final clean = p.plainText
                                  .replaceAll(inlineImageTokenRegex, '')
                                  .trim();
                              return Container(
                                padding: const EdgeInsets.all(11),
                                decoration: BoxDecoration(
                                  color: cs.surfaceContainerHighest.withOpacity(0.22),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: Theme.of(ctx).dividerColor),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${p.title} (${p.ownWordCount}w)',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    if (clean.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        clean.length > 260
                                            ? '${clean.substring(0, 260)}…'
                                            : clean,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          height: 1.4,
                                          color: cs.onSurface.withOpacity(0.72),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              );
                            },
                          ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _promptAddCustomSlashCommand(BuildContext context) async {
    final nameCtrl = TextEditingController(text: '/');
    final instCtrl = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Custom /Command'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Command (e.g. /hindi-poetic)',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: instCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'What should Craft AI do?',
                hintText: 'e.g. Rewrite with lyrical Hindi-Urdu imagery and soft rhythm',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (saved == true &&
        nameCtrl.text.trim().length > 1 &&
        instCtrl.text.trim().isNotEmpty) {
      widget.appState.addCustomSlashCommand(
        nameCtrl.text.trim(),
        instCtrl.text.trim(),
        instCtrl.text.trim(),
      );
    }
    nameCtrl.dispose();
    instCtrl.dispose();
  }

  Future<void> _showCraftAiCommandBox(
    BuildContext context,
    NovelProject novel,
    StoryNode node,
    int start,
    int end,
    String selectedText,
  ) async {
    final apiKey = widget.appState.prefs.geminiApiKey.trim();
    if (apiKey.isEmpty) {
      CraftAiSheet.show(
        context,
        appState: widget.appState,
        novel: novel,
        node: node,
      );
      return;
    }

    final cmdCtrl = TextEditingController(text: '/');
    cmdCtrl.selection = const TextSelection.collapsed(offset: 1);
    final cs = Theme.of(context).colorScheme;
    final accent = Color(node.accentColorValue);

    final chosenCommand = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final customPresets = widget.appState.prefs.customSlashCommands
              .map((m) => SlashCommandPreset(
                    command: m['command'] ?? '',
                    label: m['label'] ?? '',
                    instruction: m['instruction'] ?? '',
                  ))
              .where((p) => p.command.isNotEmpty)
              .toList();
          final allPresets = [...customPresets, ...CraftAiService.slashCommands];
          final query = cmdCtrl.text.trim().toLowerCase();
          final filtered = allPresets.where((c) {
            if (query.isEmpty || query == '/') return true;
            return c.command.contains(query) ||
                c.label.toLowerCase().contains(query.replaceFirst('/', ''));
          }).toList();

          return Container(
            margin: EdgeInsets.fromLTRB(
              12,
              0,
              12,
              MediaQuery.of(ctx).viewInsets.bottom + 12,
            ),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            decoration: BoxDecoration(
              color: Color(widget.appState.prefs.themePreset.cardHex)
                  .withOpacity(0.98),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: accent.withOpacity(0.4)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.35),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.psychology_rounded, size: 16, color: accent),
                    const SizedBox(width: 6),
                    const Text(
                      'Craft AI Command',
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                      ),
                      onPressed: () async {
                        await _promptAddCustomSlashCommand(ctx);
                        setModalState(() {});
                      },
                      icon: Icon(Icons.add_rounded, size: 14, color: accent),
                      label: Text(
                        'New /cmd',
                        style: TextStyle(fontSize: 11, color: accent, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest.withOpacity(0.22),
                    borderRadius: BorderRadius.circular(10),
                    border: Border(left: BorderSide(color: accent, width: 2.5)),
                  ),
                  child: Text(
                    selectedText,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontStyle: FontStyle.italic,
                      color: cs.onSurface.withOpacity(0.72),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: cmdCtrl,
                        autofocus: true,
                        textInputAction: TextInputAction.send,
                        style: const TextStyle(fontSize: 13.5),
                        decoration: InputDecoration(
                          hintText: '/expand, /intensify, or custom command...',
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          filled: true,
                          fillColor: cs.surfaceContainerHighest.withOpacity(0.28),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: accent.withOpacity(0.35)),
                          ),
                        ),
                        onChanged: (_) => setModalState(() {}),
                        onSubmitted: (val) {
                          if (val.trim().length > 1) {
                            Navigator.pop(ctx, val.trim());
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () {
                        final val = cmdCtrl.text.trim();
                        if (val.length > 1) Navigator.pop(ctx, val);
                      },
                      child: const Icon(Icons.arrow_upward_rounded, size: 18),
                    ),
                  ],
                ),
                if (filtered.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 175),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 2),
                      itemBuilder: (_, idx) {
                        final preset = filtered[idx];
                        return InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => Navigator.pop(ctx, preset.command),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 7),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 7, vertical: 2.5),
                                  decoration: BoxDecoration(
                                    color: accent.withOpacity(0.15),
                                    borderRadius: BorderRadius.circular(7),
                                  ),
                                  child: Text(
                                    preset.command,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: accent,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    preset.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: cs.onSurface.withOpacity(0.72),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
    cmdCtrl.dispose();

    if (chosenCommand == null || chosenCommand.trim().isEmpty || !mounted) return;
    await _runSlashCommandRewrite(
      node: node,
      novel: novel,
      start: start,
      end: end,
      selectedText: selectedText,
      command: chosenCommand.trim(),
    );
  }

  Future<void> _runSlashCommandRewrite({
    required StoryNode node,
    required NovelProject novel,
    required int start,
    required int end,
    required String selectedText,
    required String command,
  }) async {
    final key = widget.appState.prefs.geminiApiKey.trim();
    if (key.isEmpty) return;

    final prevText = _bodyController.text;
    final prevSel = _bodyController.selection;

    setState(() => _rewritingSelection = true);
    try {
      final rewritten = await CraftAiService.rewriteSelection(
        apiKey: key,
        novel: novel,
        node: node,
        selectedText: selectedText,
        commandOrInstruction: command,
        customCommands: widget.appState.prefs.customSlashCommands,
        preferredModel: widget.appState.prefs.preferredAiModel,
      );
      if (!mounted) return;
      if (rewritten.isNotEmpty && end <= _bodyController.text.length) {
        final latest = _bodyController.text;
        final updated = latest.replaceRange(start, end, rewritten);
        final newSel = TextSelection(
          baseOffset: start,
          extentOffset: start + rewritten.length,
        );
        _bodyController.value = TextEditingValue(
          text: updated,
          selection: newSel,
        );
        _persistEditorChanges(node);
        setState(() {
          _lastAiUndoText = prevText;
          _lastAiUndoSelection = prevSel;
          _lastAiRewrittenText = updated;
          _lastAiRewrittenSelection = newSel;
          _showingOriginalDiff = false;
          _lastAiCommandLabel = command;
        });
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
        ),
      );
    } finally {
      if (mounted) setState(() => _rewritingSelection = false);
    }
  }


  void _toggleFocusTimer() {
    HapticFeedback.selectionClick();
    if (_focusTimerRunning) {
      _focusTimer?.cancel();
      setState(() => _focusTimerRunning = false);
      return;
    }
    setState(() => _focusTimerRunning = true);
    _focusTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_focusSecondsLeft <= 1) {
        _focusTimer?.cancel();
        setState(() {
          _focusTimerRunning = false;
          _focusSecondsLeft = 25 * 60;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('25-minute writing sprint complete!')),
        );
      } else {
        setState(() => _focusSecondsLeft--);
      }
    });
  }

  String _fmtFocusTimer() {
    final m = (_focusSecondsLeft ~/ 60).toString().padLeft(2, '0');
    final s = (_focusSecondsLeft % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  void _expandToolPill() {
    HapticFeedback.selectionClick();
    setState(() => _toolPillExpanded = true);
    _resetPillCollapseTimer();
  }

  void _collapseToolPill() {
    _pillCollapseTimer?.cancel();
    if (_toolPillExpanded && mounted) {
      setState(() => _toolPillExpanded = false);
    }
  }

  void _resetPillCollapseTimer() {
    _pillCollapseTimer?.cancel();
    _pillCollapseTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && _toolPillExpanded) {
        setState(() => _toolPillExpanded = false);
      }
    });
  }

  void _syncWithNode(StoryNode node) {
    if (_loadedNodeId == node.id) {
      if (_titleController.text != node.title &&
          !_titleController.selection.isValid) {
        _titleController.text = node.title;
      }
      return;
    }
    _loadedNodeId = node.id;
    _showSubPages = true;
    if (widget.appState.tts.stateNotifier.value.isPlaying || widget.appState.tts.stateNotifier.value.isPreparing) {
      widget.appState.tts.stop();
    }
    _lastAiUndoText = null;
    _lastAiUndoSelection = null;
    _lastAiRewrittenText = null;
    _lastAiRewrittenSelection = null;
    _showingOriginalDiff = false;
    _lastAiCommandLabel = null;
    _inlineSuggestion = null;
    _titleController.text = node.title;
    _bodyController.loadDocument(
      newText: node.plainText,
      newSpans: node.spans,
      fontPreset: node.fontPreset,
    );
  }

  void _persistEditorChanges(StoryNode node) {
    if (_toolPillExpanded) {
      _collapseToolPill();
    }
    widget.appState.updateNodeContent(
      node,
      plainText: _bodyController.text,
      spans: _bodyController.spans,
    );
    if (_typewriterLock && _editorScrollController.hasClients) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_editorScrollController.hasClients) return;
        final max = _editorScrollController.position.maxScrollExtent;
        final target = (max - 90).clamp(0.0, max);
        if ((_editorScrollController.offset - target).abs() > 28) {
          _editorScrollController.animateTo(
            target,
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
          );
        }
      });
    }
    if (_liveAiEnabled) {
      _inlineAiTimer?.cancel();
      final delayMs = widget.appState.prefs.geminiApiKey.trim().isEmpty ? 450 : 1200;
      _inlineAiTimer = Timer(Duration(milliseconds: delayMs), () {
        _triggerInlineAi(node);
      });
    }
  }

  Future<void> _triggerInlineAi(StoryNode node) async {
    final novel = widget.appState.activeNovel;
    final key = widget.appState.prefs.geminiApiKey.trim();
    if (novel == null || !mounted) return;
    if (key.isEmpty) {
      setState(() {
        _loadingInlineAi = false;
        _inlineSuggestion = const InlineAiSuggestion(
          words: [],
          nextLine: '',
          needsApiKey: true,
          errorMessage: 'Add your free Gemini API key in Craft AI to activate Live AI.',
        );
      });
      return;
    }
    setState(() => _loadingInlineAi = true);
    final sel = _bodyController.selection;
    final cursor = (sel.isValid && sel.baseOffset >= 0)
        ? sel.baseOffset
        : _bodyController.text.length;
    final res = await CraftAiService.fetchInlineSuggestions(
      apiKey: key,
      novel: novel,
      node: node,
      currentText: _bodyController.text,
      cursorOffset: cursor,
      preferredModel: widget.appState.prefs.preferredAiModel,
    );
    if (!mounted) return;
    setState(() {
      _loadingInlineAi = false;
      _inlineSuggestion = res;
    });
  }

  void _insertAtCursor(StoryNode node, String snippet, {bool addSpaceIfNeeded = true}) {
    final sel = _bodyController.selection;
    final cur = _bodyController.text;
    final pos = (sel.isValid && sel.baseOffset >= 0 && sel.baseOffset <= cur.length)
        ? sel.baseOffset
        : cur.length;
    final needsSpace = addSpaceIfNeeded &&
        pos > 0 &&
        !RegExp(r'\s').hasMatch(cur[pos - 1]) &&
        !snippet.startsWith('\n');
    final block = needsSpace ? ' $snippet' : snippet;
    _bodyController.value = TextEditingValue(
      text: cur.replaceRange(pos, pos, block),
      selection: TextSelection.collapsed(offset: pos + block.length),
    );
    _persistEditorChanges(node);
    setState(() {});
  }

  TextDirection _resolveDirection(StoryNode node) {
    switch (node.directionMode) {
      case ScriptDirectionMode.ltr:
        return TextDirection.ltr;
      case ScriptDirectionMode.rtl:
        return TextDirection.rtl;
      case ScriptDirectionMode.auto:
        return detectRtlText(_bodyController.text)
            ? TextDirection.rtl
            : TextDirection.ltr;
    }
  }

  /// Inserts a picture, sketch, or diagram right at the current cursor position in the page!
  Future<void> _insertInlineIllustration(
    BuildContext context,
    StoryNode node,
  ) async {
    final res = await FilePicker.platform.pickFiles(type: FileType.image);
    final file = res?.files.single;
    if (file?.path == null) return;
    if (file!.size > 8 * 1024 * 1024) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please choose an image under 8 MB for smooth performance.'),
        ),
      );
      return;
    }

    final captionCtrl = TextEditingController();
    if (!context.mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Insert Picture / Sketch'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 160),
                child: Image.file(
                  File(file.path!),
                  fit: BoxFit.contain,
                  cacheWidth: 480,
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: captionCtrl,
              decoration: const InputDecoration(
                labelText: 'Caption (optional)',
                hintText: 'e.g., Sketch of the Clocktower',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Insert at Cursor'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final docs = await getApplicationDocumentsDirectory();
    final mediaDir = Directory(
      '${docs.path}${Platform.pathSeparator}NovelCraft${Platform.pathSeparator}Media',
    );
    if (!await mediaDir.exists()) await mediaDir.create(recursive: true);
    final ext = (file.extension?.isNotEmpty ?? false) ? file.extension! : 'jpg';
    final dest =
        '${mediaDir.path}${Platform.pathSeparator}illus_${DateTime.now().millisecondsSinceEpoch}.$ext';
    await File(file.path!).copy(dest);

    final illus = PageIllustration(
      imagePath: dest,
      caption: captionCtrl.text.trim(),
    );
    widget.appState.addPageIllustration(node, illus);

    // Insert clean marker [[IMG:<id>]] right at cursor position so it renders mid-page in Book & PDF/EPUB!
    final markerBlock = '\n${illus.marker}\n';
    final sel = _bodyController.selection;
    final text = _bodyController.text;
    final insertPos =
        (sel.isValid && sel.baseOffset >= 0 && sel.baseOffset <= text.length)
            ? sel.baseOffset
            : text.length;
    final newText = text.replaceRange(insertPos, insertPos, markerBlock);
    _bodyController.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: insertPos + markerBlock.length),
    );
    _persistEditorChanges(node);
    if (mounted) setState(() {});
  }

  Future<void> _manageIllustration(
    BuildContext context,
    StoryNode node,
    PageIllustration illus,
  ) async {
    final capCtrl = TextEditingController(text: illus.caption);
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Page Illustration'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (File(illus.imagePath).existsSync())
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 200),
                  child: Image.file(
                    File(illus.imagePath),
                    fit: BoxFit.contain,
                    cacheWidth: 640,
                  ),
                ),
              ),
            const SizedBox(height: 12),
            TextField(
              controller: capCtrl,
              decoration: const InputDecoration(
                labelText: 'Caption',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Placed in text via ${illus.marker} — open Book view to preview full illustrated page.',
              style: TextStyle(
                fontSize: 11,
                color: Theme.of(ctx).colorScheme.onSurface.withOpacity(0.55),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'delete'),
            style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
            child: const Text('Delete'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'reinsert'),
            child: const Text('Insert Marker'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'save'),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (action == 'save') {
      widget.appState.updatePageIllustrationCaption(
        node,
        illus.id,
        capCtrl.text.trim(),
      );
      if (mounted) setState(() {});
    } else if (action == 'reinsert') {
      final sel = _bodyController.selection;
      final text = _bodyController.text;
      final pos =
          (sel.isValid && sel.baseOffset >= 0 && sel.baseOffset <= text.length)
              ? sel.baseOffset
              : text.length;
      final block = '\n${illus.marker}\n';
      _bodyController.value = TextEditingValue(
        text: text.replaceRange(pos, pos, block),
        selection: TextSelection.collapsed(offset: pos + block.length),
      );
      _persistEditorChanges(node);
    } else if (action == 'delete') {
      final cleaned = _bodyController.text
          .replaceAll('\n${illus.marker}\n', '\n')
          .replaceAll(illus.marker, '');
      _bodyController.value = TextEditingValue(
        text: cleaned,
        selection: TextSelection.collapsed(offset: cleaned.length),
      );
      widget.appState.removePageIllustration(node, illus.id);
      _persistEditorChanges(node);
      if (mounted) setState(() {});
    }
  }

  Future<void> _showQuickNotePeek(BuildContext context, StoryNode node) async {
    final ctrl = TextEditingController(text: widget.appState.prefs.studioScratchpad);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        decoration: BoxDecoration(
          color: Color(widget.appState.prefs.themePreset.cardHex).withOpacity(0.98),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.all(color: Theme.of(ctx).dividerColor),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.bolt_rounded, color: Theme.of(ctx).colorScheme.primary),
                  const SizedBox(width: 8),
                  const Text(
                    'Quick Note Scratchpad',
                    style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: ctrl,
                maxLines: 5,
                decoration: InputDecoration(
                  hintText: 'Your quick-captured lines & story sparks appear here...',
                  filled: true,
                  fillColor: Theme.of(ctx)
                      .colorScheme
                      .surfaceContainerHighest
                      .withOpacity(0.24),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        widget.appState.updatePreferences(studioScratchpad: ctrl.text);
                        Navigator.pop(ctx);
                      },
                      child: const Text('Save Only'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        final snippet = ctrl.text.trim();
                        widget.appState.updatePreferences(studioScratchpad: ctrl.text);
                        if (snippet.isNotEmpty) {
                          final sel = _bodyController.selection;
                          final cur = _bodyController.text;
                          final pos = (sel.isValid &&
                                  sel.baseOffset >= 0 &&
                                  sel.baseOffset <= cur.length)
                              ? sel.baseOffset
                              : cur.length;
                          final block = cur.isEmpty ? snippet : '\n$snippet';
                          _bodyController.value = TextEditingValue(
                            text: cur.replaceRange(pos, pos, block),
                            selection: TextSelection.collapsed(
                                offset: pos + block.length),
                          );
                          _persistEditorChanges(node);
                          setState(() {});
                        }
                        Navigator.pop(ctx);
                      },
                      icon: const Icon(Icons.add_rounded, size: 17),
                      label: const Text('Insert at Cursor'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _promptAddRootPage(
    BuildContext context,
    NodeType type,
  ) async {
    final novel = widget.appState.activeNovel;
    final label = novel?.labelForType(type) ?? type.label;
    final ctrl = TextEditingController();
    final title = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('New $label'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(
            hintText: 'Enter ${label.toLowerCase()} title...',
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    if (title != null && title.trim().isNotEmpty) {
      widget.appState.addRootNode(type, title.trim());
    }
  }

  Future<void> _promptAddSubPage(
    BuildContext context,
    StoryNode parent,
    NodeType childType,
  ) async {
    final novel = widget.appState.activeNovel;
    final label = novel?.labelForType(childType) ?? childType.label;
    final ctrl = TextEditingController();
    final title = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Add $label inside "${parent.title}"'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(
            hintText: 'Enter ${label.toLowerCase()} title...',
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    if (title != null && title.trim().isNotEmpty) {
      widget.appState.addChildNode(parent, childType, title.trim());
    }
  }


  Future<void> _showMoreToolsSheet(
    BuildContext context,
    NovelProject novel,
    StoryNode node,
    Color accent,
  ) async {
    _collapseToolPill();
    final pType = novel.projectType;
    final sig = widget.appState.prefs.authorSignature.trim();
    final colorScheme = Theme.of(context).colorScheme;
    final isQuiet = widget.appState.prefs.quietEditorialMode;

    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        decoration: BoxDecoration(
          color: Color(widget.appState.prefs.themePreset.cardHex)
              .withOpacity(isQuiet ? 0.99 : 0.96),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: Theme.of(ctx).dividerColor),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: colorScheme.onSurface.withOpacity(0.18),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(
                'Page Tools',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: colorScheme.onSurface.withOpacity(0.75),
                ),
              ),
              const SizedBox(height: 8),
              _MoreToolTile(
                icon: Icons.text_format_rounded,
                label: 'Rename & Title Style',
                onTap: () {
                  Navigator.pop(ctx);
                  PageStyleSheet.show(
                    context,
                    appState: widget.appState,
                    node: node,
                    novel: novel,
                  );
                },
              ),
              _MoreToolTile(
                icon: Icons.format_quote_rounded,
                label: 'Poem / Quote Card PNG',
                onTap: () {
                  Navigator.pop(ctx);
                  QuoteCardSheet.show(
                    context,
                    appState: widget.appState,
                    novel: novel,
                    node: node,
                  );
                },
              ),
              _MoreToolTile(
                icon: Icons.mic_none_rounded,
                label: 'Voice Dictation',
                onTap: () async {
                  Navigator.pop(ctx);
                  final spoken = await AppIconService.startVoiceDictation();
                  if (spoken != null && spoken.trim().isNotEmpty) {
                    _insertAtCursor(node, spoken.trim());
                  } else if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                            'Voice dictation works on Android devices with Google Speech.'),
                      ),
                    );
                  }
                },
              ),
              _MoreToolTile(
                icon: Icons.splitscreen_rounded,
                label: 'Reference Peek (Lore & Notes)',
                subtitle: 'Glance at characters, notes, or earlier pages',
                onTap: () {
                  Navigator.pop(ctx);
                  _showReferencePeek(context, novel, node);
                },
              ),
              _MoreToolTile(
                icon: Icons.auto_fix_normal_rounded,
                label: _showEditorialLens
                    ? 'Editorial Lens (On)'
                    : 'Editorial Lens (Repetition Check)',
                subtitle: 'Flags repeated words & -ly adverbs while self-editing',
                accent: _showEditorialLens ? accent : null,
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() => _showEditorialLens = !_showEditorialLens);
                },
              ),
              _MoreToolTile(
                icon: _markdownPreviewMode
                    ? Icons.edit_note_rounded
                    : Icons.menu_book_rounded,
                label: _markdownPreviewMode
                    ? 'Switch to Markdown Editor'
                    : 'Live Markdown Preview (Read Mode)',
                subtitle: 'Renders # headings, **bold**, *italic*, quotes & scene breaks',
                accent: _markdownPreviewMode ? accent : null,
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() => _markdownPreviewMode = !_markdownPreviewMode);
                },
              ),
              _MoreToolTile(
                icon: Icons.auto_fix_high_rounded,
                label: 'Format Markdown (* / #) to Rich Text',
                subtitle: 'Converts **bold**, *italic*, ### headings & bullets across this work',
                onTap: () {
                  Navigator.pop(ctx);
                  final formatted = widget.appState.formatMarkdownInNovel(novel);
                  _bodyController.loadDocument(
                    newText: node.plainText,
                    newSpans: node.spans,
                    fontPreset: node.fontPreset,
                  );
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          formatted > 0
                              ? 'Formatted Markdown into rich text on $formatted ${formatted == 1 ? 'page' : 'pages'}!'
                              : 'No raw Markdown symbols found in this work.',
                        ),
                      ),
                    );
                  }
                },
              ),
              _MoreToolTile(
                icon: Icons.ios_share_rounded,
                label: 'Export Chapter as .md',
                subtitle: 'Share or save this page as a clean Markdown file',
                onTap: () async {
                  Navigator.pop(ctx);
                  final path = await widget.appState.exportNodeMarkdown(node);
                  await AppIconService.shareFile(path, text: node.title);
                },
              ),
              _MoreToolTile(
                icon: Icons.analytics_outlined,
                label: 'AI Beta Reader & Pacing Heatmap',
                subtitle: 'Paragraph pacing bars, dialogue ratio, filler radar & lore check',
                onTap: () {
                  Navigator.pop(ctx);
                  BetaReaderSheet.show(
                    context,
                    appState: widget.appState,
                    novel: novel,
                    node: node,
                  );
                },
              ),
              _MoreToolTile(
                icon: (widget.appState.tts.stateNotifier.value.isPlaying ||
                        widget.appState.tts.stateNotifier.value.isPreparing)
                    ? Icons.stop_circle_outlined
                    : Icons.record_voice_over_rounded,
                label: (widget.appState.tts.stateNotifier.value.isPlaying ||
                        widget.appState.tts.stateNotifier.value.isPreparing)
                    ? 'Stop AI Voice Reading'
                    : 'AI Voice & Emotion Read Aloud',
                subtitle: 'Multi-voice character casting + emotional prosody',
                accent: (widget.appState.tts.stateNotifier.value.isPlaying ||
                        widget.appState.tts.stateNotifier.value.isPreparing)
                    ? accent
                    : null,
                onTap: () {
                  Navigator.pop(ctx);
                  _toggleReadAloud(node);
                },
              ),
              _MoreToolTile(
                icon: Icons.tune_rounded,
                label: 'AI Voice & Speed Settings',
                subtitle: 'Choose narrator voice, emotion mode & reading pace',
                onTap: () {
                  Navigator.pop(ctx);
                  _showTtsVoiceSettingsSheet(context, node);
                },
              ),
              _MoreToolTile(
                icon: Icons.vertical_align_center_rounded,
                label: _typewriterLock
                    ? 'Typewriter Scroll Lock (On)'
                    : 'Typewriter Scroll Lock',
                subtitle: 'Keeps active typing line centered above keyboard',
                accent: _typewriterLock ? accent : null,
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() => _typewriterLock = !_typewriterLock);
                },
              ),
              _MoreToolTile(
                icon: Icons.bolt_rounded,
                label: 'Quick Note Scratchpad',
                onTap: () {
                  Navigator.pop(ctx);
                  _showQuickNotePeek(context, node);
                },
              ),
              if (sig.isNotEmpty)
                _MoreToolTile(
                  icon: Icons.draw_outlined,
                  label: 'Insert Author Signature',
                  subtitle: sig,
                  onTap: () {
                    Navigator.pop(ctx);
                    _insertAtCursor(node, '\n\n$sig', addSpaceIfNeeded: false);
                  },
                ),
              if (pType == WritingProjectType.poetry) ...[
                const Divider(height: 18),
                _MoreToolTile(
                  icon: Icons.format_align_center_rounded,
                  label: node.centerAligned ? 'Center Verse (On)' : 'Center Verse',
                  accent: node.centerAligned ? accent : null,
                  onTap: () {
                    Navigator.pop(ctx);
                    widget.appState.updateNodeMeta(
                      node,
                      centerAligned: !node.centerAligned,
                    );
                  },
                ),
                _MoreToolTile(
                  icon: Icons.music_note_outlined,
                  label: _showRhymeChecker ? 'Rhyme Checker (On)' : 'Rhyme Checker',
                  accent: _showRhymeChecker ? accent : null,
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() => _showRhymeChecker = !_showRhymeChecker);
                  },
                ),
              ] else if (pType == WritingProjectType.screenplay) ...[
                const Divider(height: 18),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: ['INT. ', 'EXT. ', '\nCUT TO:\n'].map((cue) {
                    return ActionChip(
                      label: Text(cue.trim()),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _insertAtCursor(node, cue, addSpaceIfNeeded: false);
                      },
                    );
                  }).toList(),
                ),
              ] else if (pType == WritingProjectType.journal) ...[
                const Divider(height: 18),
                _MoreToolTile(
                  icon: Icons.calendar_today_outlined,
                  label: 'Insert Date Stamp',
                  onTap: () {
                    Navigator.pop(ctx);
                    final now = DateTime.now();
                    _insertAtCursor(
                      node,
                      '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} · ',
                      addSpaceIfNeeded: false,
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final path = widget.appState.activeNodePath;
    final colorScheme = Theme.of(context).colorScheme;

    if (path == null) {
      final activeNovel = widget.appState.activeNovel;
      return ColoredBox(
        color: widget.appState.prefs.pureMatteInWriteMode
            ? Color(widget.appState.prefs.customBgColorValue ??
                widget.appState.prefs.themePreset.bgHex)
            : Colors.transparent,
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: colorScheme.primary.withOpacity(0.12),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: colorScheme.primary.withOpacity(0.32),
                      ),
                    ),
                    child: Icon(
                      Icons.auto_stories_outlined,
                      size: 34,
                      color: colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    activeNovel?.title ?? 'Blank Canvas',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Your workspace starts completely blank. Choose what you want to create first:',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: colorScheme.onSurface.withOpacity(0.6),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    alignment: WrapAlignment.center,
                    children: NodeType.values.map((t) {
                      final typeAccent = Color(t.defaultColorValue);
                      final label = activeNovel?.labelForType(t) ?? t.label;
                      return InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _promptAddRootPage(context, t),
                        child: Container(
                          width: 156,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 14),
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainerHighest
                                .withOpacity(0.28),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: typeAccent.withOpacity(0.42),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                HierarchySidebar.iconForType(t),
                                size: 18,
                                color: typeAccent,
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Text(
                                  '+ $label',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final node = path.node;
    _syncWithNode(node);
    final resolvedDir = _resolveDirection(node);
    final accent = Color(node.accentColorValue);

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyB, control: true): () {
          _bodyController.toggleBold();
          _persistEditorChanges(node);
        },
        const SingleActivator(LogicalKeyboardKey.keyB, meta: true): () {
          _bodyController.toggleBold();
          _persistEditorChanges(node);
        },
        const SingleActivator(LogicalKeyboardKey.keyI, control: true): () {
          _bodyController.toggleItalic();
          _persistEditorChanges(node);
        },
        const SingleActivator(LogicalKeyboardKey.keyI, meta: true): () {
          _bodyController.toggleItalic();
          _persistEditorChanges(node);
        },
        const SingleActivator(LogicalKeyboardKey.keyU, control: true): () {
          _bodyController.toggleUnderline();
          _persistEditorChanges(node);
        },
        const SingleActivator(LogicalKeyboardKey.keyU, meta: true): () {
          _bodyController.toggleUnderline();
          _persistEditorChanges(node);
        },
        const SingleActivator(LogicalKeyboardKey.keyZ, control: true): () {
          _bodyController.undo();
          _persistEditorChanges(node);
        },
        const SingleActivator(LogicalKeyboardKey.keyZ, meta: true): () {
          _bodyController.undo();
          _persistEditorChanges(node);
        },
        const SingleActivator(LogicalKeyboardKey.keyY, control: true): () {
          _bodyController.redo();
          _persistEditorChanges(node);
        },
        const SingleActivator(LogicalKeyboardKey.keyZ, meta: true, shift: true): () {
          _bodyController.redo();
          _persistEditorChanges(node);
        },
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): () {
          widget.appState.saveNow();
        },
        const SingleActivator(LogicalKeyboardKey.keyS, meta: true): () {
          widget.appState.saveNow();
        },
      },
      child: ColoredBox(
        color: widget.appState.prefs.pureMatteInWriteMode
            ? Color(widget.appState.prefs.customBgColorValue ?? widget.appState.prefs.themePreset.bgHex)
            : Colors.transparent,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Auto-hiding Formatting Toolbar: glides in when typing, selecting text, or toggled via Aa
          ValueListenableBuilder<bool>(
            valueListenable: _hasSelection,
            builder: (context, hasSelection, _) {
              final showToolbar = MediaQuery.of(context).viewInsets.bottom > 60 ||
                  hasSelection ||
                  _pinFormattingBar;
              return AnimatedSize(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                child: showToolbar
                    ? FormattingToolbar(
                        controller: _bodyController,
                        directionMode: node.directionMode,
                        onDirectionChanged: (mode) {
                          widget.appState.updateNodeMeta(node, directionMode: mode);
                        },
                        onFontPresetChanged: (preset) {
                          _bodyController.setFontPreset(preset);
                          widget.appState.updateNodeMeta(node, fontPreset: preset);
                        },
                        onFormatApplied: () => _persistEditorChanges(node),
                      )
                    : const SizedBox.shrink(),
              );
            },
          ),

          // Quiet Word-Goal Hairline (shown only when a word target is active)
          if (node.targetWordCount > 0)
            ValueListenableBuilder<int>(
              valueListenable: widget.appState.editorTick,
              builder: (_, __, ___) => SizedBox(
                height: 2.5,
                child: LinearProgressIndicator(
                  value: (node.ownWordCount / node.targetWordCount).clamp(0.0, 1.0),
                  backgroundColor: Colors.transparent,
                ),
              ),
            ),

          // Minimalist Editorial Writing Canvas + Auto-Collapsing Corner Tool Pill
          Expanded(
            child: Stack(
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: _collapseToolPill,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 760),
                      child: ListView(
                        controller: _editorScrollController,
                        padding: EdgeInsets.fromLTRB(
                            24, 18, 24, _typewriterLock ? 260 : 96),
                        children: [
                          // Single Quiet Meta Line: ● TYPE · Parent  |  N sub-pages ▾
                          Row(
                            children: [
                              Container(
                                width: 6.5,
                                height: 6.5,
                                decoration: BoxDecoration(
                                  color: accent,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                path.novel.labelForType(node.type).toUpperCase(),
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.9,
                                  color: accent.withOpacity(0.9),
                                ),
                              ),
                              if (path.trail.length > 1) ...[
                                Text(
                                  '  ·  ',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: colorScheme.onSurface.withOpacity(0.32),
                                  ),
                                ),
                                Expanded(
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(6),
                                    onTap: () => widget.appState.selectNode(
                                      path.trail[path.trail.length - 2].id,
                                    ),
                                    child: Text(
                                      path.trail[path.trail.length - 2].title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: colorScheme.onSurface.withOpacity(0.48),
                                      ),
                                    ),
                                  ),
                                ),
                              ] else if (path.novel.projectType == WritingProjectType.poetry) ...[
                                const SizedBox(width: 8),
                                ValueListenableBuilder<int>(
                                  valueListenable: widget.appState.editorTick,
                                  builder: (_, __, ___) {
                                    final t = _bodyController.text;
                                    final lines = t.trim().isEmpty
                                        ? 0
                                        : t.split('\n').where((l) => l.trim().isNotEmpty).length;
                                    final stanzas = t.trim().isEmpty
                                        ? 0
                                        : t
                                            .trim()
                                            .split(RegExp(r'\n\s*\n'))
                                            .where((b) => b.trim().isNotEmpty)
                                            .length;
                                    return Text(
                                      '· $lines lines · $stanzas stanzas',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        color: colorScheme.onSurface.withOpacity(0.45),
                                      ),
                                    );
                                  },
                                ),
                                const Spacer(),
                              ] else
                                const Spacer(),
                              InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setState(() => _pinFormattingBar = !_pinFormattingBar);
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  child: Text(
                                    'Aa',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: _pinFormattingBar
                                          ? FontWeight.w700
                                          : FontWeight.w600,
                                      color: _pinFormattingBar
                                          ? accent
                                          : colorScheme.onSurface.withOpacity(0.45),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: _toggleFocusTimer,
                                onLongPress: () {
                                  _focusTimer?.cancel();
                                  setState(() {
                                    _focusTimerRunning = false;
                                    _focusSecondsLeft = 25 * 60;
                                  });
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        _focusTimerRunning
                                            ? Icons.pause_circle_outline_rounded
                                            : Icons.timer_outlined,
                                        size: 13,
                                        color: _focusTimerRunning
                                            ? accent
                                            : colorScheme.onSurface
                                                .withOpacity(0.45),
                                      ),
                                      const SizedBox(width: 3),
                                      Text(
                                        _fmtFocusTimer(),
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: _focusTimerRunning
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                          color: _focusTimerRunning
                                              ? accent
                                              : colorScheme.onSurface
                                                  .withOpacity(0.45),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              if (node.children.isNotEmpty) ...[
                                const SizedBox(width: 8),
                                InkWell(
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    setState(() => _showSubPages = !_showSubPages);
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: _showSubPages
                                          ? accent.withOpacity(0.14)
                                          : colorScheme.onSurface.withOpacity(0.05),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: _showSubPages
                                            ? accent.withOpacity(0.4)
                                            : Theme.of(context).dividerColor,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          '${node.children.length} ${node.children.length == 1 ? 'sub-page' : 'sub-pages'}',
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w600,
                                            color: _showSubPages
                                                ? accent
                                                : colorScheme.onSurface.withOpacity(0.62),
                                          ),
                                        ),
                                        const SizedBox(width: 2),
                                        Icon(
                                          _showSubPages
                                              ? Icons.keyboard_arrow_up_rounded
                                              : Icons.keyboard_arrow_down_rounded,
                                          size: 14,
                                          color: _showSubPages
                                              ? accent
                                              : colorScheme.onSurface.withOpacity(0.55),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 10),

                          // Full-Width Editable Page Title (zero crowding, zero clipping)
                          TextField(
                            controller: _titleController,
                            maxLines: null,
                            textInputAction: TextInputAction.done,
                            style: AppTheme.styledNodeTitle(
                              fontPreset: node.titleFontPreset,
                              italic: node.titleItalic,
                              bold: node.titleBold,
                              fontSize: 25,
                              boldWeight: FontWeight.w800,
                              normalWeight: FontWeight.w400,
                              letterSpacing: -0.45,
                              height: 1.22,
                            ),
                            decoration: const InputDecoration(
                              hintText: 'Page Title...',
                              border: InputBorder.none,
                              isCollapsed: true,
                            ),
                            onChanged: (val) {
                              if (_toolPillExpanded) _collapseToolPill();
                              widget.appState.updateNodeMeta(node, title: val);
                            },
                          ),

                          // Notion-style Inline Sub-Pages List (shown automatically when a page has sub-units)
                          AnimatedCrossFade(
                            duration: const Duration(milliseconds: 200),
                            crossFadeState: (_showSubPages && node.children.isNotEmpty)
                                ? CrossFadeState.showFirst
                                : CrossFadeState.showSecond,
                            firstChild: Padding(
                              padding: const EdgeInsets.only(top: 14, bottom: 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (final child in node.children)
                                    InkWell(
                                      borderRadius: BorderRadius.circular(8),
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        widget.appState.selectNode(child.id);
                                      },
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 7.5,
                                          horizontal: 4,
                                        ),
                                        child: Row(
                                          children: [
                                            Icon(
                                              Icons.description_outlined,
                                              size: 18,
                                              color: Color(child.accentColorValue)
                                                  .withOpacity(0.88),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Text(
                                                child.title,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 15.5,
                                                  fontWeight: FontWeight.w500,
                                                  height: 1.3,
                                                  color: colorScheme.onSurface
                                                      .withOpacity(0.92),
                                                  decoration:
                                                      TextDecoration.underline,
                                                  decorationColor: colorScheme
                                                      .onSurface
                                                      .withOpacity(0.26),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            if (child.children.isNotEmpty)
                                              Container(
                                                margin: const EdgeInsets.only(
                                                    right: 6),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 6,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: colorScheme.onSurface
                                                      .withOpacity(0.08),
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  '${child.children.length}',
                                                  style: TextStyle(
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w700,
                                                    color: colorScheme.onSurface
                                                        .withOpacity(0.6),
                                                  ),
                                                ),
                                              ),
                                            Text(
                                              '${child.totalWordCount}w',
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: colorScheme.onSurface
                                                    .withOpacity(0.42),
                                              ),
                                            ),
                                            const SizedBox(width: 2),
                                            Icon(
                                              Icons.chevron_right_rounded,
                                              size: 16,
                                              color: colorScheme.onSurface
                                                  .withOpacity(0.35),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  const SizedBox(height: 4),
                                  InkWell(
                                    borderRadius: BorderRadius.circular(8),
                                    onTap: () => _promptAddSubPage(context, node, node.suggestedChildTypes.first),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 7,
                                        horizontal: 4,
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.add_rounded,
                                            size: 17,
                                            color: colorScheme.onSurface
                                                .withOpacity(0.45),
                                          ),
                                          const SizedBox(width: 10),
                                          Text(
                                            'New sub-page',
                                            style: TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w500,
                                              color: colorScheme.onSurface
                                                  .withOpacity(0.48),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  Divider(
                                    height: 18,
                                    color: colorScheme.onSurface.withOpacity(0.08),
                                  ),
                                ],
                              ),
                            ),
                            secondChild: const SizedBox.shrink(),
                          ),

                          // Poetry Rhyme Checker Panel (only shown when explicitly toggled on)
                          if (path.novel.projectType == WritingProjectType.poetry &&
                              _showRhymeChecker)
                            Builder(
                              builder: (_) {
                                const rhymePalette = [
                                  Color(0xFF38BDF8),
                                  Color(0xFFF59E0B),
                                  Color(0xFFA855F7),
                                  Color(0xFF10B981),
                                  Color(0xFFF472B6),
                                  Color(0xFF818CF8),
                                ];
                                final suffixColor = <String, Color>{};
                                final nonEmptyLines = _bodyController.text
                                    .split('\n')
                                    .map((l) => l.trim())
                                    .where((l) => l.isNotEmpty)
                                    .toList();
                                final rhymeWidgets = <Widget>[];
                                for (int li = 0; li < nonEmptyLines.length; li++) {
                                  final cleanedLine = nonEmptyLines[li]
                                      .replaceAll(RegExp(r'[.,!?;:"।॥—…-]+$'), '')
                                      .trim();
                                  final words = cleanedLine.split(RegExp(r'\s+'));
                                  final lastWord = words.isNotEmpty ? words.last : '';
                                  if (lastWord.isEmpty) continue;
                                  final lower = lastWord.toLowerCase();
                                  final key = lower.length >= 2
                                      ? lower.substring(lower.length - 2)
                                      : lower;
                                  final c = suffixColor.putIfAbsent(
                                    key,
                                    () => rhymePalette[
                                        suffixColor.length % rhymePalette.length],
                                  );
                                  rhymeWidgets.add(Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 7, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: c.withOpacity(0.16),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: c.withOpacity(0.45)),
                                    ),
                                    child: Text(
                                      '${li + 1}. $lastWord',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                        color: c,
                                      ),
                                    ),
                                  ));
                                }
                                if (rhymeWidgets.isEmpty) {
                                  return const SizedBox.shrink();
                                }
                                return Container(
                                  width: double.infinity,
                                  margin: const EdgeInsets.only(top: 12),
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: colorScheme.surfaceContainerHighest
                                        .withOpacity(0.24),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                        color: Theme.of(context).dividerColor),
                                  ),
                                  child: Wrap(
                                    spacing: 6,
                                    runSpacing: 5,
                                    children: rhymeWidgets,
                                  ),
                                );
                              },
                            ),

                          // Page Illustrations Strip (only when pictures/sketches are embedded)
                          if (node.illustrations.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            SizedBox(
                              height: 82,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: node.illustrations.length,
                                separatorBuilder: (_, __) => const SizedBox(width: 10),
                                itemBuilder: (_, idx) {
                                  final illus = node.illustrations[idx];
                                  final exists = File(illus.imagePath).existsSync();
                                  return InkWell(
                                    borderRadius: BorderRadius.circular(10),
                                    onTap: () =>
                                        _manageIllustration(context, node, illus),
                                    child: Container(
                                      width: 150,
                                      padding: const EdgeInsets.all(6),
                                      decoration: BoxDecoration(
                                        color: Theme.of(context).cardTheme.color,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: Theme.of(context).dividerColor,
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          ClipRRect(
                                            borderRadius: BorderRadius.circular(6),
                                            child: SizedBox(
                                              width: 54,
                                              height: 68,
                                              child: exists
                                                  ? Image.file(
                                                      File(illus.imagePath),
                                                      fit: BoxFit.cover,
                                                      cacheWidth: 240,
                                                    )
                                                  : Icon(
                                                      Icons.broken_image_outlined,
                                                      size: 20,
                                                      color: colorScheme.onSurface
                                                          .withOpacity(0.4),
                                                    ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                Text(
                                                  illus.caption.isEmpty
                                                      ? 'Sketch ${idx + 1}'
                                                      : illus.caption,
                                                  maxLines: 2,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                                const SizedBox(height: 3),
                                                Text(
                                                  'Tap to edit',
                                                  style: TextStyle(
                                                    fontSize: 9.5,
                                                    color: colorScheme.primary,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],

                          const SizedBox(height: 16),

                          // Optional Editorial Lens (Repetition & Adverb Self-Edit Panel)
                          if (_showEditorialLens)
                            Builder(
                              builder: (_) {
                                final raw = _bodyController.text
                                    .replaceAll(inlineImageTokenRegex, '')
                                    .trim();
                                final stop = const {
                                  'the', 'and', 'that', 'with', 'from', 'this',
                                  'have', 'were', 'they', 'their', 'what', 'when',
                                  'into', 'your', 'just', 'then', 'than', 'been',
                                };
                                final repeated = <String>[];
                                for (final para in raw.split(RegExp(r'\n\s*\n'))) {
                                  final counts = <String, int>{};
                                  for (final m in RegExp(r'[A-Za-z]{4,}').allMatches(para.toLowerCase())) {
                                    final w = m.group(0)!;
                                    if (stop.contains(w)) continue;
                                    counts[w] = (counts[w] ?? 0) + 1;
                                    if (counts[w] == 2 && !repeated.contains(w)) {
                                      repeated.add(w);
                                    }
                                  }
                                }
                                final adverbs = RegExp(r'\b[A-Za-z]{4,}ly\b')
                                    .allMatches(raw)
                                    .map((m) => m.group(0)!)
                                    .toSet()
                                    .take(6)
                                    .toList();
                                final sentences = raw
                                    .split(RegExp(r'[.!?।]+'))
                                    .where((s) => s.trim().isNotEmpty)
                                    .toList();
                                final totalW = raw.isEmpty
                                    ? 0
                                    : raw.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
                                final avgLen = sentences.isEmpty
                                    ? 0
                                    : (totalW / sentences.length).round();

                                return Container(
                                  margin: const EdgeInsets.only(bottom: 12),
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: colorScheme.surfaceContainerHighest
                                        .withOpacity(0.24),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                        color: accent.withOpacity(0.35)),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Icon(Icons.auto_fix_normal_rounded,
                                              size: 14, color: accent),
                                          const SizedBox(width: 6),
                                          Text(
                                            'Editorial Lens · Avg $avgLen words/sentence',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: accent,
                                            ),
                                          ),
                                          const Spacer(),
                                          InkWell(
                                            onTap: () => setState(
                                                () => _showEditorialLens = false),
                                            child: Icon(Icons.close_rounded,
                                                size: 15,
                                                color: colorScheme.onSurface
                                                    .withOpacity(0.55)),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        repeated.isEmpty
                                            ? 'Repeated in same paragraph: None ✓'
                                            : 'Repeated nearby: ${repeated.take(6).join(", ")}',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: colorScheme.onSurface
                                              .withOpacity(0.75),
                                        ),
                                      ),
                                      if (adverbs.isNotEmpty) ...[
                                        const SizedBox(height: 3),
                                        Text(
                                          '-ly adverbs: ${adverbs.join(", ")}',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: colorScheme.onSurface
                                                .withOpacity(0.62),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                );
                              },
                            ),

                                                    // Multi-Script Rich Text Editor or Live Markdown Preview
                          if (_markdownPreviewMode)
                            _MarkdownPreviewCard(
                              text: _bodyController.text,
                              fontSize: widget.appState.prefs.editorFontSize,
                              lineHeight: widget.appState.prefs.editorLineHeight,
                              accent: accent,
                              onExitPreview: () =>
                                  setState(() => _markdownPreviewMode = false),
                            )
                          else
                          Directionality(
                            textDirection: resolvedDir,
                            child: TextField(
                              controller: _bodyController,
                              textAlign: node.centerAligned
                                  ? TextAlign.center
                                  : TextAlign.start,
                              maxLines: null,
                              minLines: 22,
                              keyboardType: TextInputType.multiline,
                              textDirection: resolvedDir,
                              contextMenuBuilder: (ctx, editableTextState) {
                                final defaultItems = editableTextState
                                    .contextMenuButtonItems
                                    .where((item) =>
                                        item.type == ContextMenuButtonType.cut ||
                                        item.type == ContextMenuButtonType.copy ||
                                        item.type == ContextMenuButtonType.paste ||
                                        item.type == ContextMenuButtonType.selectAll)
                                    .toList();
                                final sel = _bodyController.selection;
                                final hasSel = sel.isValid && !sel.isCollapsed;
                                if (hasSel) {
                                  final cur = _bodyController.text;
                                  final s = (sel.start < sel.end ? sel.start : sel.end)
                                      .clamp(0, cur.length);
                                  final e = (sel.start < sel.end ? sel.end : sel.start)
                                      .clamp(0, cur.length);
                                  final picked = cur.substring(s, e).trim();
                                  if (picked.isNotEmpty) {
                                    defaultItems.add(
                                      ContextMenuButtonItem(
                                        label: 'Read Aloud',
                                        onPressed: () {
                                          ContextMenuController.removeAny();
                                          _toggleReadAloud(node);
                                        },
                                      ),
                                    );
                                    defaultItems.add(
                                      ContextMenuButtonItem(
                                        label: 'Craft AI',
                                        onPressed: () {
                                          ContextMenuController.removeAny();
                                          _showCraftAiCommandBox(
                                            context,
                                            path.novel,
                                            node,
                                            s,
                                            e,
                                            picked,
                                          );
                                        },
                                      ),
                                    );
                                  }
                                }
                                return AdaptiveTextSelectionToolbar.buttonItems(
                                  anchors: editableTextState.contextMenuAnchors,
                                  buttonItems: defaultItems,
                                );
                              },
                              style: TextStyle(
                                fontSize: widget.appState.prefs.editorFontSize,
                                height: widget.appState.prefs.editorLineHeight,
                              ),
                              decoration: InputDecoration(
                                hintText:
                                    'Begin writing in any script (Latin, हिन्दी, ଓଡ଼ିଆ, বাংলা, العربية, 日本語)...',
                                hintStyle: TextStyle(
                                  color: colorScheme.onSurface.withOpacity(0.32),
                                ),
                                border: InputBorder.none,
                              ),
                              onChanged: (_) {
                                widget.appState.audio.playTypewriterClick();
                                _persistEditorChanges(node);
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // Auto-Collapsing Corner Tool Pill (hidden while keyboard is open for clean prose space)
                if (MediaQuery.of(context).viewInsets.bottom <= 60)
                  Positioned(
                    right: 14,
                    bottom: 12,
                  child: AnimatedSize(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.centerRight,
                    child: Material(
                      color: Colors.transparent,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.of(context).size.width - 28,
                        ),
                        child: Container(
                        height: 44,
                        decoration: BoxDecoration(
                          color: Color(widget.appState.prefs.themePreset.cardHex)
                              .withOpacity(
                                  widget.appState.prefs.quietEditorialMode
                                      ? 0.96
                                      : 0.92),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: _toolPillExpanded
                                ? accent.withOpacity(0.45)
                                : Theme.of(context).dividerColor,
                          ),
                          boxShadow: widget.appState.prefs.quietEditorialMode
                              ? null
                              : [
                                  BoxShadow(
                                    color: Colors.black.withOpacity(0.28),
                                    blurRadius: 14,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                        ),
                        child: !_toolPillExpanded
                            ? InkWell(
                                borderRadius: BorderRadius.circular(24),
                                onTap: _expandToolPill,
                                child: SizedBox(
                                  width: 44,
                                  height: 44,
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      Icon(
                                        Icons.auto_awesome_rounded,
                                        size: 19,
                                        color: accent,
                                      ),
                                      if (_liveAiEnabled)
                                        Positioned(
                                          right: 9,
                                          top: 9,
                                          child: Container(
                                            width: 6.5,
                                            height: 6.5,
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF10B981),
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: Color(widget.appState.prefs
                                                    .themePreset.cardHex),
                                                width: 1,
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              )
                            : SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 6),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _CornerPillAction(
                                      icon: Icons.auto_awesome_rounded,
                                      label: 'Craft AI',
                                      color: accent,
                                      highlighted: true,
                                      onTap: () {
                                        _collapseToolPill();
                                        CraftAiSheet.show(
                                          context,
                                          appState: widget.appState,
                                          novel: path.novel,
                                          node: node,
                                          onInsertText: (aiText) {
                                            final sel = _bodyController.selection;
                                            final cur = _bodyController.text;
                                            final pos = (sel.isValid &&
                                                    sel.baseOffset >= 0 &&
                                                    sel.baseOffset <= cur.length)
                                                ? sel.baseOffset
                                                : cur.length;
                                            final block = cur.isEmpty
                                                ? aiText
                                                : '\n\n$aiText';
                                            _bodyController.value =
                                                TextEditingValue(
                                              text: cur.replaceRange(
                                                  pos, pos, block),
                                              selection: TextSelection.collapsed(
                                                  offset: pos + block.length),
                                            );
                                            _persistEditorChanges(node);
                                            if (mounted) setState(() {});
                                          },
                                        );
                                      },
                                    ),
                                    _CornerPillAction(
                                      icon: Icons.bolt_rounded,
                                      label: 'Live',
                                      color: _liveAiEnabled
                                          ? const Color(0xFF10B981)
                                          : colorScheme.onSurface
                                              .withOpacity(0.75),
                                      highlighted: _liveAiEnabled,
                                      onTap: () {
                                        _resetPillCollapseTimer();
                                        setState(() {
                                          _liveAiEnabled = !_liveAiEnabled;
                                          if (!_liveAiEnabled) {
                                            _inlineSuggestion = null;
                                            _inlineAiTimer?.cancel();
                                          }
                                        });
                                        if (_liveAiEnabled) {
                                          _triggerInlineAi(node);
                                        }
                                      },
                                    ),
                                    _CornerPillAction(
                                      icon: Icons.add_photo_alternate_outlined,
                                      label: 'Img',
                                      color: colorScheme.onSurface
                                          .withOpacity(0.78),
                                      onTap: () {
                                        _collapseToolPill();
                                        _insertInlineIllustration(context, node);
                                      },
                                    ),
                                    PopupMenuButton<NodeType>(
                                      tooltip: 'Add Sub-Page',
                                      onOpened: _resetPillCollapseTimer,
                                      onSelected: (childType) {
                                        _collapseToolPill();
                                        _promptAddSubPage(
                                            context, node, childType);
                                      },
                                      itemBuilder: (_) => node.suggestedChildTypes
                                          .map(
                                            (t) => PopupMenuItem(
                                              value: t,
                                              child: Row(
                                                children: [
                                                  Icon(
                                                    HierarchySidebar.iconForType(t),
                                                    size: 16,
                                                    color: Color(
                                                        t.defaultColorValue),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Text(
                                                      'Add ${path.novel.labelForType(t)}'),
                                                ],
                                              ),
                                            ),
                                          )
                                          .toList(),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 8),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.add_rounded,
                                              size: 15,
                                              color: colorScheme.onSurface
                                                  .withOpacity(0.78),
                                            ),
                                            const SizedBox(width: 3),
                                            Text(
                                              'Page',
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w600,
                                                color: colorScheme.onSurface
                                                    .withOpacity(0.82),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'More Page Tools',
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 4),
                                      constraints: const BoxConstraints(
                                          minWidth: 32, minHeight: 32),
                                      icon: Icon(
                                        Icons.more_horiz_rounded,
                                        size: 18,
                                        color: colorScheme.onSurface
                                            .withOpacity(0.72),
                                      ),
                                      onPressed: () => _showMoreToolsSheet(
                                        context,
                                        path.novel,
                                        node,
                                        accent,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                      ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Quiet AI Command Progress / 1-Tap Undo Bar
          if (_rewritingSelection || _lastAiUndoText != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: Color(widget.appState.prefs.themePreset.cardHex)
                    .withOpacity(0.96),
                border: Border(
                  top: BorderSide(color: accent.withOpacity(0.4)),
                ),
              ),
              child: _rewritingSelection
                  ? Row(
                      children: [
                        SizedBox(
                          width: 13,
                          height: 13,
                          child: CircularProgressIndicator(
                              strokeWidth: 1.8, color: accent),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            'Craft AI is analyzing your scene & rewriting...',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: colorScheme.onSurface.withOpacity(0.75),
                            ),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          iconSize: 16,
                          padding: EdgeInsets.zero,
                          constraints:
                              const BoxConstraints(minWidth: 26, minHeight: 26),
                          tooltip: 'Cancel',
                          icon: Icon(Icons.close_rounded,
                              color: colorScheme.onSurface.withOpacity(0.6)),
                          onPressed: () =>
                              setState(() => _rewritingSelection = false),
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        Icon(Icons.psychology_rounded,
                            size: 14, color: accent),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Applied ${_lastAiCommandLabel ?? "Craft AI"}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: colorScheme.onSurface.withOpacity(0.82),
                            ),
                          ),
                        ),
                        if (_lastAiRewrittenText != null)
                          TextButton(
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                            ),
                            onPressed: () => _toggleAiDiffPreview(node),
                            child: Text(
                              _showingOriginalDiff ? 'Show AI' : 'Compare',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: colorScheme.onSurface.withOpacity(0.75),
                              ),
                            ),
                          ),
                        TextButton(
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          onPressed: () => _undoLastAiEdit(node),
                          child: Text(
                            'Undo',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: accent,
                            ),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          iconSize: 16,
                          padding: EdgeInsets.zero,
                          constraints:
                              const BoxConstraints(minWidth: 26, minHeight: 26),
                          icon: Icon(Icons.check_rounded,
                              color: colorScheme.onSurface.withOpacity(0.6)),
                          tooltip: 'Keep',
                          onPressed: () => setState(() {
                            _lastAiUndoText = null;
                            _lastAiUndoSelection = null;
                            _lastAiRewrittenText = null;
                            _lastAiRewrittenSelection = null;
                            _showingOriginalDiff = false;
                            _lastAiCommandLabel = null;
                          }),
                        ),
                      ],
                    ),
            ),

          // Ultra-Clean Story-Aware Live AI Continuation Bar
          if (_liveAiEnabled && (_loadingInlineAi || _inlineSuggestion != null))
            Container(
              padding: const EdgeInsets.fromLTRB(14, 7, 10, 7),
              decoration: BoxDecoration(
                color: Color(widget.appState.prefs.themePreset.cardHex)
                    .withOpacity(0.96),
                border: Border(
                  top: BorderSide(color: accent.withOpacity(0.28)),
                ),
              ),
              child: _loadingInlineAi
                  ? Row(
                      children: [
                        SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(
                              strokeWidth: 1.8, color: accent),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Reading your scene...',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: colorScheme.onSurface.withOpacity(0.6),
                          ),
                        ),
                      ],
                    )
                  : (!_inlineSuggestion!.hasContent &&
                          _inlineSuggestion!.errorMessage != null)
                      ? Row(
                          children: [
                            Icon(Icons.psychology_rounded,
                                size: 14, color: accent),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                _inlineSuggestion!.errorMessage!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: colorScheme.onSurface.withOpacity(0.72),
                                ),
                              ),
                            ),
                            if (_inlineSuggestion!.needsApiKey)
                              TextButton(
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8),
                                ),
                                onPressed: () => CraftAiSheet.show(
                                  context,
                                  appState: widget.appState,
                                  novel: path.novel,
                                  node: node,
                                ),
                                child: Text(
                                  'Setup Key',
                                  style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: accent),
                                ),
                              )
                            else
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                iconSize: 16,
                                tooltip: 'Retry',
                                icon: const Icon(Icons.refresh_rounded),
                                onPressed: () => _triggerInlineAi(node),
                              ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              iconSize: 16,
                              tooltip: 'Dismiss',
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () =>
                                  setState(() => _inlineSuggestion = null),
                            ),
                          ],
                        )
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_inlineSuggestion!.words.isNotEmpty)
                              Row(
                                children: [
                                  Icon(Icons.psychology_rounded,
                                      size: 13, color: accent),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: SizedBox(
                                      height: 28,
                                      child: ListView.separated(
                                        scrollDirection: Axis.horizontal,
                                        itemCount:
                                            _inlineSuggestion!.words.length,
                                        separatorBuilder: (_, __) =>
                                            const SizedBox(width: 6),
                                        itemBuilder: (_, idx) {
                                          final w =
                                              _inlineSuggestion!.words[idx];
                                          return InkWell(
                                            borderRadius:
                                                BorderRadius.circular(14),
                                            onTap: () =>
                                                _insertAtCursor(node, w),
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 10,
                                                      vertical: 4),
                                              decoration: BoxDecoration(
                                                color: colorScheme
                                                    .surfaceContainerHighest
                                                    .withOpacity(0.28),
                                                borderRadius:
                                                    BorderRadius.circular(14),
                                                border: Border.all(
                                                  color: Theme.of(context)
                                                      .dividerColor,
                                                ),
                                              ),
                                              child: Center(
                                                child: Text(
                                                  w,
                                                  style: TextStyle(
                                                    fontSize: 11.5,
                                                    color: colorScheme.onSurface
                                                        .withOpacity(0.88),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    iconSize: 15,
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(
                                        minWidth: 26, minHeight: 26),
                                    tooltip: 'Refresh',
                                    icon: Icon(Icons.refresh_rounded,
                                        color: colorScheme.onSurface
                                            .withOpacity(0.55)),
                                    onPressed: () => _triggerInlineAi(node),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    iconSize: 15,
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(
                                        minWidth: 26, minHeight: 26),
                                    tooltip: 'Hide',
                                    icon: Icon(Icons.close_rounded,
                                        color: colorScheme.onSurface
                                            .withOpacity(0.55)),
                                    onPressed: () => setState(
                                        () => _inlineSuggestion = null),
                                  ),
                                ],
                              ),
                            if (_inlineSuggestion!.nextLine.isNotEmpty) ...[
                              const SizedBox(height: 5),
                              InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () => _insertAtCursor(
                                    node, _inlineSuggestion!.nextLine),
                                child: Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 2),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '↳ ',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: accent,
                                        ),
                                      ),
                                      Expanded(
                                        child: Text(
                                          _inlineSuggestion!.nextLine,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontStyle: FontStyle.italic,
                                            height: 1.35,
                                            color: colorScheme.onSurface
                                                .withOpacity(0.84),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
            ),

          // Compact Editorial Status Footer
          Container(
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            decoration: BoxDecoration(
              color: Theme.of(context).cardTheme.color,
              border: Border(
                top: BorderSide(color: Theme.of(context).dividerColor),
              ),
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Previous Page',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                  icon: Icon(Icons.chevron_left_rounded,
                      size: 18, color: colorScheme.onSurface.withOpacity(0.65)),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    widget.appState.selectAdjacentNode(-1);
                  },
                ),
                ValueListenableBuilder<int>(
                  valueListenable: widget.appState.editorTick,
                  builder: (_, __, ___) => Text(
                    '${node.ownWordCount}w · ${node.totalWordCount}w'
                    '${node.illustrations.isNotEmpty ? ' · ${node.illustrations.length} img' : ''}',
                    style: TextStyle(
                      fontSize: 11,
                      color: colorScheme.onSurface.withOpacity(0.55),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Next Page',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                  icon: Icon(Icons.chevron_right_rounded,
                      size: 18, color: colorScheme.onSurface.withOpacity(0.65)),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    widget.appState.selectAdjacentNode(1);
                  },
                ),
                const Spacer(),
                ValueListenableBuilder<TtsPlaybackState>(
                  valueListenable: widget.appState.tts.stateNotifier,
                  builder: (ctx, ttsState, _) {
                    if (!ttsState.isPlaying && !ttsState.isPreparing) {
                      return const SizedBox.shrink();
                    }
                    final emoColor = Color(ttsState.currentEmotion.colorHex);
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => widget.appState.tts.skipToNext(),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: emoColor.withOpacity(0.18),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: emoColor.withOpacity(0.45)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    ttsState.isPreparing
                                        ? Icons.auto_awesome_rounded
                                        : Icons.graphic_eq_rounded,
                                    size: 11,
                                    color: emoColor,
                                  ),
                                  const SizedBox(width: 4),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(maxWidth: 145),
                                    child: Text(
                                      ttsState.isPreparing
                                          ? 'Casting...'
                                          : '${ttsState.currentSpeaker} · ${ttsState.currentEmotion.label}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: emoColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => widget.appState.tts.stop(),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: accent.withOpacity(0.16),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(Icons.stop_rounded, size: 12, color: accent),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                Icon(
                  Icons.check_circle_outline_rounded,
                  size: 13,
                  color: colorScheme.primary.withOpacity(0.75),
                ),
                const SizedBox(width: 4),
                Text(
                  'Saved',
                  style: TextStyle(
                    fontSize: 11,
                    color: colorScheme.onSurface.withOpacity(0.55),
                  ),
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

class _CornerPillAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final bool highlighted;
  final VoidCallback onTap;

  const _CornerPillAction({
    required this.icon,
    required this.label,
    required this.color,
    this.highlighted = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 2),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: highlighted ? color.withOpacity(0.15) : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: highlighted ? FontWeight.w700 : FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MoreToolTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? subtitle;
  final Color? accent;
  final VoidCallback onTap;

  const _MoreToolTile({
    required this.icon,
    required this.label,
    this.subtitle,
    this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fg = accent ?? cs.onSurface.withOpacity(0.86);
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      leading: Icon(icon, size: 19, color: accent ?? cs.primary),
      title: Text(
        label,
        style: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: cs.onSurface.withOpacity(0.5),
              ),
            ),
      onTap: onTap,
    );
  }
}

class _MarkdownPreviewCard extends StatelessWidget {
  final String text;
  final double fontSize;
  final double lineHeight;
  final Color accent;
  final VoidCallback onExitPreview;

  const _MarkdownPreviewCard({
    required this.text,
    required this.fontSize,
    required this.lineHeight,
    required this.accent,
    required this.onExitPreview,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final clean = text.replaceAll(inlineImageTokenRegex, '').trim();
    final lines = clean.split('\n');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: accent.withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: accent.withOpacity(0.28)),
          ),
          child: Row(
            children: [
              Icon(Icons.menu_book_rounded, size: 15, color: accent),
              const SizedBox(width: 7),
              Text(
                'Markdown Reader Preview',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: accent,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: onExitPreview,
                icon: const Icon(Icons.edit_rounded, size: 14),
                label: const Text('Edit', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ),
        if (clean.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 40),
            child: Text(
              'Nothing to preview yet. Switch back to Edit to write!',
              style: TextStyle(color: cs.onSurface.withOpacity(0.45)),
            ),
          )
        else
          for (final rawLine in lines) _buildMarkdownLine(rawLine, cs),
        const SizedBox(height: 80),
      ],
    );
  }

  Widget _buildMarkdownLine(String rawLine, ColorScheme cs) {
    final line = rawLine.trimRight();
    final trimmed = line.trim();
    if (trimmed.isEmpty) return const SizedBox(height: 10);

    if (trimmed == '---' || trimmed == '***' || trimmed == '* * *') {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Center(
          child: Text(
            '✦   ✦   ✦',
            style: TextStyle(
              fontSize: 12,
              letterSpacing: 4,
              color: accent.withOpacity(0.7),
            ),
          ),
        ),
      );
    }

    if (trimmed.startsWith('### ')) {
      return Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 6),
        child: Text(
          trimmed.substring(4),
          style: TextStyle(
            fontSize: fontSize + 2,
            fontWeight: FontWeight.w700,
            color: cs.onSurface,
          ),
        ),
      );
    }
    if (trimmed.startsWith('## ')) {
      return Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: Text(
          trimmed.substring(3),
          style: TextStyle(
            fontSize: fontSize + 5,
            fontWeight: FontWeight.w800,
            color: cs.onSurface,
          ),
        ),
      );
    }
    if (trimmed.startsWith('# ')) {
      return Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 10),
        child: Text(
          trimmed.substring(2),
          style: TextStyle(
            fontSize: fontSize + 8,
            fontWeight: FontWeight.w900,
            color: accent,
          ),
        ),
      );
    }
    if (trimmed.startsWith('> ')) {
      return Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: accent, width: 3)),
          color: accent.withOpacity(0.06),
        ),
        child: Text.rich(
          TextSpan(
            children: _parseInline(
              trimmed.substring(2),
              TextStyle(
                fontSize: fontSize,
                height: lineHeight,
                fontStyle: FontStyle.italic,
                color: cs.onSurface.withOpacity(0.85),
              ),
            ),
          ),
        ),
      );
    }
    if (trimmed.startsWith('- ') || trimmed.startsWith('* ')) {
      return Padding(
        padding: const EdgeInsets.only(left: 10, bottom: 5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('•  ', style: TextStyle(fontSize: fontSize, color: accent)),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: _parseInline(
                    trimmed.substring(2),
                    TextStyle(fontSize: fontSize, height: lineHeight, color: cs.onSurface),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text.rich(
        TextSpan(
          children: _parseInline(
            line,
            TextStyle(fontSize: fontSize, height: lineHeight, color: cs.onSurface),
          ),
        ),
      ),
    );
  }

  List<InlineSpan> _parseInline(String input, TextStyle base) {
    final spans = <InlineSpan>[];
    final regex = RegExp(r'(\*\*[^*]+\*\*|\*[^*]+\*|`[^`]+`)');
    int last = 0;
    for (final m in regex.allMatches(input)) {
      if (m.start > last) {
        spans.add(TextSpan(text: input.substring(last, m.start), style: base));
      }
      final tok = m.group(0)!;
      if (tok.startsWith('**') && tok.endsWith('**')) {
        spans.add(TextSpan(
          text: tok.substring(2, tok.length - 2),
          style: base.copyWith(fontWeight: FontWeight.w800),
        ));
      } else if (tok.startsWith('*') && tok.endsWith('*')) {
        spans.add(TextSpan(
          text: tok.substring(1, tok.length - 1),
          style: base.copyWith(fontStyle: FontStyle.italic),
        ));
      } else if (tok.startsWith('`') && tok.endsWith('`')) {
        spans.add(TextSpan(
          text: tok.substring(1, tok.length - 1),
          style: base.copyWith(
            fontFamily: 'monospace',
            backgroundColor: accent.withOpacity(0.14),
          ),
        ));
      }
      last = m.end;
    }
    if (last < input.length) {
      spans.add(TextSpan(text: input.substring(last), style: base));
    }
    return spans;
  }
}
