import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/novel_models.dart';
import '../services/app_icon_service.dart';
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
    final t = raw.trim().toLowerCase();
    if (t.contains('happy') || t.contains('smile') || t.contains('cheer') || t.contains('warm') || t.contains('laugh') || t.contains('playful') || t.contains('amused') || t.contains('teas') || t.contains('proud') || t.contains('joy') || t.contains('hopeful')) {
      return ShioriExpression.happy;
    }
    if (t.contains('read') || t.contains('book') || t.contains('study') || t.contains('write') || t.contains('candid') || t.contains('review') || t.contains('focus')) {
      return ShioriExpression.reading;
    }
    if (t.contains('think') || t.contains('curious') || t.contains('ponder') || t.contains('skeptic') || t.contains('analy') || t.contains('determin') || t.contains('fierce') || t.contains('concern') || t.contains('sarcas') || t.contains('confus')) {
      return ShioriExpression.thinking;
    }
    if (t.contains('surpris') || t.contains('shock') || t.contains('wow') || t.contains('excit') || t.contains('awe') || t.contains('inspir') || t.contains('dramatic') || t.contains('aha')) {
      return ShioriExpression.surprised;
    }
    if (t.contains('shy') || t.contains('blush') || t.contains('fluster') || t.contains('bashful') || t.contains('cozy') || t.contains('soft') || t.contains('caring') || t.contains('empath') || t.contains('comfort') || t.contains('tender') || t.contains('melanchol') || t.contains('sad') || t.contains('nostalg') || t.contains('vulnerab')) {
      return ShioriExpression.shy;
    }
    return ShioriExpression.idle;
  }

  static String humanMoodBadge(String rawTag, ShioriExpression fallback) {
    final t = rawTag.trim().toLowerCase();
    if (t.isEmpty) return fallback.moodLabel;
    if (t.contains('teas') || t.contains('smug')) return '😏 Teasing';
    if (t.contains('playful') || t.contains('amused')) return '😄 Playful';
    if (t.contains('proud')) return '🥹 Proud';
    if (t.contains('empath') || t.contains('comfort')) return '🥺 Empathetic';
    if (t.contains('tender') || t.contains('affect')) return '💗 Tender';
    if (t.contains('nostalg') || t.contains('wistful')) return '💭 Nostalgic';
    if (t.contains('melanchol') || t.contains('sad')) return '😔 Melancholic';
    if (t.contains('concern') || t.contains('worri')) return '😟 Concerned';
    if (t.contains('skeptic') || t.contains('doubt')) return '🤨 Skeptical';
    if (t.contains('candid') || t.contains('honest')) return '🎯 Candid';
    if (t.contains('determin') || t.contains('resolut')) return '🔥 Determined';
    if (t.contains('fierce') || t.contains('angry')) return '😤 Fierce';
    if (t.contains('sarcas') || t.contains('witty')) return '😌 Dry Wit';
    if (t.contains('fluster') || t.contains('bashful')) return '🤭 Flustered';
    if (t.contains('awe') || t.contains('wonder')) return '✨ Awed';
    if (t.contains('reliev')) return '😌 Relieved';
    if (t.contains('hopeful')) return '🌱 Hopeful';
    if (t.contains('curious')) return '🧐 Curious';
    if (t.contains('excit') || t.contains('inspir')) return '⚡ Inspired';
    if (t.contains('warm')) return '☀️ Warm';
    return fallback.moodLabel;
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
  String _rawMoodTag = '';
  int _momentIdx = -1;
  bool _precached = false;

  bool _thinking = false;
  String? _shioriReply;
  bool _canInsertReply = false;
  bool _isCritiqueReply = false;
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
    unawaited(widget.appState.tts.kokoro.warmUp());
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
    widget.appState.tts.stopShioriVoice();
    _autoMoodTimer?.cancel();
    _breathCtrl.dispose();
    _chatCtrl.dispose();
    super.dispose();
  }

  void _speakLineIfEnabled(
    String text,
    ShioriExpression exp, {
    bool force = false,
    VoidCallback? onPlaybackStart,
  }) {
    if (!force && !widget.appState.prefs.shioriVoiceEnabled) {
      onPlaybackStart?.call();
      return;
    }
    widget.appState.syncCloudTtsIntoEngine();
    widget.appState.tts.speakAsShiori(
      text: text,
      moodTag: _rawMoodTag.isNotEmpty ? _rawMoodTag : exp.name,
      apiKey: widget.appState.prefs.geminiApiKey,
      shioriEngine: widget.appState.prefs.shioriVoiceEngine,
      shioriKokoroSid: widget.appState.prefs.shioriKokoroSid,
      onPlaybackStart: onPlaybackStart,
    );
  }

  /// Reveals Shiori's text reply & expression at the exact instant her voice
  /// starts speaking (with a 3.5s safety timer so text always appears if audio fails).
  void _syncReplyWithVoice({
    required String reply,
    required ShioriExpression exp,
    bool canInsert = false,
    bool? isCritique,
    String? learnedNote,
    bool updateLearnedNote = false,
  }) {
    void applyState() {
      if (!mounted) return;
      setState(() {
        _thinking = false;
        _expression = exp;
        _shioriReply = reply;
        _canInsertReply = canInsert;
        if (isCritique != null) _isCritiqueReply = isCritique;
        if (updateLearnedNote) _lastLearnedNote = learnedNote;
      });
    }

    if (!widget.appState.prefs.shioriVoiceEnabled) {
      applyState();
      return;
    }
    bool revealed = false;
    Timer? safetyTimer;
    void revealOnce() {
      if (revealed || !mounted) return;
      revealed = true;
      safetyTimer?.cancel();
      applyState();
    }
    safetyTimer = Timer(const Duration(milliseconds: 3500), revealOnce);
    _speakLineIfEnabled(reply, exp, onPlaybackStart: revealOnce);
  }

  Future<void> _listenToVoice() async {
    if (_thinking) return;
    await widget.appState.tts.stopShioriVoice();
    final spoken = await AppIconService.startVoiceDictation();
    if (!mounted) return;
    if (spoken != null && spoken.trim().isNotEmpty) {
      _talkToShiori(spoken.trim());
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Voice chat uses Android Speech Recognition—type or tap mic again!'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  void _onTapShiori() {
    if (_thinking) return;
    HapticFeedback.selectionClick();
    _lastInteract = DateTime.now();
    final nextIdx = (_momentIdx + 1) % _characterMoments.length;
    final moment = _characterMoments[nextIdx];
    if (!widget.appState.prefs.shioriVoiceEnabled) {
      setState(() {
        _shioriReply = null;
        _canInsertReply = false;
        _momentIdx = nextIdx;
        _expression = moment.expression;
      });
      return;
    }
    bool tapRevealed = false;
    Timer? tapTimer;
    void revealTap() {
      if (tapRevealed || !mounted) return;
      tapRevealed = true;
      tapTimer?.cancel();
      setState(() {
        _shioriReply = null;
        _canInsertReply = false;
        _momentIdx = nextIdx;
        _expression = moment.expression;
      });
    }
    tapTimer = Timer(const Duration(milliseconds: 3000), revealTap);
    _speakLineIfEnabled(moment.line, moment.expression, onPlaybackStart: revealTap);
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
      _rawMoodTag = (moodMatch.group(1) ?? '').trim();
      exp = ShioriExpressionMeta.fromTag(_rawMoodTag);
      text = text.substring(moodMatch.end).trim();
    } else {
      _rawMoodTag = '';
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

  List<(NovelProject, StoryNode)> _collectAllReadableChapters() {
    final out = <(NovelProject, StoryNode)>[];
    void walk(NovelProject novel, List<StoryNode> nodes) {
      for (final n in nodes) {
        final clean = n.plainText.replaceAll(inlineImageTokenRegex, '').trim();
        if (clean.length >= 25) {
          out.add((novel, n));
        }
        walk(novel, n.children);
      }
    }
    final active = widget.appState.activeNovel;
    if (active != null) walk(active, active.nodes);
    for (final n in widget.appState.novels) {
      if (n.id == active?.id) continue;
      walk(n, n.nodes);
    }
    return out;
  }

  /// Real local honest manuscript critique when offline / no API key is configured.
  (ShioriExpression, String) _buildLocalHonestCritique(
    NovelProject novel,
    StoryNode node,
  ) {
    final clean = node.plainText.replaceAll(inlineImageTokenRegex, ' ').trim();
    final words = RegExp(r"\b[\w'’-]+\b")
        .allMatches(clean)
        .map((m) => m.group(0)!)
        .toList();
    final wordCount = words.length;
    if (wordCount < 20) {
      return (
        ShioriExpression.thinking,
        'Honestly? "${node.title}" only has $wordCount words right now—that\'s too short for a real critique. Write at least a couple of paragraphs first, then hit Honest Review and I\'ll tear into the pacing, dialogue, and hook for real.',
      );
    }

    final sentences = clean
        .split(RegExp(r'(?<=[.!?])\s+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final avgLen = sentences.isEmpty ? wordCount.toDouble() : wordCount / sentences.length;

    // Longest sentence check (run-on detector)
    String longestSent = sentences.isNotEmpty ? sentences.first : '';
    int longestWords = 0;
    for (final s in sentences) {
      final wc = RegExp(r"\b[\w'’-]+\b").allMatches(s).length;
      if (wc > longestWords) {
        longestWords = wc;
        longestSent = s;
      }
    }

    // Filter / weak-word detector
    final weakRe = RegExp(
      r'\b(very|really|just|suddenly|basically|actually|quite|seemed|felt|started to|began to|looked like)\b',
      caseSensitive: false,
    );
    final weakMatches = weakRe.allMatches(clean).map((m) => m.group(0)!.toLowerCase()).toList();

    // Dialogue ratio
    final quotedChars = RegExp(r'("[^"\n]+"|“[^”\n]+”)')
        .allMatches(clean)
        .fold<int>(0, (sum, m) => sum + (m.group(0)?.length ?? 0));
    final dlgPct = clean.isEmpty ? 0 : ((quotedChars * 100) / clean.length).round();

    // Repeated content word detector
    const stopWords = {
      'the', 'and', 'that', 'with', 'from', 'this', 'have', 'were', 'they',
      'their', 'there', 'what', 'when', 'where', 'which', 'into', 'about',
      'would', 'could', 'should', 'your', 'just', 'like', 'then', 'than',
      'them', 'been', 'only', 'over', 'back', 'down', 'more', 'some',
      'hers', 'his', 'him', 'her', 'she', 'you', 'was', 'for', 'are', 'but', 'not',
    };
    final freq = <String, int>{};
    for (final w in words) {
      final low = w.toLowerCase();
      if (low.length >= 4 && !stopWords.contains(low)) {
        freq[low] = (freq[low] ?? 0) + 1;
      }
    }
    String? topWord;
    int topCount = 0;
    freq.forEach((k, v) {
      if (v > topCount) {
        topWord = k;
        topCount = v;
      }
    });

    final issues = <String>[];
    if (weakMatches.length >= 3) {
      final sampleWeak = weakMatches.toSet().take(4).join(', ');
      issues.add(
          '• Weak/filter words (${weakMatches.length}x: $sampleWeak) are softening your prose—cut them and replace with concrete action.');
    }
    if (longestWords >= 32) {
      final clip = longestSent.length > 90
          ? '${longestSent.substring(0, 90)}...'
          : longestSent;
      issues.add(
          '• Run-on drag: your longest sentence is $longestWords words ("$clip"). Split it into two sharper beats.');
    }
    if (dlgPct == 0 && wordCount > 120) {
      issues.add(
          '• Zero dialogue across $wordCount words—unless this is pure reflection, the scene risks feeling distant and static.');
    } else if (dlgPct > 72) {
      issues.add(
          '• Talking-heads risk ($dlgPct% dialogue): ground the conversation with body language and sensory surroundings.');
    }
    if (topWord != null && topCount >= 5 && (topCount / wordCount) > 0.018) {
      issues.add(
          '• Word echo: "$topWord" shows up $topCount times—trim or vary at least half of those.');
    }
    if (avgLen < 9) {
      issues.add(
          '• Choppy rhythm (avg ${avgLen.toStringAsFixed(1)} words/sentence)—combine a few short beats so the pacing breathes.');
    } else if (avgLen > 23) {
      issues.add(
          '• Heavy cadence (avg ${avgLen.toStringAsFixed(1)} words/sentence)—drop in short punchy lines to create contrast.');
    }
    if (issues.isEmpty) {
      issues.add(
          '• Rhythm and cleanliness are solid (avg ${avgLen.toStringAsFixed(1)} words/sentence, $dlgPct% dialogue), so push harder on subtext: make sure every paragraph either raises tension or reveals character.');
    }

    final buf = StringBuffer()
      ..writeln('Okay, I actually read "${node.title}" ($wordCount words) from "${novel.title}". No sugarcoating:')
      ..writeln()
      ..writeln(issues.join('\n'))
      ..writeln()
      ..write('Add a free API key in Studio Settings if you want me to critique your plot logic, character voice, and line-by-line subtext too!');

    return (ShioriExpression.reading, buf.toString());
  }

  Future<void> _handleHonestReviewButton() async {
    final activeNovel = widget.appState.activeNovel;
    final activeNode = _activeNode;
    if (activeNovel != null &&
        activeNode != null &&
        activeNode.plainText.replaceAll(inlineImageTokenRegex, '').trim().length >= 25) {
      await _runHonestReview(activeNovel, activeNode);
      return;
    }

    final chapters = _collectAllReadableChapters();
    if (chapters.isEmpty) {
      setState(() {
        _expression = ShioriExpression.thinking;
        _isCritiqueReply = false;
        _shioriReply =
            'There\'s nothing written yet for me to review! Draft at least a paragraph in any work, then tap Honest Review and I\'ll give you a real, no-sugarcoating critique.';
      });
      _speakLineIfEnabled(_shioriReply!, ShioriExpression.thinking);
      return;
    }

    if (chapters.length == 1) {
      await _runHonestReview(chapters.first.$1, chapters.first.$2);
      return;
    }

    // Let user pick which chapter/work Shiori should read & critique
    final picked = await showModalBottomSheet<(NovelProject, StoryNode)>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => ListView.separated(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: 14),
        itemCount: chapters.length + 1,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (_, i) {
          if (i == 0) {
            return const ListTile(
              leading: Icon(Icons.rate_review_rounded),
              title: Text(
                'Pick a chapter for Shiori to read & review honestly',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
              ),
            );
          }
          final (nov, nd) = chapters[i - 1];
          return ListTile(
            title: Text(nd.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text('${nov.title} · ${nd.ownWordCount} words'),
            trailing: const Icon(Icons.chevron_right_rounded, size: 18),
            onTap: () => Navigator.pop(ctx, (nov, nd)),
          );
        },
      ),
    );
    if (picked != null && mounted) {
      await _runHonestReview(picked.$1, picked.$2);
    }
  }

  /// Shiori reads the actual manuscript text and gives a sharp, honest, anti-sycophancy review.
  Future<void> _runHonestReview(NovelProject novel, StoryNode node) async {
    if (_thinking) return;
    HapticFeedback.selectionClick();
    FocusScope.of(context).unfocus();
    _lastInteract = DateTime.now();

    if (!_hasApiKey) {
      widget.appState.incrementShioriChatCount();
      final (exp, reply) = _buildLocalHonestCritique(novel, node);
      _syncReplyWithVoice(
        reply: reply,
        exp: exp,
        canInsert: false,
        isCritique: true,
        learnedNote: null,
        updateLearnedNote: true,
      );
      return;
    }

    setState(() {
      _thinking = true;
      _expression = ShioriExpression.reading;
      _canInsertReply = false;
      _isCritiqueReply = true;
    });

    try {
      final rawText = node.plainText.replaceAll(inlineImageTokenRegex, '').trim();
      final excerpt =
          rawText.length > 8500 ? rawText.substring(rawText.length - 8500) : rawText;
      final authorName = widget.appState.prefs.authorName.trim().isEmpty
          ? 'Writer'
          : widget.appState.prefs.authorName.trim();

      final loreLines = novel.loreEntries
          .take(8)
          .map((l) => '- ${l.name} (${l.role}): ${l.traits}')
          .join('\n');

      final prompt = StringBuffer()
        ..writeln('You are Shiori (栞), $authorName\'s sharp, brutally honest yet genuinely supportive editorial partner inside Writer\'s Craft.')
        ..writeln('TASK: Read the ACTUAL chapter text below and give a real, honest literary critique—NOT empty praise.')
        ..writeln()
        ..writeln('STRICT HONESTY RULES (NON-NEGOTIABLE):')
        ..writeln('- NEVER open with generic praise like "This is really good!", "Great job!", "I love your writing!", or "You have a real gift!".')
        ..writeln('- Be honest about real flaws: weak opening hooks, telling instead of showing, flat or on-the-nose dialogue, pacing drags, repetitive phrasing, unclear motivation, or unearned emotion.')
        ..writeln('- Give REALISTIC scores out of 10 (a rough first draft should get 4–6/10, not an inflated 9/10).')
        ..writeln('- Quote 2–3 exact short phrases from the draft to prove you actually read it.')
        ..writeln('- Stay in Shiori\'s sharp, human, caring voice—honest because you want the story to be genuinely great, never cruel or robotic.')
        ..writeln('- Start with [MOOD:reading] or [MOOD:thinking].')
        ..writeln()
        ..writeln('OUTPUT STRUCTURE (clean & concise, no fluff):')
        ..writeln('1. Honest Verdict & Scores (Hook/Pacing X/10 · Dialogue/Voice X/10 · Emotion/Tension X/10)')
        ..writeln('2. What Actually Landed (1–2 specific moments that genuinely worked—skip if nothing stood out yet)')
        ..writeln('3. What Needs Real Work (3 concrete weaknesses with short verbatim quotes from the draft)')
        ..writeln('4. Exact Fixes (2–3 specific, actionable rewrites or cuts to make this chapter stronger right now)')
        ..writeln()
        ..writeln('Book: "${novel.title}" (${novel.projectType.label} · ${novel.genre})')
        ..writeln(novel.synopsis.trim().isNotEmpty ? 'Synopsis: ${novel.synopsis.trim()}' : '')
        ..writeln(loreLines.isNotEmpty ? 'Characters/Lore:\n$loreLines' : '')
        ..writeln('Chapter: "${node.title}" (${node.ownWordCount} words)')
        ..writeln('--- FULL DRAFT TO CRITIQUE ---')
        ..writeln(excerpt);

      final raw = await CraftAiService.generate(
        apiKey: _apiKey,
        prompt: prompt.toString(),
        preferredModel: widget.appState.prefs.preferredAiModel,
      );

      if (!mounted) return;
      final (exp, cleanReply, learnedNote) =
          _parseShioriResponse(raw, ShioriExpression.reading);
      widget.appState.incrementShioriChatCount();
      if (learnedNote != null && learnedNote.isNotEmpty) {
        widget.appState.addShioriMemory(learnedNote);
      }
      _history.add(_ShioriTurn('user', 'Give me an honest review of "${node.title}".'));
      _history.add(_ShioriTurn('shiori', cleanReply));
      _lastInteract = DateTime.now();

      _syncReplyWithVoice(
        reply: cleanReply,
        exp: exp,
        canInsert: false,
        isCritique: true,
        learnedNote: learnedNote,
        updateLearnedNote: true,
      );
    } catch (_) {
      if (!mounted) return;
      final (exp, fallback) = _buildLocalHonestCritique(novel, node);
      setState(() {
        _thinking = false;
        _expression = exp;
        _shioriReply = fallback;
        _canInsertReply = false;
        _isCritiqueReply = true;
      });
    }
  }

  Future<void> _talkToShiori(
    String userText, {
    bool isDraftingAction = false,
    ShioriExpression fallbackExpression = ShioriExpression.happy,
  }) async {
    final msg = userText.trim();
    if (msg.isEmpty || _thinking) return;
    _isCritiqueReply = false;
    final lowMsg = msg.toLowerCase();
    final wantsHonestReview = !isDraftingAction &&
        (lowMsg.contains('honest review') ||
            lowMsg.contains('critique my') ||
            lowMsg.contains('review my') ||
            lowMsg.contains('roast my') ||
            lowMsg.contains('rate my'));
    if (wantsHonestReview) {
      await _handleHonestReviewButton();
      return;
    }
    HapticFeedback.selectionClick();
    FocusScope.of(context).unfocus();
    _lastInteract = DateTime.now();

    if (!_hasApiKey) {
      widget.appState.incrementShioriChatCount();
      final (exp, reply) = _localCharacterReply(msg);
      _syncReplyWithVoice(
        reply: reply,
        exp: exp,
        canInsert: false,
        learnedNote: null,
        updateLearnedNote: true,
      );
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
        ..writeln('- STRICT ANTI-SYCOPHANCY: Never default to "this is great!" or empty flattery. Whenever reviewing or discussing $authorName\'s writing, read the actual draft text carefully, point out real flaws (flat dialogue, telling instead of showing, weak hooks, pacing drags, clichés, or unclear logic) directly and honestly, quote the weak spots, and give concrete fixes.')
        ..writeln('- Never invent facts, quotes, or claims; be honest when unsure.')
        ..writeln('- Adapt effortlessly to whatever $authorName brings up—creative writing, story critique, coding/debugging, math/logic, studying, planning, or casual conversation—matching depth to complexity.')
        ..writeln('- Maintain continuity with the active story and recent conversation without asking $authorName to repeat things.')
        ..writeln('EMOTION TAG RULE (REQUIRED):')
        ..writeln('- Start EVERY reply with exactly ONE hidden tag as the very first token expressing your genuine nuanced human emotion, e.g. [MOOD:warm], [MOOD:playful], [MOOD:teasing], [MOOD:proud], [MOOD:excited], [MOOD:awed], [MOOD:curious], [MOOD:skeptical], [MOOD:candid], [MOOD:determined], [MOOD:fierce], [MOOD:sarcastic], [MOOD:empathetic], [MOOD:comforting], [MOOD:tender], [MOOD:nostalgic], [MOOD:melancholic], [MOOD:concerned], [MOOD:flustered], [MOOD:relieved], [MOOD:hopeful], [MOOD:reading], or [MOOD:idle].')
        ..writeln('- Keep casual chat tight, lively, and spoken-natural (2-4 crisp sentences so it sounds great read aloud in your voice); give deeper complete output when asked to draft, critique, code, or solve a complex problem.')
        ..writeln('- BE ENGAGING & PROACTIVE: React genuinely to what $authorName said, offer a sharp concrete idea or perspective, and when brainstorming or chatting casually, occasionally spark the next beat with one brief, natural follow-up question—like a real writing partner sitting beside them.')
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

      _syncReplyWithVoice(
        reply: cleanReply,
        exp: exp,
        canInsert: isDraftingAction || _activeNode != null,
        learnedNote: learnedNote,
        updateLearnedNote: true,
      );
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
    final todayWords = widget.appState.todayWordsWritten;
    final goal = widget.appState.prefs.dailyWordGoal;
    final streak = widget.appState.globalStreakDays;
    final activeTitle = widget.appState.activeNovel?.title;
    if (todayWords >= goal && goal > 0) {
      return 'You already crushed your $goal-word goal today, $name ($todayWords words)! Want to push even further, or celebrate and brainstorm something fun?';
    }
    if (activeTitle != null && activeTitle.trim().isNotEmpty) {
      return 'Welcome back, $name! Ready to dive back into "$activeTitle", test a dialogue scene together, or just talk for a minute?';
    }
    if (streak >= 3) {
      return 'Hey $name—$streak days straight on your streak! That momentum is awesome. What scene or wild idea are we chasing today?';
    }
    final hour = DateTime.now().hour;
    if (hour < 12) {
      return 'Good morning, $name! Your desk is sunlit and the ink is fresh—what story is pulling at your head today?';
    }
    if (hour < 18) {
      return 'Hey $name, glad you dropped by the study! Tap the mic or tell me what you\'re imagining—I\'m all ears.';
    }
    return 'Evening, $name. Late-night writing sessions are honestly the best—where is your story headed tonight?';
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
                      ValueListenableBuilder<bool>(
                        valueListenable: widget.appState.tts.shioriSpeakingNotifier,
                        builder: (ctx, isSpeaking, _) {
                          final voiceOn = widget.appState.prefs.shioriVoiceEnabled;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(
                              children: [
                                Text(
                                  'Shiori 栞',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: cs.primary,
                                  ),
                                ),
                                if (isSpeaking) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 7, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: cs.primary.withOpacity(0.18),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      'Speaking…',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: cs.primary,
                                      ),
                                    ),
                                  ),
                                ],
                                const Spacer(),
                                InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () {
                                    if (isSpeaking) {
                                      widget.appState.tts.stopShioriVoice();
                                    } else {
                                      _speakLineIfEnabled(dialogue, _expression, force: true);
                                    }
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 6, vertical: 2),
                                    child: Icon(
                                      isSpeaking
                                          ? Icons.stop_circle_outlined
                                          : Icons.play_circle_outline_rounded,
                                      size: 18,
                                      color: cs.primary,
                                    ),
                                  ),
                                ),
                                InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () {
                                    final next = !voiceOn;
                                    widget.appState.updatePreferences(
                                        shioriVoiceEnabled: next);
                                    if (!next) {
                                      widget.appState.tts.stopShioriVoice();
                                    }
                                    setState(() {});
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 6, vertical: 2),
                                    child: Icon(
                                      voiceOn
                                          ? Icons.volume_up_rounded
                                          : Icons.volume_off_rounded,
                                      size: 18,
                                      color: voiceOn
                                          ? cs.primary
                                          : cs.onSurface.withOpacity(0.42),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                      ConstrainedBox(
                        constraints: BoxConstraints(maxHeight: _isCritiqueReply ? 290 : 165),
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
                      '🎯 Honest Review',
                      _handleHonestReviewButton,
                    ),
                    const SizedBox(width: 6),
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
                      '🎭 Roleplay',
                      () => _talkToShiori(
                        'Shiori, let\'s roleplay! Step into the voice of a character from my active story (or invent a rival) and hit me with an intense opening line of dialogue so I can reply in character.',
                        fallbackExpression: ShioriExpression.happy,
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

              // Direct Voice & Text Character Chat Input with Shiori
              Row(
                children: [
                  if (Platform.isAndroid) ...[
                    IconButton.filledTonal(
                      tooltip: 'Talk to Shiori with your voice',
                      onPressed: _thinking ? null : _listenToVoice,
                      icon: const Icon(Icons.mic_rounded, size: 19),
                    ),
                    const SizedBox(width: 6),
                  ],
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
