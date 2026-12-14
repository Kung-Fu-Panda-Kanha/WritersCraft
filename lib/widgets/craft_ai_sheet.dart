import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/novel_models.dart';
import '../services/craft_ai_service.dart';
import '../state/app_state.dart';

class _AiTurn {
  final bool isUser;
  final String text;
  const _AiTurn({required this.isUser, required this.text});
}

/// Craft AI Modal Sheet (used inside Editor, Lore Bible, and Studio Tools).
class CraftAiSheet {
  static Future<void> show(
    BuildContext context, {
    required AppState appState,
    NovelProject? novel,
    StoryNode? node,
    String? initialPrompt,
    ValueChanged<String>? onInsertText,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        height: MediaQuery.of(ctx).size.height * 0.88,
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        decoration: BoxDecoration(
          color: Color(appState.prefs.themePreset.cardHex).withOpacity(0.98),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          border: Border.all(
            color: Theme.of(ctx).colorScheme.primary.withOpacity(0.35),
          ),
        ),
        child: CraftAiStudioView(
          appState: appState,
          novel: novel,
          node: node,
          initialPrompt: initialPrompt,
          onInsertText: onInsertText,
          isModal: true,
        ),
      ),
    );
  }
}

/// Reusable Craft AI Studio View — works both as the dedicated Homepage tab
/// (Works | Craft AI | Music) and inside the in-editor modal sheet.
class CraftAiStudioView extends StatefulWidget {
  final AppState appState;
  final NovelProject? novel;
  final StoryNode? node;
  final String? initialPrompt;
  final ValueChanged<String>? onInsertText;
  final bool isModal;

  const CraftAiStudioView({
    super.key,
    required this.appState,
    this.novel,
    this.node,
    this.initialPrompt,
    this.onInsertText,
    this.isModal = false,
  });

  @override
  State<CraftAiStudioView> createState() => _CraftAiStudioViewState();
}

class _CraftAiStudioViewState extends State<CraftAiStudioView> {
  late final TextEditingController _keyCtrl;
  late final TextEditingController _modelCtrl;
  late final TextEditingController _authorsNoteCtrl;
  final TextEditingController _promptCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  bool _showSetup = false;
  bool _showSteering = false;
  bool _useLorebook = true;
  bool _loading = false;
  bool _testingKey = false;
  String? _testStatus;
  bool _testOk = false;
  String? _error;
  String _tone = 'Match Voice';
  String _length = 'Medium';
  String? _selectedProjectId;
  final List<_AiTurn> _history = [];

  static const List<String> _tones = [
    'Match Voice',
    'Poetic',
    'Dramatic',
    'Suspense',
    'Crisp',
  ];

  static const List<String> _lengths = ['Short', 'Medium', 'Rich'];

  NovelProject? get _effectiveNovel {
    if (widget.novel != null) return widget.novel;
    if (_selectedProjectId != null) {
      for (final n in widget.appState.novels) {
        if (n.id == _selectedProjectId) return n;
      }
    }
    return widget.appState.novels.isNotEmpty ? widget.appState.novels.first : null;
  }

