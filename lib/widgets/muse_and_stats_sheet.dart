import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../state/app_state.dart';

/// Practical Writer's Toolkit:
/// 1) Live Writing Sprint Timer (15 / 25 / 45 min + live words written & WPM)
/// 2) Story Pacing & Word Stats
/// 3) Writer's Muse (Plot Sparks, Conflict Prompts, Sensory Details & Names with 1-tap Copy)
class MuseAndStatsSheet extends StatefulWidget {
  final AppState appState;

  const MuseAndStatsSheet({super.key, required this.appState});

  static Future<void> show(BuildContext context, AppState appState) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => MuseAndStatsSheet(appState: appState),
    );
  }

  @override
  State<MuseAndStatsSheet> createState() => _MuseAndStatsSheetState();
}

class _MuseAndStatsSheetState extends State<MuseAndStatsSheet> {
  final _rng = math.Random();
  int _tab = 0;

  // Writing Sprint state
  int _sprintMinutes = 15;
  int _remainingSeconds = 15 * 60;
  bool _running = false;
  int? _startWordCount;
  Timer? _timer;

  static const _plotSparks = [
    'A trusted ally quietly burns a letter seconds before the protagonist enters.',
    'The map everyone has been following turns out to be missing an entire hidden district.',
    'During a sudden monsoon blackout, two rivals are forced to shelter in the same archive.',
    'An old photograph reveals the mentor was present on the night the city vanished.',
    'A minor character from Chapter 1 returns holding the exact key the protagonist lost.',
    'The prophecy was mistranslated — the hero and the antagonist were originally the same person.',
    'A locked music box plays a melody only one character recognizes from childhood.',
    'Someone alters a single date in the public ledger, erasing an entire bloodline.',
  ];

  static const _sceneConflicts = [
    'Two characters want the same object, but neither can admit why out loud.',
    'A quiet conversation is interrupted by someone who should be dead or miles away.',
    'The protagonist must lie to protect someone who immediately sees through it.',
    'An escape route is blocked by the very person they came to rescue.',
    'A deadline moves forward by twelve hours with no warning.',
  ];

  static const _names = [
    'Aarav Sen', 'Mira Das', 'Kabir Mohanty', 'Ananya Roy', 'Devika Nair',
    'Rohan Patnaik', 'Zara Qureshi', 'Kaelen Vey', 'Lyra Ashworth', 'Soren Takahashi',
    'Nadia Haddad', 'Elara Vance', 'Vikram Rathore', 'Tanya Chatterjee', 'Ishan Verma',
    'Selene Ward', 'Arjun Rao', 'Meera Kulkarni', 'Darius Voss', 'Rhea Sengupta',
  ];

  late String _currentSpark;
  late String _currentConflict;
  late String _currentName;

