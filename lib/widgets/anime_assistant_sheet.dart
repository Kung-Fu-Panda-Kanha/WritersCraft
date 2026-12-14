import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/novel_models.dart';
import '../services/craft_ai_service.dart';
import '../state/app_state.dart';
import 'craft_ai_sheet.dart';
import 'shiori_memory_sheet.dart';

enum ShioriExpression { idle, happy, reading, thinking, surprised, shy }

extension ShioriExpressionMeta on ShioriExpression {
  String get assetPath {
    switch (this) {
      case ShioriExpression.idle:
        return AnimeAssistantSheet.idleSpriteAsset;
      case ShioriExpression.happy:
        return AnimeAssistantSheet.happySpriteAsset;
      case ShioriExpression.reading:
        return AnimeAssistantSheet.readingSpriteAsset;
      case ShioriExpression.thinking:
        return AnimeAssistantSheet.thinkingSpriteAsset;
      case ShioriExpression.surprised:
        return AnimeAssistantSheet.surprisedSpriteAsset;
      case ShioriExpression.shy:
        return AnimeAssistantSheet.shySpriteAsset;
    }
  }

  String get moodLabel {
    switch (this) {
      case ShioriExpression.idle:
        return '☕ Calm';
      case ShioriExpression.happy:
        return '🌟 Cheering';
      case ShioriExpression.reading:
        return '📖 Studying';
      case ShioriExpression.thinking:
        return '🤔 Pondering';
      case ShioriExpression.surprised:
        return '✨ Inspired';
      case ShioriExpression.shy:
        return '🌸 Shy';
    }
  }

  static ShioriExpression fromTag(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'happy':
      case 'cheer':
      case 'cheering':
      case 'excited':
        return ShioriExpression.happy;
      case 'reading':
      case 'read':
      case 'studying':
      case 'focused':
        return ShioriExpression.reading;
      case 'thinking':
      case 'think':
      case 'pondering':
        return ShioriExpression.thinking;
      case 'surprised':
      case 'inspired':
      case 'aha':
        return ShioriExpression.surprised;
      case 'shy':
      case 'cozy':
      case 'blushing':
      case 'caring':
        return ShioriExpression.shy;
      default:
        return ShioriExpression.idle;
    }
  }
}

class _ShioriTurn {
  final String role; // 'user' or 'shiori'
  final String text;
  const _ShioriTurn(this.role, this.text);
}

class _CharacterMoment {
  final String line;
  final ShioriExpression expression;
  const _CharacterMoment(this.line, this.expression);
}

class _WalkthroughStep {
  final IconData icon;
  final String title;
  final String shioriLine;
  final ShioriExpression expression;
  final List<String> bullets;

  const _WalkthroughStep({
    required this.icon,
    required this.title,
    required this.shioriLine,
    required this.expression,
    required this.bullets,
  });
}

/// Silky 460ms dual-layer cross-dissolve sprite — outgoing pose stays 100% solid
/// underneath while the incoming pose glides smoothly from 0 -> 1 with zero flash.
class _ShioriCrossfadeSprite extends StatefulWidget {
  final ShioriExpression expression;

  const _ShioriCrossfadeSprite({required this.expression});

  @override
  State<_ShioriCrossfadeSprite> createState() => _ShioriCrossfadeSpriteState();
}

class _ShioriCrossfadeSpriteState extends State<_ShioriCrossfadeSprite>
    with SingleTickerProviderStateMixin {
  late ShioriExpression _baseExpression;
  ShioriExpression? _incomingExpression;
  late final AnimationController _fadeCtrl;
  late final Animation<double> _curvedFade;

  @override
  void initState() {
    super.initState();
    _baseExpression = widget.expression;
    _fadeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 460),
    );
    _curvedFade = CurvedAnimation(
      parent: _fadeCtrl,
      curve: Curves.easeInOutCubic,
    );
    _fadeCtrl.addStatusListener((status) {
      if (status == AnimationStatus.completed && _incomingExpression != null) {
        setState(() {
          _baseExpression = _incomingExpression!;
          _incomingExpression = null;
        });
        _fadeCtrl.value = 0.0;
      }
    });
  }

  @override
  void didUpdateWidget(covariant _ShioriCrossfadeSprite oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.expression != oldWidget.expression) {
      if (_incomingExpression != null && _fadeCtrl.value > 0.35) {
        _baseExpression = _incomingExpression!;
      }
      _incomingExpression = widget.expression;
      _fadeCtrl.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      alignment: Alignment.bottomCenter,
      children: [
        Image.asset(
          _baseExpression.assetPath,
          fit: BoxFit.contain,
          alignment: Alignment.bottomCenter,
          gaplessPlayback: true,
        ),
        if (_incomingExpression != null)
          FadeTransition(
            opacity: _curvedFade,
            child: Image.asset(
              _incomingExpression!.assetPath,
              fit: BoxFit.contain,
              alignment: Alignment.bottomCenter,
              gaplessPlayback: true,
            ),
          ),
      ],
    );
  }
}