  List<(String, String)> _quickTasksForType(WritingProjectType? type) {
    switch (type) {
      case WritingProjectType.poetry:
        return const [
          (
            'Rhyme & Qafiya',
            'Suggest 6 poetic rhyming lines or qafiya/radif ideas matching the exact meter, language, and mood.'
          ),
          (
            'Next Stanza',
            'Write the next stanza continuing this poem naturally in the exact same language and rhythm.'
          ),
          (
            'Deepen Imagery',
            'Enhance the metaphors and sensory imagery while keeping the author\'s soul intact.'
          ),
          (
            'Meter & Flow',
            'Analyze the rhythm, flow, and emotional arc and suggest 3 crisp refinements.'
          ),
        ];
      case WritingProjectType.shortStory:
        return const [
          (
            'Continue Story',
            'Write the next 2-3 vivid paragraphs continuing this short story smoothly.'
          ),
          (
            'Twist Ending',
            'Brainstorm 3 surprising yet earned endings or twists that fit this story.'
          ),
          (
            'Stronger Hook',
            'Sharpen the opening lines so the reader is hooked immediately.'
          ),
          (
            'Show Don\'t Tell',
            'Rewrite 2 key moments with vivid sensory detail instead of telling.'
          ),
        ];
      case WritingProjectType.screenplay:
        return const [
          (
            'Dialogue Punch-Up',
            'Sharpen the dialogue so each character sounds distinct and subtext-rich.'
          ),
          (
            'Next Beat',
            'Write the next screenplay beat using proper INT./EXT. slugline and crisp action.'
          ),
          (
            'Visual Action',
            'Suggest stronger visual storytelling cues to replace exposition.'
          ),
        ];
      case WritingProjectType.journal:
        return const [
          (
            'Deepen Reflection',
            'Offer 4 thoughtful follow-up prompts or reflections based on this entry.'
          ),
          (
            'Polish Prose',
            'Refine clarity and flow while preserving my authentic personal voice.'
          ),
          (
            'Key Insight',
            'Distill the core takeaway or theme into 2-3 memorable lines.'
          ),
        ];
      case WritingProjectType.novel:
      case WritingProjectType.freeform:
      case null:
        return const [
          (
            'Continue Scene',
            'Write the next 2-3 rich paragraphs continuing this scene seamlessly, respecting POV, Author\'s Note, and Lorebook characters.'
          ),
          (
            'Dialogue Polish',
            'Refine dialogue and subtext so every character sounds distinct and alive.'
          ),
          (
            'Plot Twist',
            'Suggest 3 unexpected yet logical plot twists that fit this chapter and the overall novel.'
          ),
          (
            'Deepen Tension',
            'Heighten emotional tension, sensory atmosphere, and pacing.'
          ),
          (
            'Scene Critic',
            'Give a crisp editorial review of this scene: Pacing score (1-10), Tension, Strongest Line, and 2 concrete fixes.'
          ),
          (
            '5-Beat Outline',
            'Generate a tight 5-beat scene/chapter outline continuing from where the draft currently stands.'
          ),
          (
            'Continuity Check',
            'Check this work against its Synopsis and Lorebook for character consistency or plot holes.'
          ),
        ];
    }
  }

  @override
  void initState() {
    super.initState();
    _keyCtrl = TextEditingController(text: widget.appState.prefs.geminiApiKey);
    _modelCtrl = TextEditingController(text: widget.appState.prefs.preferredAiModel);
    _showSetup = widget.appState.prefs.geminiApiKey.trim().isEmpty;
    _authorsNoteCtrl =
        TextEditingController(text: _effectiveNovel?.authorsNote ?? '');
    if (widget.initialPrompt != null && widget.initialPrompt!.isNotEmpty) {
      _promptCtrl.text = widget.initialPrompt!;
    }
  }

