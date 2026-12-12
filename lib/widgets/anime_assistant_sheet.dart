import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/novel_models.dart';
import '../services/craft_ai_service.dart';
import '../state/app_state.dart';
import 'craft_ai_sheet.dart';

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

  String get label {
    switch (this) {
      case ShioriExpression.idle:
        return 'Calm';
      case ShioriExpression.happy:
        return 'Cheer';
      case ShioriExpression.reading:
        return 'Read';
      case ShioriExpression.thinking:
        return 'Think';
      case ShioriExpression.surprised:
        return 'Aha!';
      case ShioriExpression.shy:
        return 'Cozy';
    }
  }
}

class _MoodReaction {
  final String badge;
  final String line;
  final ShioriExpression expression;

  const _MoodReaction(this.badge, this.line, this.expression);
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

/// Shared Live2D-style animated full-figure Shiori stage widget.
/// Animations run ONLY while mounted (isolated in a RepaintBoundary) so the
/// rest of the app stays cool and fast.
class _ShioriCharacterStage extends StatelessWidget {
  final ShioriExpression expression;
  final Animation<double> idleAnim;
  final Animation<double> bounceAnim;
  final double height;
  final String moodBadge;
  final String hintText;
  final VoidCallback onTapCharacter;
  final VoidCallback onClose;
  final ValueChanged<ShioriExpression>? onSelectExpression;
  final bool showExpressionPills;
  final String? closeLabel;