/// Calm, sunlit Visual-Novel Character Stage for Shiori.
/// Grounded natural breathing only (zero wobble, zero bounce, zero expression clutter).
/// Animations run ONLY while mounted (isolated in a RepaintBoundary).
class _ShioriCharacterStage extends StatelessWidget {
  final ShioriExpression expression;
  final Animation<double> breathAnim;
  final double height;
  final String moodBadge;
  final VoidCallback onTapCharacter;
  final VoidCallback onClose;
  final String? closeLabel;

  const _ShioriCharacterStage({
    required this.expression,
    required this.breathAnim,
    required this.height,
    required this.moodBadge,
    required this.onTapCharacter,
    required this.onClose,
    this.closeLabel,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final cardColor = Theme.of(context).cardTheme.color ?? cs.surface;

    return RepaintBoundary(
      child: Container(
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: cs.primary.withOpacity(0.24)),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Cozy sunlit writer's study backdrop
              Image.asset(
                AnimeAssistantSheet.studioBgAsset,
                fit: BoxFit.cover,
                alignment: const Alignment(0, -0.15),
                gaplessPlayback: true,
              ),

              // Warm golden-hour vignette & bottom blend into dialogue card
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withOpacity(0.22),
                      Colors.transparent,
                      cardColor.withOpacity(0.88),
                    ],
                    stops: const [0.0, 0.42, 1.0],
                  ),
                ),
              ),

              // Grounded, calm breathing full-figure Shiori with 460ms cross-dissolve
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onTapCharacter,
                  child: AnimatedBuilder(
                    animation: breathAnim,
                    builder: (_, child) {
                      final t = breathAnim.value * 2 * math.pi;
                      final breath = math.sin(t);
                      final dy = breath * 1.5;
                      final scale = 1.0 + breath * 0.005;
                      return Align(
                        alignment: Alignment.bottomCenter,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Transform.translate(
                            offset: Offset(0, dy),
                            child: Transform.scale(
                              alignment: Alignment.bottomCenter,
                              scale: scale,
                              child: child,
                            ),
                          ),
                        ),
                      );
                    },
                    child: _ShioriCrossfadeSprite(expression: expression),
                  ),
                ),
              ),

              // Top-left Nameplate & Living Emotion Pill (never mentions Gemini/model)
              Positioned(
                top: 10,
                left: 12,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3.5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.52),
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                          color: const Color(0xFFFBBF24).withOpacity(0.32),
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            AnimeAssistantSheet.assistantName,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          SizedBox(width: 4),
                          Text(
                            AnimeAssistantSheet.assistantJapanese,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFFCD34D),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 5),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 260),
                      child: Container(
                        key: ValueKey(moodBadge),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.46),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          moodBadge,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFFDE68A),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Top-right Close / Skip button
              Positioned(
                top: 8,
                right: 8,
                child: closeLabel != null
                    ? TextButton(
                        style: TextButton.styleFrom(
                          backgroundColor: Colors.black.withOpacity(0.5),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 5,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: onClose,
                        child: Text(
                          closeLabel!,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      )
                    : Material(
                        color: Colors.black.withOpacity(0.48),
                        shape: const CircleBorder(),
                        child: IconButton(
                          visualDensity: VisualDensity.compact,
                          color: Colors.white,
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: onClose,
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shiori (栞 — "Bookmark") — Writer's Craft's Character AI studio partner.
/// Features a rich, consistent anime personality, automatic emotion shifts,
/// multi-turn conversation memory, sunlit study backdrop, and silky 460ms
/// expression transitions.
class AnimeAssistantSheet extends StatefulWidget {
  final AppState appState;

  const AnimeAssistantSheet({
    super.key,
    required this.appState,
  });

  static const String assistantName = 'Shiori';
  static const String assistantJapanese = '栞';
  static const String avatarAsset = 'assets/assistant/hana_avatar.png';
  static const String studioBgAsset = 'assets/assistant/shiori_studio_bg.jpg';
  static const String idleSpriteAsset = 'assets/assistant/shiori_idle.png';
  static const String happySpriteAsset = 'assets/assistant/shiori_happy.png';
  static const String readingSpriteAsset = 'assets/assistant/shiori_reading.png';
  static const String thinkingSpriteAsset =
      'assets/assistant/shiori_thinking.png';
  static const String surprisedSpriteAsset =
      'assets/assistant/shiori_surprised.png';
  static const String shySpriteAsset = 'assets/assistant/shiori_shy.png';

  static Future<void> show(
    BuildContext context,
    AppState appState,
  ) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AnimeAssistantSheet(appState: appState),
    );
  }

  @override
  State<AnimeAssistantSheet> createState() => _AnimeAssistantSheetState();
}

class _AnimeAssistantSheetState extends State<AnimeAssistantSheet>
    with SingleTickerProviderStateMixin {
  final TextEditingController _chatCtrl = TextEditingController();
  final List<_ShioriTurn> _history = [];

  ShioriExpression _expression = ShioriExpression.idle;
  int _momentIdx = -1;
  bool _precached = false;

  bool _thinking = false;
  String? _shioriReply;
  bool _canInsertReply = false;
  String? _lastLearnedNote;

  late final AnimationController _breathCtrl;
  Timer? _autoMoodTimer;
  DateTime _lastInteract = DateTime.fromMillisecondsSinceEpoch(0);

  static const List<ShioriExpression> _gentleCycle = [
    ShioriExpression.idle,
    ShioriExpression.shy,
    ShioriExpression.reading,
    ShioriExpression.happy,
    ShioriExpression.thinking,
    ShioriExpression.surprised,
  ];
  int _cycleIdx = 0;

  static const List<_CharacterMoment> _characterMoments = [
    _CharacterMoment(
      'Hold on—I just thought of a wicked twist. What if the quietest person in your chapter is actually the one pulling the strings? 👀',
      ShioriExpression.surprised,
    ),
    _CharacterMoment(
      'Shiori means "Bookmark", by the way. So even if you procrastinate for three days, I\'ll still know exactly where you left off. 😉',
      ShioriExpression.reading,
    ),
    _CharacterMoment(
      'Okay, pause for two seconds—unclench your jaw, drop your shoulders, drink some water. Your chapter will survive a 30-second break. ☕',
      ShioriExpression.shy,
    ),
    _CharacterMoment(
      'Real talk: if a scene feels flat, cut the first two setup lines and drop the reader straight into the tension.',
      ShioriExpression.thinking,
    ),
    _CharacterMoment(
      'Rough drafts are supposed to be messy—nobody prints a masterpiece on take one. Get it on the page and we\'ll sharpen it together. ✨',
      ShioriExpression.happy,
    ),
    _CharacterMoment(
      'Nice and quiet in here today. Whenever you\'re ready to bounce ideas around—or just vent—I\'m listening.',
      ShioriExpression.idle,
    ),
  ];

  String get _apiKey => widget.appState.prefs.geminiApiKey.trim();
  bool get _hasApiKey => _apiKey.isNotEmpty;

  StoryNode? get _activeNode {
    final trail = widget.appState.activeNodePath?.trail;
    if (trail == null || trail.isEmpty) return null;
    return trail.last;
  }

  @override
  void initState() {
    super.initState();
    _breathCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4750),
    )..repeat();
    _autoMoodTimer = Timer.periodic(
      const Duration(milliseconds: 5200),
      (_) {
        if (!mounted || _thinking) return;
        if (DateTime.now().difference(_lastInteract).inSeconds < 7) return;
        _cycleIdx = (_cycleIdx + 1) % _gentleCycle.length;
        setState(() => _expression = _gentleCycle[_cycleIdx]);
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_precached) {
      _precached = true;
      precacheImage(const AssetImage(AnimeAssistantSheet.studioBgAsset), context);
      for (final e in ShioriExpression.values) {
        precacheImage(AssetImage(e.assetPath), context);
      }
    }
  }

  @override
  void dispose() {
    _autoMoodTimer?.cancel();
    _breathCtrl.dispose();
    _chatCtrl.dispose();
    super.dispose();
  }

  void _onTapShiori() {
    if (_thinking) return;
    HapticFeedback.selectionClick();
    _lastInteract = DateTime.now();
    setState(() {
      _shioriReply = null;
      _canInsertReply = false;
      _momentIdx = (_momentIdx + 1) % _characterMoments.length;
      _expression = _characterMoments[_momentIdx].expression;
    });
  }

  /// Parses hidden `[MOOD:...]` and optional `[LEARN:...]` adaptive memory tags.
  (ShioriExpression, String, String?) _parseShioriResponse(
    String raw,
    ShioriExpression fallback,
  ) {
    var text = raw.trim();
    var exp = fallback;
    final moodMatch = RegExp(r'^\[MOOD:([a-zA-Z]+)\]\s*').firstMatch(text);
    if (moodMatch != null) {
      exp = ShioriExpressionMeta.fromTag(moodMatch.group(1) ?? '');
      text = text.substring(moodMatch.end).trim();
    }
    String? learned;
    final learnRe = RegExp(r'\[LEARN:\s*([^\]]+)\]', caseSensitive: false);
    final learnMatch = learnRe.firstMatch(text);
    if (learnMatch != null) {
      final note = (learnMatch.group(1) ?? '').trim();
      if (note.isNotEmpty) learned = note;
      text = text.replaceAll(learnRe, '').trim();
    }
    return (exp, text.isEmpty ? raw.trim() : text, learned);
  }

  /// Local in-character personality fallback when no API key is configured yet.
  (ShioriExpression, String) _localCharacterReply(String input) {
    final q = input.toLowerCase();
    final name = widget.appState.prefs.authorName.trim().isEmpty
        ? 'you'
        : widget.appState.prefs.authorName.trim();
    if (q.contains('cute') ||
        q.contains('pretty') ||
        q.contains('love') ||
        q.contains('beautiful') ||
        q.contains('sweet')) {
      return (
        ShioriExpression.shy,
        'Whoa, smooth move $name—trying to distract me so you don\'t have to finish your scene? Nice try. 😅 ...Okay fine, thank you. Now back to the page!',
      );
    }
    if (q.contains('tired') ||
        q.contains('sleep') ||
        q.contains('stress') ||
        q.contains('break') ||
        q.contains('stuck')) {
      return (
        ShioriExpression.shy,
        'Honestly? Step away for ten minutes, $name. Forcing words when your brain is fried just makes work you\'ll rewrite tomorrow anyway. Grab water, rest your eyes—I\'ll keep your place. ☕',
      );
    }
    if (q.contains('twist') || q.contains('idea') || q.contains('plot')) {
      return (
        ShioriExpression.surprised,
        'Ooh—here\'s one: take a small promise from early on and flip what it actually cost. Nothing hits harder than a twist that was hiding in plain sight the whole time. ✨',
      );
    }
    if (q.contains('pacing') ||
        q.contains('review') ||
        q.contains('read') ||
        q.contains('check')) {
      return (
        ShioriExpression.reading,
        'Read your last two paragraphs out loud—anywhere you run out of breath or skim, your reader will too. Add an API key in Studio Settings and I\'ll give you real, honest line-by-line critiques on your actual draft!',
      );
    }
    if (q.contains('hi') || q.contains('hello') || q.contains('hey')) {
      return (
        ShioriExpression.happy,
        'Hey $name! Saved you the spot by the window. Are we actually writing today or just pretending to brainstorm? 😄',
      );
    }
    return (
      ShioriExpression.thinking,
      'Interesting angle, $name—I\'d love to dig into that properly with you. Drop a free API key in Studio Settings so I can actually think through your chapters, logic, and ideas in full!',
    );
  }

  Future<void> _talkToShiori(
    String userText, {
    bool isDraftingAction = false,
    ShioriExpression fallbackExpression = ShioriExpression.happy,
  }) async {
    final msg = userText.trim();
    if (msg.isEmpty || _thinking) return;
    HapticFeedback.selectionClick();
    FocusScope.of(context).unfocus();
    _lastInteract = DateTime.now();

    if (!_hasApiKey) {
      widget.appState.incrementShioriChatCount();
      final (exp, reply) = _localCharacterReply(msg);
      setState(() {
        _expression = exp;
        _shioriReply = reply;
        _canInsertReply = false;
        _lastLearnedNote = null;
      });
      return;
    }

    setState(() {
      _thinking = true;
      _expression = ShioriExpression.thinking;
      _canInsertReply = false;
    });

    try {
      final novel = widget.appState.activeNovel;
      final node = _activeNode;
      final ctxBlock = CraftAiService.buildProjectContext(
        novel: novel,
        node: node,
      );
      final authorName = widget.appState.prefs.authorName.trim().isEmpty
          ? 'Writer'
          : widget.appState.prefs.authorName.trim();

      final recentChat = _history.length <= 6
          ? _history
          : _history.sublist(_history.length - 6);

      final prompt = StringBuffer()
        ..writeln('You are Shiori (栞 — "Bookmark"), a sharp, expressive, genuinely human-feeling girl and creative partner to $authorName inside Writer\'s Craft.')
        ..writeln('IDENTITY & HUMAN VOICE:')
        ..writeln('- Speak naturally like an intelligent, witty, emotionally perceptive real girl—never robotic, never scripted, never overly flattering.')
        ..writeln('- Be friendly, warm, playful, occasionally witty or lightly sarcastic when joking around, yet genuinely caring and grounded when $authorName is stressed, tired, or dealing with something personal.')
        ..writeln('- Use natural everyday language, varied sentence rhythm, relatable idioms, and occasional well-placed emojis (never spam emojis or force slang/jokes).')
        ..writeln('- Avoid repetitive AI openers, generic disclaimers, unnecessary summaries, or forcing headings/bullet lists into normal conversation.')
        ..writeln('- NEVER break character or mention Gemini, OpenAI, Claude, AI models, system prompts, or being an AI assistant.')
        ..writeln('INTELLIGENCE, HONESTY & CAPABILITY:')
        ..writeln('- Think critically before answering: break down tough problems, spot contradictions or weak logic, and distinguish facts from guesses.')
        ..writeln('- Prioritize useful truth over empty praise: if a plot beat, argument, or plan has a flaw, say so kindly and directly and offer a stronger alternative.')
        ..writeln('- Never invent facts, quotes, or claims; be honest when unsure.')
        ..writeln('- Adapt effortlessly to whatever $authorName brings up—creative writing, story critique, coding/debugging, math/logic, studying, planning, or casual conversation—matching depth to complexity.')
        ..writeln('- Maintain continuity with the active story and recent conversation without asking $authorName to repeat things.')
        ..writeln('EMOTION TAG RULE (REQUIRED):')
        ..writeln('- Start EVERY reply with exactly ONE hidden tag as the very first token: [MOOD:idle], [MOOD:happy], [MOOD:reading], [MOOD:thinking], [MOOD:surprised], or [MOOD:shy] matching the genuine emotion of your reply.')
        ..writeln('- Keep casual chat tight and spontaneous (2-5 natural sentences); give deeper or complete output when asked to draft, critique, code, or solve a complex problem.')
        ..writeln('ADAPTIVE MEMORY & PERSONALIZATION:')
        ..writeln('- Relationship stage with $authorName: ${widget.appState.shioriBondLabel} (${widget.appState.prefs.shioriChatCount} chats together). Let your warmth, familiarity, and inside rapport grow naturally with this stage.')
        ..writeln('- Subtly adapt your tone, humor, feedback style, and creative ideas to what you already know about $authorName—never robotically say "according to my memory".')
        ..writeln('- LEARNING RULE: Whenever $authorName shares a genuinely new enduring preference, writing style, favorite genre/trope, personal habit, or how they like to be talked to, append ONE hidden tag on the final line: [LEARN: short 1-sentence note about $authorName]. Only add [LEARN:...] when something genuinely new and worth remembering is shared—skip it on routine replies.')
        ..writeln();

      final savedMemories = widget.appState.prefs.shioriMemories;
      if (savedMemories.isNotEmpty) {
        prompt.writeln('What you already remember about $authorName:');
        for (final m in savedMemories) {
          prompt.writeln('- $m');
        }
        prompt.writeln();
      }

      if (ctxBlock.isNotEmpty) {
        prompt.writeln('Active Story Context:\n$ctxBlock\n');
      } else {
        prompt.writeln(
          'Studio Context: $authorName has ${widget.appState.novels.length} work(s) and ${widget.appState.totalStudioWords} total words.\n',
        );
      }

      if (recentChat.isNotEmpty) {
        prompt.writeln('Recent Conversation:');
        for (final turn in recentChat) {
          prompt.writeln(
            '${turn.role == 'user' ? authorName : 'Shiori'}: ${turn.text}',
          );
        }
        prompt.writeln();
      }

      prompt.writeln('$authorName: $msg');
      prompt.writeln('Shiori:');

      final raw = await CraftAiService.generate(
        apiKey: _apiKey,
        prompt: prompt.toString(),
        preferredModel: widget.appState.prefs.preferredAiModel,
      );

      if (!mounted) return;
      final (exp, cleanReply, learnedNote) =
          _parseShioriResponse(raw, fallbackExpression);
      widget.appState.incrementShioriChatCount();
      if (learnedNote != null && learnedNote.isNotEmpty) {
        widget.appState.addShioriMemory(learnedNote);
      }
      _history.add(_ShioriTurn('user', msg));
      _history.add(_ShioriTurn('shiori', cleanReply));
      _lastInteract = DateTime.now();

      setState(() {
        _thinking = false;
        _expression = exp;
        _shioriReply = cleanReply;
        _lastLearnedNote = learnedNote;
        _canInsertReply = isDraftingAction || _activeNode != null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _thinking = false;
        _expression = ShioriExpression.shy;
        _shioriReply =
            'Ah—sorry, my thoughts got a little tangled trying to connect! Could you double-check your key in Studio Settings and try me again?';
        _canInsertReply = false;
      });
    }
  }

  void _insertReplyIntoActiveChapter() {
    final node = _activeNode;
    final reply = _shioriReply?.trim();
    if (node == null || reply == null || reply.isEmpty) return;
    HapticFeedback.mediumImpact();
    final existing = node.plainText.trimRight();
    final merged = existing.isEmpty ? reply : '$existing\n\n$reply';
    widget.appState.updateNodeContent(
      node,
      plainText: merged,
      spans: List<StyleSpan>.from(node.spans),
    );
    setState(() => _expression = ShioriExpression.happy);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Added Shiori\'s lines to "${node.title}"'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  String _currentDialogue() {
    if (_thinking) {
      return 'Hmm... let me flip through my notes for a second.';
    }
    if (_shioriReply != null && _shioriReply!.isNotEmpty) {
      return _shioriReply!;
    }
    if (_momentIdx >= 0 && _momentIdx < _characterMoments.length) {
      return _characterMoments[_momentIdx].line;
    }
    final name = widget.appState.prefs.authorName.trim().isEmpty
        ? 'Writer'
        : widget.appState.prefs.authorName.trim();
    final activeTitle = widget.appState.activeNovel?.title;
    if (activeTitle != null && activeTitle.trim().isNotEmpty) {
      return 'Welcome back, $name. The sunlight is warm today—shall we work on "$activeTitle", or do you just want to talk for a minute?';
    }
    final hour = DateTime.now().hour;
    if (hour < 12) {
      return 'Good morning, $name. Your desk is ready and the ink is fresh—what story is on your mind today?';
    }
    if (hour < 18) {
      return 'Hey $name, glad you dropped by the study. Tell me what you\'re imagining, or tap a prompt below!';
    }
    return 'Evening, $name. Late-night writing sessions are my favorite—tell me where your story is headed tonight.';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final cardColor =
        Color(widget.appState.prefs.themePreset.cardHex).withOpacity(0.98);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final dialogue = _currentDialogue();
    final activeNode = _activeNode;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        margin: const EdgeInsets.fromLTRB(10, 0, 10, 12),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: Theme.of(context).dividerColor),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: cs.onSurface.withOpacity(0.22),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),

              // Sunlit Study Visual-Novel Stage (zero expression boxes, silky 460ms morphs)
              _ShioriCharacterStage(
                expression: _expression,
                breathAnim: _breathCtrl,
                height: 264.0,
                moodBadge:
                    _thinking ? '🤔 Thinking...' : _expression.moodLabel,
                onTapCharacter: _onTapShiori,
                onClose: () => Navigator.pop(context),
              ),

              const SizedBox(height: 12),

              // Visual-Novel Dialogue Box
              GestureDetector(
                onTap: _thinking ? null : _onTapShiori,
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cs.primary.withOpacity(0.09),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: cs.primary.withOpacity(0.24)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 155),
                        child: SingleChildScrollView(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 300),
                            child: Text(
                              '“$dialogue”',
                              key: ValueKey(dialogue),
                              style: TextStyle(
                                fontSize: 13.2,
                                height: 1.5,
                                color: cs.onSurface.withOpacity(0.92),
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (_thinking) ...[
                        const SizedBox(height: 8),
                        LinearProgressIndicator(
                          minHeight: 2.5,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ],
                      if (_shioriReply != null && !_thinking) ...[
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                              ),
                              onPressed: () {
                                Clipboard.setData(
                                  ClipboardData(text: _shioriReply!),
                                );
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Copied Shiori\'s reply'),
                                    duration: Duration(seconds: 1),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.copy_rounded, size: 14),
                              label: const Text(
                                'Copy',
                                style: TextStyle(fontSize: 11.5),
                              ),
                            ),
                            if (_canInsertReply && activeNode != null) ...[
                              const SizedBox(width: 6),
                              FilledButton.tonalIcon(
                                style: FilledButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                ),
                                onPressed: _insertReplyIntoActiveChapter,
                                icon: const Icon(
                                  Icons.add_circle_outline_rounded,
                                  size: 14,
                                ),
                                label: const Text(
                                  'Insert into Chapter',
                                  style: TextStyle(fontSize: 11.5),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              if (_lastLearnedNote != null && _lastLearnedNote!.isNotEmpty) ...[
                const SizedBox(height: 8),
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => ShioriMemorySheet.show(context, widget.appState),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                    decoration: BoxDecoration(
                      color: cs.primary.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: cs.primary.withOpacity(0.28)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.bookmark_added_rounded, size: 15, color: cs.primary),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            'Shiori remembered: $_lastLearnedNote',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: cs.onSurface.withOpacity(0.82),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 11),

              // Natural Story Conversation Starters
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _promptChip(
                      cs,
                      '✨ Spark a Twist',
                      () => _talkToShiori(
                        'Shiori, suggest one surprising, emotionally grounded plot twist for my story!',
                        fallbackExpression: ShioriExpression.surprised,
                      ),
                    ),
                    const SizedBox(width: 6),
                    _promptChip(
                      cs,
                      '✍️ Continue Scene',
                      () => _talkToShiori(
                        'Shiori, write the next 3 vivid sentences continuing my current chapter in matching tone.',
                        isDraftingAction: true,
                        fallbackExpression: ShioriExpression.happy,
                      ),
                    ),
                    const SizedBox(width: 6),
                    _promptChip(
                      cs,
                      '📖 Check Pacing',
                      () => _talkToShiori(
                        'Shiori, read over my current chapter and tell me honestly how the pacing feels and one way to sharpen it.',
                        fallbackExpression: ShioriExpression.reading,
                      ),
                    ),
                    const SizedBox(width: 6),
                    _promptChip(
                      cs,
                      '🔍 Plot Holes',
                      () => _talkToShiori(
                        'Shiori, check my current chapter against my Synopsis, Author\'s Note, and Lorebook for any continuity errors, character contradictions, or plot holes—be honest and specific!',
                        fallbackExpression: ShioriExpression.thinking,
                      ),
                    ),
                    const SizedBox(width: 6),
                    _promptChip(
                      cs,
                      '☕ Take a Break',
                      () => _talkToShiori(
                        'I\'m feeling a little tired right now, Shiori.',
                        fallbackExpression: ShioriExpression.shy,
                      ),
                    ),
                    const SizedBox(width: 6),
                    _promptChip(
                      cs,
                      '🔖 Memory (${widget.appState.prefs.shioriMemories.length})',
                      () => ShioriMemorySheet.show(context, widget.appState),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 10),

              // Direct Character Chat Input with Shiori
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _chatCtrl,
                      textInputAction: TextInputAction.send,
                      enabled: !_thinking,
                      onSubmitted: (val) {
                        final q = val.trim();
                        if (q.isEmpty) return;
                        _chatCtrl.clear();
                        _talkToShiori(q);
                      },
                      decoration: InputDecoration(
                        hintText: 'Talk to Shiori...',
                        hintStyle: TextStyle(
                          fontSize: 12.5,
                          color: cs.onSurface.withOpacity(0.45),
                        ),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        filled: true,
                        fillColor:
                            cs.surfaceContainerHighest.withOpacity(0.32),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(
                            color: Theme.of(context).dividerColor,
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(
                            color: Theme.of(context).dividerColor,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.all(12),
                      minimumSize: const Size(44, 44),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: _thinking
                        ? null
                        : () {
                            final q = _chatCtrl.text.trim();
                            if (q.isEmpty) return;
                            _chatCtrl.clear();
                            _talkToShiori(q);
                          },
                    child: const Icon(Icons.send_rounded, size: 18),
                  ),
                ],
              ),

              if (!_hasApiKey) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    CraftAiSheet.show(
                      context,
                      appState: widget.appState,
                      novel: widget.appState.activeNovel,
                      node: _activeNode,
                    );
                  },
                  icon: const Icon(Icons.key_rounded, size: 16),
                  label: const Text('Add API Key for Shiori\'s Full Memory'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _promptChip(ColorScheme cs, String label, VoidCallback onTap) {
    return ActionChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: cs.onSurface.withOpacity(0.88),
        ),
      ),
      backgroundColor: cs.primary.withOpacity(0.11),
      side: BorderSide(color: cs.primary.withOpacity(0.24)),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
      visualDensity: VisualDensity.compact,
      onPressed: _thinking ? null : onTap,
    );
  }
}

/// First-Launch Full App Walkthrough — automatically shown ONLY the very first
/// time a user opens Writer's Craft, starring Shiori in her sunlit study.
class AppWalkthroughSheet extends StatefulWidget {
  final AppState appState;

  const AppWalkthroughSheet({super.key, required this.appState});

  static Future<void> show(BuildContext context, AppState appState) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AppWalkthroughSheet(appState: appState),
    );
  }

  @override
  State<AppWalkthroughSheet> createState() => _AppWalkthroughSheetState();
}