  @override
  void dispose() {
    _keyCtrl.dispose();
    _modelCtrl.dispose();
    _authorsNoteCtrl.dispose();
    _promptCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _openAiStudio() async {
    final uri = Uri.parse('https://aistudio.google.com/apikey');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      await Clipboard.setData(
          const ClipboardData(text: 'https://aistudio.google.com/apikey'));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Copied link: https://aistudio.google.com/apikey')),
      );
    }
  }

  Future<void> _runTestKey() async {
    final key = _keyCtrl.text.trim();
    setState(() {
      _testingKey = true;
      _testStatus = null;
    });
    final (ok, msg) = await CraftAiService.testApiKey(key, preferredModel: _modelCtrl.text.trim());
    if (!mounted) return;
    setState(() {
      _testingKey = false;
      _testOk = ok;
      _testStatus = msg;
    });
  }

  Future<void> _runAutoExtractLore() async {
    final apiKey = widget.appState.prefs.geminiApiKey.trim();
    final targetNovel = _effectiveNovel;
    if (apiKey.isEmpty) {
      setState(() {
        _showSetup = true;
        _error = 'Add your free Gemini API key first to auto-extract Lorebook entries.';
      });
      return;
    }
    if (targetNovel == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final extracted = await CraftAiService.extractLoreEntries(
        apiKey: apiKey,
        novel: targetNovel,
        node: widget.node,
      );
      if (!mounted) return;
      if (extracted.isEmpty) {
        setState(() {
          _loading = false;
          _history.add(const _AiTurn(
            isUser: false,
            text: 'No new characters or locations found yet—write a bit more and try again.',
          ));
        });
        return;
      }
      int added = 0;
      for (final e in extracted) {
        final exists = targetNovel.loreEntries
            .any((l) => l.name.toLowerCase() == e.name.toLowerCase());
        if (!exists) {
          widget.appState.addLoreEntry(targetNovel, e);
          added++;
        }
      }
      final summary = extracted
          .map((e) => '• [${e.category}] ${e.name}${e.role.isNotEmpty ? " (${e.role})" : ""}: ${e.traits}')
          .join('\n');
      setState(() {
        _loading = false;
        _history.add(const _AiTurn(isUser: true, text: 'Auto-Extract Lorebook'));
        _history.add(_AiTurn(
          isUser: false,
          text: 'Added $added new ${added == 1 ? "entry" : "entries"} to your Lore Bible:\n\n$summary',
        ));
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _runContinuitySummary() async {
    final apiKey = widget.appState.prefs.geminiApiKey.trim();
    final targetNovel = _effectiveNovel;
    final targetNode = widget.node ??
        (targetNovel != null && targetNovel.nodes.isNotEmpty
            ? targetNovel.nodes.first
            : null);
    if (apiKey.isEmpty) {
      setState(() {
        _showSetup = true;
        _error = 'Add your AI API key first to generate a continuity summary.';
      });
      return;
    }
    if (targetNovel == null || targetNode == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final summary = await CraftAiService.summarizeForContinuity(
        apiKey: apiKey,
        novel: targetNovel,
        node: targetNode,
        preferredModel: widget.appState.prefs.preferredAiModel,
      );
      if (!mounted) return;
      final existing = targetNode.notes.trim();
      final updatedNotes = existing.isEmpty
          ? summary
          : '$existing\n\n--- Continuity ---\n$summary';
      widget.appState.updateNodeMeta(targetNode, notes: updatedNotes);
      setState(() {
        _loading = false;
        _history.add(const _AiTurn(isUser: true, text: 'Save Continuity Summary'));
        _history.add(_AiTurn(
          isUser: false,
          text: 'Saved to "${targetNode.title}" Scene Notes:\n\n$summary',
        ));
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _askCraftAi(String instruction, {String? displayLabel}) async {
    final apiKey = widget.appState.prefs.geminiApiKey.trim();
    if (apiKey.isEmpty) {
      setState(() {
        _showSetup = true;
        _error = 'Add your free Gemini API key first (30-second guide below).';
      });
      return;
    }

    final targetNovel = _effectiveNovel;
    if (targetNovel != null &&
        _authorsNoteCtrl.text.trim() != targetNovel.authorsNote.trim()) {
      targetNovel.authorsNote = _authorsNoteCtrl.text.trim();
      widget.appState.saveNow();
    }

    setState(() {
      _loading = true;
      _error = null;
      _history.add(_AiTurn(isUser: true, text: displayLabel ?? instruction));
    });
    _promptCtrl.clear();

    final recentHistory = _history.length > 1
        ? _history
            .sublist(0, _history.length - 1)
            .reversed
            .take(4)
            .toList()
            .reversed
            .map((t) => '${t.isUser ? "Writer" : "Craft AI"}: ${t.text}')
            .join('\n')
        : '';

    final fullPrompt = StringBuffer()
      ..writeln("You are Craft AI, the literary co-writer inside Writer's Craft.")
      ..writeln('Tone preference: $_tone · Response length: $_length.')
      ..writeln('Match the exact language and script of the writer (Hindi, Urdu, English, Odia, etc.).')
      ..writeln('Deliver clean, ready-to-use writing or concise craft advice without filler.\n')
      ..writeln(CraftAiService.buildProjectContext(
        novel: targetNovel,
        node: widget.node,
        includeLorebook: _useLorebook,
      ))
      ..writeln(recentHistory.isNotEmpty ? '\n--- RECENT CHAT ---\n$recentHistory' : '')
      ..writeln('\n--- REQUEST ---\n$instruction');

    try {
      final aiIndex = _history.length;
      setState(() {
        _history.add(const _AiTurn(isUser: false, text: ''));
      });
      final buf = StringBuffer();
      await for (final chunk in CraftAiService.generateStream(
        apiKey: apiKey,
        prompt: fullPrompt.toString(),
        preferredModel: widget.appState.prefs.preferredAiModel,
      )) {
        if (!mounted) return;
        buf.write(chunk);
        setState(() {
          _history[aiIndex] = _AiTurn(isUser: false, text: buf.toString());
        });
        if (_scrollCtrl.hasClients) {
          _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
        }
      }
      if (buf.isEmpty && mounted) {
        setState(() {
          _history[aiIndex] = const _AiTurn(isUser: false, text: 'No response returned.');
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefs = widget.appState.prefs;
    final cs = Theme.of(context).colorScheme;
    final hasKey = prefs.geminiApiKey.trim().isNotEmpty;
    final targetNovel = _effectiveNovel;
    final quickTasks = _quickTasksForType(targetNovel?.projectType);

    return Column(
      children: [
        if (widget.isModal)
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(top: 10, bottom: 6),
              decoration: BoxDecoration(
                color: cs.onSurface.withOpacity(0.22),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),

        // Clean Header
        Padding(
          padding: EdgeInsets.fromLTRB(20, widget.isModal ? 4 : 12, 12, 8),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: cs.primary.withOpacity(0.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.psychology_rounded, color: cs.primary, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Craft AI Studio',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                    ),
                    Text(
                      targetNovel != null
                          ? 'Context: "${targetNovel.title}" · ${targetNovel.loreEntries.length} lore'
                          : 'Context-aware co-writer · Free BYOK',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: cs.onSurface.withOpacity(0.6),
                      ),
                    ),
                  ],
                ),
              ),
              if (!_showSetup)
                IconButton(
                  tooltip: "Author's Note & Lorebook Steering",
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                  icon: Icon(
                    Icons.tune_rounded,
                    size: 19,
                    color: _showSteering ? cs.primary : null,
                  ),
                  onPressed: () => setState(() => _showSteering = !_showSteering),
                ),
              if (_history.isNotEmpty && !_showSetup)
                IconButton(
                  tooltip: 'Clear Chat',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                  icon: const Icon(Icons.refresh_rounded, size: 19),
                  onPressed: () => setState(() {
                    _history.clear();
                    _error = null;
                  }),
                ),
              TextButton.icon(
                onPressed: () => setState(() => _showSetup = !_showSetup),
                icon: Icon(
                  _showSetup ? Icons.chat_bubble_outline_rounded : Icons.key_rounded,
                  size: 15,
                ),
                label: Text(_showSetup ? 'Studio' : (hasKey ? 'Key ✓' : 'Setup')),
              ),
              if (widget.isModal)
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () => Navigator.pop(context),
                ),
            ],
          ),
        ),
        const Divider(height: 1),

        Expanded(
          child: _showSetup
              ? ListView(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: cs.primary.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: cs.primary.withOpacity(0.35)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.school_outlined, size: 18, color: cs.primary),
                              const SizedBox(width: 8),
                              const Text(
                                'Beginner 30-Second Setup (100% Free)',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          const _GuideStep(
                            num: '1',
                            text: 'Tap "Open Google AI Studio" below and sign in with your Google account.',
                          ),
                          const _GuideStep(
                            num: '2',
                            text: 'Tap "Create API key" (free daily quota — no credit card required).',
                          ),
                          const _GuideStep(
                            num: '3',
                            text: 'Copy the key, paste it below, and tap Save Key.',
                          ),
                          const _GuideStep(
                            num: '4',
                            text: 'Your key stays privately on your device. Clear it anytime to stay 100% offline.',
                          ),
                          const SizedBox(height: 10),
                          FilledButton.tonalIcon(
                            onPressed: _openAiStudio,
                            icon: const Icon(Icons.open_in_new_rounded, size: 16),
                            label: const Text('Open Google AI Studio (Free Key)'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _keyCtrl,
                      onChanged: (_) => setState(() {}),
                      obscureText: true,
                      decoration: InputDecoration(
                        labelText: 'Paste Any AI API Key (Gemini, GPT, Claude, Groq)',
                        hintText: 'Gemini (AIza…), OpenAI (sk-…), Claude (sk-ant-…), or Groq (gsk_…)',
                        prefixIcon: const Icon(Icons.vpn_key_outlined, size: 18),
                        filled: true,
                        fillColor: cs.surfaceContainerHighest.withOpacity(0.26),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (_keyCtrl.text.trim().isNotEmpty) ...[
                      Row(
                        children: [
                          Icon(Icons.verified_outlined, size: 14, color: cs.primary),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Auto-detected: ${CraftAiService.detectProviderName(_keyCtrl.text)} · ${CraftAiService.sessionRequestCount} reqs this session',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: cs.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                    TextField(
                      controller: _modelCtrl,
                      decoration: InputDecoration(
                        labelText: 'Pin Model (Optional — leave blank for Auto)',
                        hintText: CraftAiService.lastUsedModel ?? 'e.g. gemini-3.8-flash, gpt-4o-mini, claude-sonnet-4-5',
                        prefixIcon: const Icon(Icons.memory_rounded, size: 17),
                        isDense: true,
                        filled: true,
                        fillColor: cs.surfaceContainerHighest.withOpacity(0.22),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        if (hasKey) ...[
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () {
                                _keyCtrl.clear();
                                widget.appState.updatePreferences(geminiApiKey: '');
                                setState(() {});
                              },
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.redAccent,
                              ),
                              child: const Text('Clear Key'),
                            ),
                          ),
                          const SizedBox(width: 10),
                        ],
                        Expanded(
                          flex: 2,
                          child: OutlinedButton.icon(
                            onPressed: _testingKey ? null : _runTestKey,
                            icon: _testingKey
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.wifi_tethering_rounded, size: 16),
                            label: Text(_testingKey ? 'Testing...' : 'Test Key'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: FilledButton.icon(
                            onPressed: () {
                              widget.appState.updatePreferences(
                                geminiApiKey: _keyCtrl.text.trim(),
                                preferredAiModel: _modelCtrl.text.trim(),
                              );
                              HapticFeedback.mediumImpact();
                              setState(() {
                                _showSetup = false;
                                _error = null;
                              });
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text('Craft AI key saved on device!')),
                              );
                            },
                            icon: const Icon(Icons.check_rounded, size: 18),
                            label: const Text('Save Key'),
                          ),
                        ),
                      ],
                    ),
                    if (_testStatus != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: (_testOk ? const Color(0xFF10B981) : Colors.redAccent)
                              .withOpacity(0.14),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: (_testOk ? const Color(0xFF10B981) : Colors.redAccent)
                                .withOpacity(0.45),
                          ),
                        ),
                        child: Text(
                          _testStatus!,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: _testOk
                                ? const Color(0xFF10B981)
                                : Colors.redAccent.shade100,
                          ),
                        ),
                      ),
                    ],
                  ],
                )
              : Column(
                  children: [
                    // Optional NovelAI-style Steering Drawer (Project Selector, Author's Note, Lorebook Toggle)
                    if (_showSteering)
                      Container(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                        color: cs.surfaceContainerHighest.withOpacity(0.22),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (widget.novel == null && widget.appState.novels.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: DropdownButtonFormField<String>(
                                  value: targetNovel?.id,
                                  isDense: true,
                                  decoration: InputDecoration(
                                    labelText: 'Active Work Context',
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  items: widget.appState.novels
                                      .map((n) => DropdownMenuItem(
                                            value: n.id,
                                            child: Text('${n.title} (${n.projectType.label})'),
                                          ))
                                      .toList(),
                                  onChanged: (id) {
                                    setState(() {
                                      _selectedProjectId = id;
                                      _authorsNoteCtrl.text =
                                          _effectiveNovel?.authorsNote ?? '';
                                    });
                                  },
                                ),
                              ),
                            TextField(
                              controller: _authorsNoteCtrl,
                              maxLines: 2,
                              decoration: InputDecoration(
                                labelText: "Author's Note (NovelAI Style Steering)",
                                hintText: 'e.g., Lyrical, slow-burn, sensory-rich, Urdu/Hindi imagery',
                                isDense: true,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onChanged: (v) {
                                if (targetNovel != null) {
                                  targetNovel.authorsNote = v.trim();
                                }
                              },
                            ),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                              title: const Text('Inject Lorebook & Outline Context',
                                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                              value: _useLorebook,
                              onChanged: (v) => setState(() => _useLorebook = v),
                            ),
                          ],
                        ),
                      ),

                    // Format-Specific Quick Tasks + Tone/Length Strip
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            height: 36,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: quickTasks.length + 2,
                              separatorBuilder: (_, __) => const SizedBox(width: 6),
                              itemBuilder: (_, i) {
                                if (i == quickTasks.length) {
                                  return ActionChip(
                                    avatar: Icon(Icons.menu_book_rounded,
                                        size: 13, color: cs.primary),
                                    label: const Text('Auto-Lore',
                                        style: TextStyle(fontSize: 11.5)),
                                    onPressed: _loading ? null : _runAutoExtractLore,
                                  );
                                }
                                if (i == quickTasks.length + 1) {
                                  return ActionChip(
                                    avatar: Icon(Icons.summarize_outlined,
                                        size: 13, color: cs.primary),
                                    label: const Text('Continuity',
                                        style: TextStyle(fontSize: 11.5)),
                                    onPressed: _loading ? null : _runContinuitySummary,
                                  );
                                }
                                final t = quickTasks[i];
                                return ActionChip(
                                  avatar: Icon(Icons.bolt_rounded,
                                      size: 13, color: cs.primary),
                                  label: Text(t.$1,
                                      style: const TextStyle(fontSize: 11.5)),
                                  onPressed: _loading
                                      ? null
                                      : () => _askCraftAi(t.$2, displayLabel: t.$1),
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: SizedBox(
                                  height: 30,
                                  child: ListView(
                                    scrollDirection: Axis.horizontal,
                                    children: [
                                      for (final tn in _tones)
                                        Padding(
                                          padding: const EdgeInsets.only(right: 5),
                                          child: ChoiceChip(
                                            visualDensity: VisualDensity.compact,
                                            label: Text(tn,
                                                style: const TextStyle(fontSize: 10)),
                                            selected: _tone == tn,
                                            showCheckmark: false,
                                            onSelected: (_) =>
                                                setState(() => _tone = tn),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              DropdownButton<String>(
                                value: _length,
                                isDense: true,
                                underline: const SizedBox.shrink(),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: cs.primary,
                                ),
                                items: _lengths
                                    .map((l) => DropdownMenuItem(
                                          value: l,
                                          child: Text(l),
                                        ))
                                    .toList(),
                                onChanged: (v) {
                                  if (v != null) setState(() => _length = v);
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),

                    // Conversation Feed
                    Expanded(
                      child: _history.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(
                                  targetNovel != null
                                      ? 'Tap any quick action above or ask Craft AI about "${targetNovel.title}" — it uses your Author\'s Note, Synopsis, and Lorebook automatically.'
                                      : 'Tap any quick action above or ask Craft AI to brainstorm poems, characters, or plot twists.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 13,
                                    height: 1.5,
                                    color: cs.onSurface.withOpacity(0.55),
                                  ),
                                ),
                              ),
                            )
                          : ListView.builder(
                              controller: _scrollCtrl,
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                              itemCount: _history.length,
                              itemBuilder: (_, i) {
                                final turn = _history[i];
                                if (turn.isUser) {
                                  return Align(
                                    alignment: Alignment.centerRight,
                                    child: Container(
                                      margin: const EdgeInsets.only(bottom: 10, left: 48),
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 13, vertical: 9),
                                      decoration: BoxDecoration(
                                        color: cs.primary.withOpacity(0.18),
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(
                                            color: cs.primary.withOpacity(0.4)),
                                      ),
                                      child: Text(
                                        turn.text,
                                        style: const TextStyle(
                                            fontSize: 12.5, fontWeight: FontWeight.w600),
                                      ),
                                    ),
                                  );
                                }
                                return Container(
                                  margin: const EdgeInsets.only(bottom: 12),
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: cs.surfaceContainerHighest.withOpacity(0.24),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(color: Theme.of(context).dividerColor),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      SelectableText(
                                        turn.text,
                                        style: const TextStyle(fontSize: 13.5, height: 1.55),
                                      ),
                                      const SizedBox(height: 10),
                                      Row(
                                        children: [
                                          OutlinedButton.icon(
                                            onPressed: () {
                                              Clipboard.setData(
                                                  ClipboardData(text: turn.text));
                                              ScaffoldMessenger.of(context).showSnackBar(
                                                const SnackBar(
                                                    content: Text('Copied Craft AI text!')),
                                              );
                                            },
                                            icon: const Icon(Icons.copy_rounded, size: 14),
                                            label: const Text('Copy',
                                                style: TextStyle(fontSize: 12)),
                                          ),
                                          if (widget.onInsertText != null) ...[
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: FilledButton.icon(
                                                onPressed: () {
                                                  widget.onInsertText!(turn.text);
                                                  Navigator.pop(context);
                                                },
                                                icon: const Icon(Icons.add_rounded, size: 15),
                                                label: const Text('Insert at Cursor',
                                                    style: TextStyle(fontSize: 12)),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                    ),

                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.redAccent.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color: Colors.redAccent.withOpacity(0.4)),
                          ),
                          child: Text(
                            _error!,
                            style: const TextStyle(
                                fontSize: 12, color: Colors.redAccent),
                          ),
                        ),
                      ),

                    // Input Bar — flush above the bottom dock and smoothly keyboard-aware
                    Container(
                      padding: EdgeInsets.fromLTRB(
                          14, 8, 14, widget.isModal ? 14 : 8),
                      decoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(
                            color: cs.outlineVariant.withOpacity(0.2),
                          ),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _promptCtrl,
                              minLines: 1,
                              maxLines: 4,
                              textInputAction: TextInputAction.send,
                              decoration: InputDecoration(
                                hintText: 'Ask Craft AI anything...',
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 11,
                                ),
                                filled: true,
                                fillColor: cs.surfaceContainerHighest
                                    .withOpacity(0.32),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              onSubmitted: (v) {
                                if (v.trim().isNotEmpty && !_loading) {
                                  _askCraftAi(v.trim());
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filled(
                            onPressed: _loading
                                ? null
                                : () {
                                    if (_promptCtrl.text.trim().isNotEmpty) {
                                      _askCraftAi(_promptCtrl.text.trim());
                                    }
                                  },
                            icon: _loading
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2, color: Colors.black),
                                  )
                                : const Icon(Icons.send_rounded, size: 18),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _GuideStep extends StatelessWidget {
  final String num;
  final String text;

  const _GuideStep({required this.num, required this.text});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 10,
            backgroundColor: cs.primary,
            child: Text(
              num,
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: Colors.black,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 12, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}