  @override
  void initState() {
    super.initState();
    _currentSpark = _plotSparks.first;
    _currentConflict = _sceneConflicts.first;
    _currentName = _names.first;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _selectDuration(int mins) {
    _timer?.cancel();
    setState(() {
      _sprintMinutes = mins;
      _remainingSeconds = mins * 60;
      _running = false;
      _startWordCount = null;
    });
  }

  void _toggleSprint() {
    if (_running) {
      _timer?.cancel();
      setState(() => _running = false);
      return;
    }
    _startWordCount ??= widget.appState.activeNovel?.totalWordCount ?? 0;
    setState(() => _running = true);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_remainingSeconds <= 1) {
        t.cancel();
        setState(() {
          _remainingSeconds = 0;
          _running = false;
        });
      } else {
        setState(() => _remainingSeconds--);
      }
    });
  }

  void _resetSprint() {
    _timer?.cancel();
    setState(() {
      _remainingSeconds = _sprintMinutes * 60;
      _running = false;
      _startWordCount = null;
    });
  }

  Future<void> _copyText(String value, String label) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Copied $label to clipboard'),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  String _formatTimer(int totalSec) {
    final m = (totalSec ~/ 60).toString().padLeft(2, '0');
    final s = (totalSec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final novel = widget.appState.activeNovel;
    final prefs = widget.appState.prefs;
    final colorScheme = Theme.of(context).colorScheme;

    final totalWords = novel?.totalWordCount ?? 0;
    final readingMins = math.max(1, (totalWords / 220).ceil());
    final sprintWords =
        _startWordCount == null ? 0 : math.max(0, totalWords - _startWordCount!);
    final elapsedSeconds = (_sprintMinutes * 60) - _remainingSeconds;
    final wpm = elapsedSeconds >= 10
        ? ((sprintWords * 60) / elapsedSeconds).round()
        : 0;

    return Container(
      height: MediaQuery.of(context).size.height * 0.78,
      decoration: BoxDecoration(
        color: Color(prefs.themePreset.cardHex).withOpacity(0.98),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
            child: Row(
              children: [
                Icon(Icons.insights_rounded, color: colorScheme.primary, size: 20),
                const SizedBox(width: 10),
                const Text(
                  'Sprint, Stats & Muse',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 0, label: Text('Sprint')),
                ButtonSegment(value: 1, label: Text('Stats')),
                ButtonSegment(value: 2, label: Text('Muse')),
              ],
              selected: {_tab},
              onSelectionChanged: (s) => setState(() => _tab = s.first),
            ),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              children: _tab == 0
                  ? [
                      // Writing Sprint Timer Card
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: colorScheme.onSurface.withOpacity(0.04),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: Theme.of(context).dividerColor,
                          ),
                        ),
                        child: Column(
                          children: [
                            Text(
                              'WRITING SPRINT',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.4,
                                color: colorScheme.onSurface.withOpacity(0.5),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              _formatTimer(_remainingSeconds),
                              style: TextStyle(
                                fontSize: 48,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 2,
                                color: colorScheme.primary,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              children: [15, 25, 45].map((m) {
                                final sel = _sprintMinutes == m;
                                return ChoiceChip(
                                  label: Text('$m min'),
                                  selected: sel,
                                  onSelected: (_) => _selectDuration(m),
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 16),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                FilledButton.icon(
                                  onPressed: _toggleSprint,
                                  icon: Icon(
                                    _running
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                  ),
                                  label: Text(_running ? 'Pause' : 'Start Sprint'),
                                ),
                                const SizedBox(width: 10),
                                OutlinedButton(
                                  onPressed: _resetSprint,
                                  child: const Text('Reset'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 18),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                _MiniMetric(
                                  label: 'Sprint Words',
                                  value: '+$sprintWords',
                                ),
                                _MiniMetric(
                                  label: 'Pace',
                                  value: '$wpm wpm',
                                ),
                                _MiniMetric(
                                  label: 'Novel Total',
                                  value: '$totalWords',
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ]
                  : _tab == 1
                      ? [
                          if (novel != null) ...[
                            Container(
                              padding: const EdgeInsets.all(14),
                              margin: const EdgeInsets.only(bottom: 14),
                              decoration: BoxDecoration(
                                color: colorScheme.onSurface.withOpacity(0.04),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: Theme.of(context).dividerColor),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        'DAILY STREAK · ${novel.currentStreakDays} DAYS',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 1.1,
                                          color: colorScheme.primary,
                                        ),
                                      ),
                                      const Spacer(),
                                      Text(
                                        '${novel.todayWords} / ${novel.dailyWordGoal}w today',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: colorScheme.onSurface.withOpacity(0.65),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: LinearProgressIndicator(
                                      value: (novel.todayWords / math.max(1, novel.dailyWordGoal)).clamp(0.0, 1.0),
                                      minHeight: 6,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 4,
                                    runSpacing: 4,
                                    children: List.generate(28, (i) {
                                      final day = DateTime.now().subtract(Duration(days: 27 - i));
                                      final key = '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
                                      final w = novel.dailyWordLog[key] ?? 0;
                                      final intensity = w == 0 ? 0.08 : (0.3 + (w / math.max(1, novel.dailyWordGoal)) * 0.7).clamp(0.3, 1.0);
                                      return Container(
                                        width: 14,
                                        height: 14,
                                        decoration: BoxDecoration(
                                          color: colorScheme.primary.withOpacity(intensity),
                                          borderRadius: BorderRadius.circular(3),
                                        ),
                                      );
                                    }),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              _StatTile(label: 'Total Words', value: '$totalWords'),
                              _StatTile(label: 'Est. Reading', value: '$readingMins min'),
                              _StatTile(label: 'Arcs', value: '${novel?.totalArcs ?? 0}'),
                              _StatTile(
                                label: 'Chapters',
                                value: '${novel?.totalChapters ?? 0}',
                              ),
                              _StatTile(
                                label: 'Units',
                                value: '${novel?.totalUnits ?? 0}',
                              ),
                            ],
                          ),
                          const SizedBox(height: 20),
                          const Text(
                            'Top-Level Pacing Breakdown',
                            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                          ),
                          const SizedBox(height: 10),
                          if (novel != null)
                            ...novel.nodes.map((node) {
                              final frac = totalWords == 0
                                  ? 0.0
                                  : (node.totalWordCount / totalWords).clamp(0.0, 1.0);
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            node.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          '${node.totalWordCount}w',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: colorScheme.primary,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 5),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(4),
                                      child: LinearProgressIndicator(
                                        value: frac,
                                        minHeight: 6,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }),
                        ]
                      : [
                          _MuseCard(
                            kicker: 'PLOT TWIST SPARK',
                            body: _currentSpark,
                            onShuffle: () => setState(() {
                              _currentSpark =
                                  _plotSparks[_rng.nextInt(_plotSparks.length)];
                            }),
                            onCopy: () => _copyText(_currentSpark, 'plot spark'),
                          ),
                          const SizedBox(height: 12),
                          _MuseCard(
                            kicker: 'SCENE TENSION PROMPT',
                            body: _currentConflict,
                            onShuffle: () => setState(() {
                              _currentConflict = _sceneConflicts[
                                  _rng.nextInt(_sceneConflicts.length)];
                            }),
                            onCopy: () =>
                                _copyText(_currentConflict, 'scene prompt'),
                          ),
                          const SizedBox(height: 12),
                          _MuseCard(
                            kicker: 'CHARACTER NAME',
                            body: _currentName,
                            largeBody: true,
                            onShuffle: () => setState(() {
                              _currentName =
                                  _names[_rng.nextInt(_names.length)];
                            }),
                            onCopy: () => _copyText(_currentName, 'name'),
                          ),
                        ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MuseCard extends StatelessWidget {
  final String kicker;
  final String body;
  final bool largeBody;
  final VoidCallback onShuffle;
  final VoidCallback onCopy;

  const _MuseCard({
    required this.kicker,
    required this.body,
    this.largeBody = false,
    required this.onShuffle,
    required this.onCopy,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cs.onSurface.withOpacity(0.04),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            kicker,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
              color: cs.onSurface.withOpacity(0.5),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            body,
            style: TextStyle(
              fontSize: largeBody ? 20 : 14.5,
              fontWeight: largeBody ? FontWeight.w800 : FontWeight.w400,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              FilledButton.tonalIcon(
                onPressed: onShuffle,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('New'),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: onCopy,
                icon: const Icon(Icons.copy_rounded, size: 15),
                label: const Text('Copy'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniMetric extends StatelessWidget {
  final String label;
  final String value;

  const _MiniMetric({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: cs.onSurface,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: cs.onSurface.withOpacity(0.5),
          ),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final String value;

  const _StatTile({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: 106,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.onSurface.withOpacity(0.04),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: cs.primary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: cs.onSurface.withOpacity(0.55),
            ),
          ),
        ],
      ),
    );
  }
}