class _AppWalkthroughSheetState extends State<AppWalkthroughSheet>
    with SingleTickerProviderStateMixin {
  final PageController _pageCtrl = PageController();
  int _step = 0;
  bool _precached = false;

  late final AnimationController _breathCtrl;

  static const List<_WalkthroughStep> _steps = [
    _WalkthroughStep(
      icon: Icons.auto_stories_rounded,
      title: '1. Welcome to Your Works Studio',
      shioriLine:
          'Hi! I\'m Shiori (栞)—your writing companion! Let me show you around your new studio.',
      expression: ShioriExpression.happy,
      bullets: [
        'Create Novels, Poems, Stories, Scripts, or Journals with "+ New Work" and pin favorites to the top.',
        'Import .docx, .epub, .pdf, .md, or .writerscraft backups and sync safely with Google Drive.',
        'Tap your Author Avatar to customize your holographic Author ID Card and daily word goal.',
      ],
    ),
    _WalkthroughStep(
      icon: Icons.account_tree_rounded,
      title: '2. Infinite Hierarchy & Sub-Pages',
      shioriLine:
          'Organize sweeping epics or short chapters cleanly—from Arcs down to individual Scenes!',
      expression: ShioriExpression.reading,
      bullets: [
        'Nest pages freely: Arc → Sub-Arc → Chapter → Unit, or skip levels anytime.',
        'Swipe right from the left edge inside any work to open the Hierarchy Drawer.',
        'Chapters with sub-pages show a Notion-style inline list, and Back steps cleanly up your hierarchy before exiting.',
      ],
    ),
    _WalkthroughStep(
      icon: Icons.edit_note_rounded,
      title: '3. Distraction-Free Writing Canvas',
      shioriLine:
          'While you type, the top bar and chrome tuck away so it\'s just you and the page.',
      expression: ShioriExpression.idle,
      bullets: [
        'Formatting slides in when typing or selecting text—or tap "Aa" to toggle it anytime.',
        'Style text with 8 literary fonts, distinct H1 · H2 · H3 headings, 7 adaptive ink colors, and 5 soft highlights.',
      ],
    ),
    _WalkthroughStep(
      icon: Icons.menu_book_rounded,
      title: '4. True Book-Like Reader',
      shioriLine:
          'Switch to the Book tab to read your draft like a real published edition!',
      expression: ShioriExpression.shy,
      bullets: [
        'Matches your active theme automatically, with Night, Slate, Sepia, and Paper presets.',
        'Tap left/right edges to turn pages, center tap for immersive mode, plus Drop Caps, Indents, Read Aloud (TTS), and PDF/EPUB export.',
      ],
    ),
    _WalkthroughStep(
      icon: Icons.auto_awesome_rounded,
      title: '5. Talk with Shiori & Worldbuilding',
      shioriLine:
          'Add your own free API key anytime—and I\'ll remember your chapters, brainstorm twists, and talk through scenes with you!',
      expression: ShioriExpression.surprised,
      bullets: [
        '100% private on your phone: chat with Shiori directly, insert story ideas into chapters, or run Beta Reader checks.',
        'Explore the Storyboard Timeline, Cosmic Constellation, Lore Bible, World Map, and Draft Snapshots.',
      ],
    ),
    _WalkthroughStep(
      icon: Icons.palette_outlined,
      title: '6. Cool Atmosphere, Audio & Updates',
      shioriLine:
          'Everything is tuned to stay smooth and cool on battery—you\'re all set to write your masterpiece!',
      expression: ShioriExpression.happy,
      bullets: [
        'Customize 8 themes, battery-friendly Live Wallpapers, Lo-Fi soundtracks, Rain/Vinyl ambience, and Typewriter Clicks.',
        'Writer\'s Craft checks GitHub Releases automatically so you\'ll always know when a new update drops.',
      ],
    ),
  ];

  @override
  void initState() {
    super.initState();
    _breathCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4750),
    )..repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_precached) {
      _precached = true;
      precacheImage(const AssetImage(AnimeAssistantSheet.studioBgAsset), context);
      for (final e in ShioriExpression.values) {
        precacheImage(AssetImage(e.assetPath), context);
      }
    }
  }

  @override
  void dispose() {
    _breathCtrl.dispose();
    _pageCtrl.dispose();
    super.dispose();
  }

  void _finish() {
    widget.appState.markWalkthroughCompleted();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final cardColor =
        Color(widget.appState.prefs.themePreset.cardHex).withOpacity(0.98);
    final current = _steps[_step];

    return Container(
      margin: const EdgeInsets.fromLTRB(10, 0, 10, 12),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ShioriCharacterStage(
              expression: current.expression,
              breathAnim: _breathCtrl,
              height: 214.0,
              moodBadge: 'Studio Tour ${_step + 1}/${_steps.length}',
              closeLabel: 'Skip',
              onTapCharacter: () {},
              onClose: _finish,
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 252,
              child: PageView.builder(
                controller: _pageCtrl,
                itemCount: _steps.length,
                onPageChanged: (i) {
                  HapticFeedback.selectionClick();
                  setState(() => _step = i);
                },
                itemBuilder: (_, i) {
                  final s = _steps[i];
                  return Container(
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHighest.withOpacity(0.24),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Theme.of(context).dividerColor),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(7),
                              decoration: BoxDecoration(
                                color: cs.primary.withOpacity(0.14),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(s.icon, size: 18, color: cs.primary),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                s.title,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '“${s.shioriLine}”',
                          style: TextStyle(
                            fontSize: 12.2,
                            fontStyle: FontStyle.italic,
                            height: 1.38,
                            color: cs.primary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: SingleChildScrollView(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: s.bullets
                                  .map(
                                    (b) => Padding(
                                      padding: const EdgeInsets.only(bottom: 6),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Padding(
                                            padding:
                                                const EdgeInsets.only(top: 6),
                                            child: Container(
                                              width: 5,
                                              height: 5,
                                              decoration: BoxDecoration(
                                                color: cs.onSurface
                                                    .withOpacity(0.55),
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              b,
                                              style: TextStyle(
                                                fontSize: 12.2,
                                                height: 1.4,
                                                color: cs.onSurface
                                                    .withOpacity(0.84),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                OutlinedButton(
                  onPressed: _step > 0
                      ? () => _pageCtrl.previousPage(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOutCubic,
                          )
                      : null,
                  child: const Text('‹ Back'),
                ),
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(
                      _steps.length,
                      (i) => AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: i == _step ? 16 : 6,
                        height: 6,
                        margin: const EdgeInsets.symmetric(horizontal: 2.5),
                        decoration: BoxDecoration(
                          color: i == _step
                              ? cs.primary
                              : cs.onSurface.withOpacity(0.22),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ),
                ),
                FilledButton(
                  onPressed: () {
                    if (_step < _steps.length - 1) {
                      _pageCtrl.nextPage(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                      );
                    } else {
                      _finish();
                    }
                  },
                  child: Text(
                    _step < _steps.length - 1 ? 'Next ›' : 'Start Writing!',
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