  const _ShioriCharacterStage({
    required this.expression,
    required this.idleAnim,
    required this.bounceAnim,
    required this.height,
    required this.moodBadge,
    required this.hintText,
    required this.onTapCharacter,
    required this.onClose,
    this.onSelectExpression,
    this.showExpressionPills = true,
    this.closeLabel,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final cardColor = Theme.of(context).cardTheme.color ?? cs.surface;

    return RepaintBoundary(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: RadialGradient(
            center: const Alignment(0, -0.12),
            radius: 0.92,
            colors: [
              cs.primary.withOpacity(0.24),
              cs.primary.withOpacity(0.08),
              cardColor.withOpacity(0.0),
            ],
            stops: const [0.0, 0.52, 1.0],
          ),
          border: Border.all(color: cs.primary.withOpacity(0.18)),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onTapCharacter,
                  child: AnimatedBuilder(
                    animation: Listenable.merge([idleAnim, bounceAnim]),
                    builder: (_, child) {
                      final t = idleAnim.value * 2 * math.pi;
                      final floatY = math.sin(t) * 2.6;
                      final breatheY = 1.0 + math.sin(t) * 0.017;
                      final breatheX = 1.0 - math.sin(t) * 0.005;
                      final swayAngle = math.sin(t * 0.5) * 0.022;

                      final b = bounceAnim.value;
                      final bouncing = b > 0 && b < 1;
                      final bounceLift =
                          bouncing ? -math.sin(b * math.pi) * 14.0 : 0.0;
                      final bounceScale =
                          bouncing ? 1.0 + math.sin(b * math.pi) * 0.055 : 1.0;

                      return Stack(
                        alignment: Alignment.bottomCenter,
                        children: [
                          for (int i = 0; i < 6; i++)
                            Align(
                              alignment: Alignment(
                                math.cos(t * 0.55 + i * 1.05) * 0.72,
                                -0.15 + math.sin(t * 0.7 + i * 1.2) * 0.58,
                              ),
                              child: Transform.scale(
                                scale: bouncing
                                    ? 1.0 + math.sin(b * math.pi) * 0.6
                                    : 0.75 + 0.35 * math.sin(t + i),
                                child: Container(
                                  width: i.isEven ? 6.0 : 4.2,
                                  height: i.isEven ? 6.0 : 4.2,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: cs.primary.withOpacity(
                                      (0.28 +
                                              0.42 *
                                                  math.sin(t + i * 1.1).abs())
                                          .clamp(0.15, 0.85),
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: cs.primary.withOpacity(0.35),
                                        blurRadius: 6,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          Positioned(
                            top: 8,
                            bottom: -4,
                            left: 0,
                            right: 0,
                            child: Transform.translate(
                              offset: Offset(0, floatY + bounceLift),
                              child: Transform.rotate(
                                alignment: Alignment.bottomCenter,
                                angle: swayAngle,
                                child: Transform(
                                  alignment: Alignment.bottomCenter,
                                  transform: Matrix4.diagonal3Values(
                                    breatheX * bounceScale,
                                    breatheY * bounceScale,
                                    1.0,
                                  ),
                                  child: child,
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 260),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      child: Image.asset(
                        expression.assetPath,
                        key: ValueKey(expression),
                        fit: BoxFit.contain,
                        alignment: Alignment.bottomCenter,
                        gaplessPlayback: true,
                      ),
                    ),
                  ),
                ),
              ),

              // Bottom fade into dialogue box
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 30,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          cardColor.withOpacity(0.0),
                          cardColor.withOpacity(0.9),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // Top-left Nameplate + Live Mood Pill
              Positioned(
                top: 10,
                left: 12,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: cardColor.withOpacity(0.84),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: cs.primary.withOpacity(0.32),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            AnimeAssistantSheet.assistantName,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            AnimeAssistantSheet.assistantJapanese,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: cs.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 5),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      child: Container(
                        key: ValueKey(moodBadge),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: cs.primary.withOpacity(0.16),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          moodBadge,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: cs.primary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Top-right Close / Skip button
              Positioned(
                top: 6,
                right: 8,
                child: closeLabel != null
                    ? TextButton(
                        style: TextButton.styleFrom(
                          backgroundColor: cardColor.withOpacity(0.78),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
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
                        color: cardColor.withOpacity(0.75),
                        shape: const CircleBorder(),
                        child: IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: onClose,
                        ),
                      ),
              ),

              // Bottom-left subtle hint
              Positioned(
                bottom: 8,
                left: 12,
                child: IgnorePointer(
                  child: Text(
                    hintText,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: cs.onSurface.withOpacity(0.54),
                    ),
                  ),
                ),
              ),

              // Bottom-right quick expression dot/pill selector
              if (showExpressionPills && onSelectExpression != null)
                Positioned(
                  bottom: 6,
                  right: 8,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: ShioriExpression.values.map((exp) {
                        final selected = expression == exp;
                        return Padding(
                          padding: const EdgeInsets.only(left: 3),
                          child: GestureDetector(
                            onTap: () => onSelectExpression!(exp),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6.5,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? cs.primary
                                    : cardColor.withOpacity(0.82),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: selected
                                      ? cs.primary
                                      : cs.onSurface.withOpacity(0.16),
                                ),
                              ),
                              child: Text(
                                exp.label,
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                  color: selected
                                      ? cs.onPrimary
                                      : cs.onSurface.withOpacity(0.74),
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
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

/// Shiori (栞 — "Bookmark") — Writer's Craft's full-figure animated anime
/// studio companion with 6 auto-changing expressions and live Craft AI powers
/// whenever the user configures an API key.
class AnimeAssistantSheet extends StatefulWidget {
  final AppState appState;

  const AnimeAssistantSheet({
    super.key,
    required this.appState,
  });

  static const String assistantName = 'Shiori';
  static const String assistantJapanese = '栞';
  static const String avatarAsset = 'assets/assistant/hana_avatar.png';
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
    with TickerProviderStateMixin {
  final TextEditingController _promptCtrl = TextEditingController();
  int _sparkIndex = 0;
  int _moodIndex = -1;
  ShioriExpression _expression = ShioriExpression.idle;
  bool _precached = false;

  // Live Craft AI state (active when user has configured an API key)
  bool _aiLoading = false;
  String? _aiReply;
  String? _aiError;
  String _aiActionLabel = '';

  late final AnimationController _idleCtrl;
  late final AnimationController _bounceCtrl;
  Timer? _autoExpressionTimer;
  DateTime _lastManualInteraction = DateTime.fromMillisecondsSinceEpoch(0);

  static const List<ShioriExpression> _autoCycleOrder = [
    ShioriExpression.idle,
    ShioriExpression.shy,
    ShioriExpression.reading,
    ShioriExpression.happy,
    ShioriExpression.thinking,
    ShioriExpression.surprised,
  ];
  int _autoCycleIdx = 0;

  static const List<_MoodReaction> _moodReactions = [
    _MoodReaction(
      '✨ Inspired!',
      'Ooh, I just thought of a killer twist! Quick—jot down even one rough line before it escapes!',
      ShioriExpression.surprised,
    ),
    _MoodReaction(
      '📖 Bookmarking',
      'My name is Shiori—it means Bookmark! I\'ll always keep your place safe between chapters.',
      ShioriExpression.reading,
    ),
    _MoodReaction(
      '🌸 Cozy Break',
      'Hey... don\'t forget to breathe and sip some water, okay? Even five quiet minutes of writing counts.',
      ShioriExpression.shy,
    ),
    _MoodReaction(
      '🤔 Plot Brain',
      'Hmm... what if your protagonist\'s biggest secret is already known by the person they trust most?',
      ShioriExpression.thinking,
    ),
    _MoodReaction(
      '🌟 Cheering',
      'Every legendary book started as a single blank page. You\'re doing amazing—keep going!',
      ShioriExpression.happy,
    ),
    _MoodReaction(
      '☕ Calm Studio',
      'The desk is tidy, the pages are open, and I\'m right here whenever you need a spark.',
      ShioriExpression.idle,
    ),
  ];

  static const List<String> _ideaSparks = [
    'A quiet letter arrives ten years late—addressed in your protagonist\'s own handwriting.',
    'Two bitter rivals discover they have been secretly trading advice under anonymous pen names.',
    'Every time someone tells a lie in this city, a distant bell rings once—and tonight it won\'t stop.',
    'Start a chapter mid-argument, then reveal three lines later they\'re actually on the same side.',
    'Write a 4-sentence scene using only sound and temperature—no visual descriptions allowed.',
    'A mapmaker finds an island on an old chart that only appears during heavy monsoon rain.',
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
    _sparkIndex = math.Random().nextInt(_ideaSparks.length);
    _idleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3800),
    )..repeat();
    _bounceCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
    // Automatically shift Shiori's expression every ~4.5s while the sheet is open
    _autoExpressionTimer = Timer.periodic(
      const Duration(milliseconds: 4500),
      (_) {
        if (!mounted || _aiLoading) return;
        // Let manual taps linger for at least 6 seconds before resuming auto-cycle
        if (DateTime.now().difference(_lastManualInteraction).inSeconds < 6) {
          return;
        }
        _autoCycleIdx = (_autoCycleIdx + 1) % _autoCycleOrder.length;
        setState(() {
          _expression = _autoCycleOrder[_autoCycleIdx];
        });
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_precached) {
      _precached = true;
      for (final e in ShioriExpression.values) {
        precacheImage(AssetImage(e.assetPath), context);
      }
    }
  }

  @override
  void dispose() {
    _autoExpressionTimer?.cancel();
    _idleCtrl.dispose();
    _bounceCtrl.dispose();
    _promptCtrl.dispose();
    super.dispose();
  }

  void _triggerTapReaction() {
    HapticFeedback.lightImpact();
    _lastManualInteraction = DateTime.now();
    _bounceCtrl.forward(from: 0.0);
    setState(() {
      _aiReply = null;
      _aiError = null;
      _moodIndex = (_moodIndex + 1) % _moodReactions.length;
      _expression = _moodReactions[_moodIndex].expression;
    });
  }

  void _selectExpression(ShioriExpression nextExp) {
    HapticFeedback.selectionClick();
    _lastManualInteraction = DateTime.now();
    _bounceCtrl.forward(from: 0.0);
    setState(() => _expression = nextExp);
  }

  Future<void> _askShioriAi(
    String userInstruction, {
    String actionLabel = 'AI Reply',
    ShioriExpression replyExpression = ShioriExpression.surprised,
  }) async {
    final trimmed = userInstruction.trim();
    if (trimmed.isEmpty || !_hasApiKey || _aiLoading) return;
    HapticFeedback.selectionClick();
    FocusScope.of(context).unfocus();
    _lastManualInteraction = DateTime.now();

    setState(() {
      _aiLoading = true;
      _aiError = null;
      _aiActionLabel = actionLabel;
      _expression = ShioriExpression.thinking;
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

      final fullPrompt = StringBuffer()
        ..writeln(
            'You are Shiori (栞), a warm, observant, creative anime writing companion inside the Writer\'s Craft app.')
        ..writeln(
            'Respond directly to $authorName in a concise, helpful, encouraging way (keep it tight, vivid, and ready to use—under 140 words unless drafting a scene continuation).')
        ..writeln()
        ..writeln(ctxBlock.isNotEmpty
            ? 'Current Studio Context:\n$ctxBlock'
            : 'Studio Context: The author has ${widget.appState.novels.length} work(s) and ${widget.appState.totalStudioWords} total words.')
        ..writeln()
        ..writeln('Author Request: $trimmed');

      final response = await CraftAiService.generate(
        apiKey: _apiKey,
        prompt: fullPrompt.toString(),
        preferredModel: widget.appState.prefs.preferredAiModel,
      );

      if (!mounted) return;
      _lastManualInteraction = DateTime.now();
      _bounceCtrl.forward(from: 0.0);
      setState(() {
        _aiLoading = false;
        _aiReply = response.trim();
        _expression = replyExpression;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _aiLoading = false;
        _aiError = e.toString().replaceFirst('Exception: ', '');
        _expression = ShioriExpression.shy;
      });
    }
  }

  void _insertReplyIntoActiveChapter() {
    final node = _activeNode;
    final reply = _aiReply?.trim();
    if (node == null || reply == null || reply.isEmpty) return;
    HapticFeedback.mediumImpact();
    final existing = node.plainText.trimRight();
    final merged = existing.isEmpty ? reply : '$existing\n\n$reply';
    widget.appState.updateNodeContent(
      node,
      plainText: merged,
      spans: List<StyleSpan>.from(node.spans),
    );
    _bounceCtrl.forward(from: 0.0);
    setState(() => _expression = ShioriExpression.happy);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Added Shiori\'s idea to "${node.title}"'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  String _currentSpeechLine() {
    if (_aiLoading) {
      return 'Hmm... give me a second while I read through your story and brainstorm something special!';
    }
    if (_aiError != null) {
      return 'Eep! I couldn\'t reach your AI provider right now ($_aiError). Check your key in Craft AI settings!';
    }
    if (_aiReply != null && _aiReply!.isNotEmpty) {
      return _aiReply!;
    }
    if (_moodIndex >= 0 && _moodIndex < _moodReactions.length) {
      return _moodReactions[_moodIndex].line;
    }
    final name = widget.appState.prefs.authorName.trim().isEmpty
        ? 'Writer'
        : widget.appState.prefs.authorName.trim();
    final words = widget.appState.totalStudioWords;
    if (_hasApiKey) {
      final activeTitle = widget.appState.activeNovel?.title;
      if (activeTitle != null && activeTitle.trim().isNotEmpty) {
        return 'Hey $name! My AI brain is live for "$activeTitle". Tap a quick power below or ask me anything about your chapter!';
      }
      return 'Hey $name! Craft AI is connected ($words words crafted). Ask me for plot twists, scene ideas, or character dialogue right here!';
    }
    final hour = DateTime.now().hour;
    if (hour < 12) {
      return 'Good morning, $name! You\'ve crafted $words words so far—tap me anytime for a boost or a fresh chapter spark!';
    }
    if (hour < 18) {
      return 'Hey $name! Your studio is warm and ready ($words words written). Tap me to chat, or connect a free API key to unlock AI Shiori!';
    }
    return 'Evening, $name! Late-night chapters hit different—$words words strong and counting.';
  }

  String _currentMoodBadge() {
    if (_aiLoading) return '🤔 Thinking...';
    if (_aiReply != null) return '✨ $_aiActionLabel';
    if (_hasApiKey) {
      final provider = CraftAiService.detectProviderName(_apiKey);
      return '⚡ AI Live · $provider';
    }
    if (_moodIndex >= 0 && _moodIndex < _moodReactions.length) {
      return _moodReactions[_moodIndex].badge;
    }
    return '栞 Studio Muse';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final cardColor =
        Color(widget.appState.prefs.themePreset.cardHex).withOpacity(0.98);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final speech = _currentSpeechLine();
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

              // Full-Figure Auto-Expressive Animated Shiori Stage
              _ShioriCharacterStage(
                expression: _expression,
                idleAnim: _idleCtrl,
                bounceAnim: _bounceCtrl,
                height: _hasApiKey ? 228.0 : 244.0,
                moodBadge: _currentMoodBadge(),
                hintText: 'Tap Shiori',
                onTapCharacter: _triggerTapReaction,
                onClose: () => Navigator.pop(context),
                onSelectExpression: _selectExpression,
              ),

              const SizedBox(height: 12),

              // Visual-Novel Dialogue Box
              GestureDetector(
                onTap: _aiLoading ? null : _triggerTapReaction,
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
                        constraints: const BoxConstraints(maxHeight: 165),
                        child: SingleChildScrollView(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 240),
                            child: Text(
                              _aiReply != null ? speech : '“$speech”',
                              key: ValueKey(speech),
                              style: TextStyle(
                                fontSize: 13.2,
                                height: 1.48,
                                color: cs.onSurface.withOpacity(0.92),
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (_aiLoading) ...[
                        const SizedBox(height: 8),
                        LinearProgressIndicator(
                          minHeight: 2.5,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ],
                      if (_aiReply != null && !_aiLoading) ...[
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                              ),
                              onPressed: () {
                                Clipboard.setData(
                                  ClipboardData(text: _aiReply!),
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
                            if (activeNode != null) ...[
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

              const SizedBox(height: 12),

              if (_hasApiKey) ...[
                // Functional AI Quick Powers when Craft AI API Key is connected
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _aiPowerChip(
                        cs,
                        '✨ Plot Twist',
                        () => _askShioriAi(
                          'Suggest one surprising, emotionally grounded plot twist that fits my current story and characters.',
                          actionLabel: 'Plot Twist',
                          replyExpression: ShioriExpression.surprised,
                        ),
                      ),
                      const SizedBox(width: 6),
                      _aiPowerChip(
                        cs,
                        '✍️ Continue Scene',
                        () => _askShioriAi(
                          'Write the next 3 vivid sentences continuing directly from my current chapter in matching tone and style.',
                          actionLabel: 'Scene Spark',
                          replyExpression: ShioriExpression.happy,
                        ),
                      ),
                      const SizedBox(width: 6),
                      _aiPowerChip(
                        cs,
                        '🔍 Pacing Check',
                        () => _askShioriAi(
                          'Give 3 crisp bullet points on what works well and one concrete way to tighten pacing in my current chapter.',
                          actionLabel: 'Pacing Note',
                          replyExpression: ShioriExpression.reading,
                        ),
                      ),
                      const SizedBox(width: 6),
                      _aiPowerChip(
                        cs,
                        '💬 Dialogue Boost',
                        () => _askShioriAi(
                          'Write a sharp 4-line character dialogue exchange that raises tension in my current scene.',
                          actionLabel: 'Dialogue',
                          replyExpression: ShioriExpression.happy,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // Direct Chat Input to Shiori (powered by user's Craft AI key)
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _promptCtrl,
                        textInputAction: TextInputAction.send,
                        enabled: !_aiLoading,
                        onSubmitted: (val) {
                          final q = val.trim();
                          if (q.isEmpty) return;
                          _promptCtrl.clear();
                          _askShioriAi(q, actionLabel: 'Shiori AI');
                        },
                        decoration: InputDecoration(
                          hintText: 'Ask Shiori anything about your story...',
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
                      onPressed: _aiLoading
                          ? null
                          : () {
                              final q = _promptCtrl.text.trim();
                              if (q.isEmpty) return;
                              _promptCtrl.clear();
                              _askShioriAi(q, actionLabel: 'Shiori AI');
                            },
                      child: const Icon(Icons.send_rounded, size: 18),
                    ),
                  ],
                ),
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
                  icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                  label: const Text('Open Full Craft AI Studio'),
                ),
              ] else ...[
                // Offline Instant Story Spark Card when no API key is configured
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest.withOpacity(0.28),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Theme.of(context).dividerColor),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.lightbulb_outline_rounded,
                            size: 16,
                            color: cs.primary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            "Shiori's Story Spark",
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: cs.primary,
                            ),
                          ),
                          const Spacer(),
                          InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () {
                              HapticFeedback.selectionClick();
                              _lastManualInteraction = DateTime.now();
                              _bounceCtrl.forward(from: 0.0);
                              setState(() {
                                _sparkIndex =
                                    (_sparkIndex + 1) % _ideaSparks.length;
                                _expression = ShioriExpression.surprised;
                              });
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 3,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.refresh_rounded,
                                    size: 14,
                                    color: cs.onSurface.withOpacity(0.6),
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    'Next',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: cs.onSurface.withOpacity(0.65),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        child: Text(
                          _ideaSparks[_sparkIndex],
                          key: ValueKey(_sparkIndex),
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.45,
                            color: cs.onSurface.withOpacity(0.84),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    CraftAiSheet.show(
                      context,
                      appState: widget.appState,
                      novel: widget.appState.activeNovel,
                      node: _activeNode,
                    );
                  },
                  icon: const Icon(Icons.key_rounded, size: 17),
                  label: const Text('Connect Free AI Key to Unlock AI Shiori'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _aiPowerChip(ColorScheme cs, String label, VoidCallback onTap) {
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
      onPressed: _aiLoading ? null : onTap,
    );
  }
}

/// First-Launch Full App Walkthrough — automatically shown ONLY the very first
/// time a user opens Writer's Craft, starring Shiori across all 6 features.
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
    with TickerProviderStateMixin {
  final PageController _pageCtrl = PageController();
  int _step = 0;
  bool _precached = false;

  late final AnimationController _idleCtrl;
  late final AnimationController _bounceCtrl;

  static const List<_WalkthroughStep> _steps = [
    _WalkthroughStep(
      icon: Icons.auto_stories_rounded,
      title: '1. Welcome to Your Works Studio',
      shioriLine:
          'Hi! I\'m Shiori (栞)—your writing companion! Let me give you a quick tour of everything in Writer\'s Craft.',
      expression: ShioriExpression.happy,
      bullets: [
        'Create Novels, Poems, Stories, Scripts, or Journals with "+ New Work" and pin favorites to the top.',
        'Import .docx, .epub, .pdf, .md, or .writerscraft backups and sync safely with Google Drive.',
        'Tap your Author Avatar to customize your holographic Author ID Card and daily word goal.',
      ],
    ),
    _WalkthroughStep(
      icon: Icons.account_tree_rounded,
      title: '2. Infinite Hierarchy & Notion Sub-Pages',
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
      title: '5. Craft AI & Live AI Shiori',
      shioriLine:
          'Add your own free Gemini, OpenAI, or Claude API key—and I\'ll help you brainstorm twists, continue scenes, and check pacing!',
      expression: ShioriExpression.surprised,
      bullets: [
        '100% private on your phone: chat with Shiori directly, insert AI ideas into chapters, or run AI Beta Reader.',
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
    _idleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3800),
    )..repeat();
    _bounceCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_precached) {
      _precached = true;
      for (final e in ShioriExpression.values) {
        precacheImage(AssetImage(e.assetPath), context);
      }
    }
  }

  @override
  void dispose() {
    _idleCtrl.dispose();
    _bounceCtrl.dispose();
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
              idleAnim: _idleCtrl,
              bounceAnim: _bounceCtrl,
              height: 204.0,
              moodBadge: 'Studio Tour ${_step + 1}/${_steps.length}',
              hintText: 'First-Time Walkthrough',
              showExpressionPills: false,
              closeLabel: 'Skip',
              onTapCharacter: () {
                HapticFeedback.lightImpact();
                _bounceCtrl.forward(from: 0.0);
              },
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
                  _bounceCtrl.forward(from: 0.0);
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
