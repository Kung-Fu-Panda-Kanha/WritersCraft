import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/novel_models.dart';
import '../services/craft_ai_service.dart';
import '../state/app_state.dart';

/// Interactive AI Beta Reader & Pacing Heatmap sheet for any chapter or scene.
class BetaReaderSheet extends StatefulWidget {
  final AppState appState;
  final NovelProject novel;
  final StoryNode node;

  const BetaReaderSheet({
    super.key,
    required this.appState,
    required this.novel,
    required this.node,
  });

  static Future<void> show(
    BuildContext context, {
    required AppState appState,
    required NovelProject novel,
    required StoryNode node,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BetaReaderSheet(
        appState: appState,
        novel: novel,
        node: node,
      ),
    );
  }

  @override
  State<BetaReaderSheet> createState() => _BetaReaderSheetState();
}

class _BetaReaderSheetState extends State<BetaReaderSheet> {
  BetaReaderReport? _report;
  bool _loading = true;
  ParagraphPace? _selectedPace;

  @override
  void initState() {
    super.initState();
    _runAnalysis();
  }

  Future<void> _runAnalysis() async {
    setState(() => _loading = true);
    final report = await CraftAiService.analyzeBetaReader(
      apiKey: widget.appState.prefs.geminiApiKey,
      novel: widget.novel,
      node: widget.node,
      preferredModel: widget.appState.prefs.preferredAiModel,
      runAiCritique: true,
    );
    if (!mounted) return;
    setState(() {
      _report = report;
      _selectedPace = report.paragraphPaces.isNotEmpty
          ? report.paragraphPaces.first
          : null;
      _loading = false;
    });
  }

  Color _paceColor(double intensity) {
    if (intensity >= 0.72) return const Color(0xFFF43F5E); // High tension
    if (intensity >= 0.46) return const Color(0xFFF59E0B); // Steady flow
    return const Color(0xFF38BDF8); // Calm / reflective
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF10131C) : Colors.white;
    final hasKey = widget.appState.prefs.geminiApiKey.trim().isNotEmpty;

    return DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      builder: (context, scrollCtrl) {
        return Container(
          decoration: BoxDecoration(
            color: bg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(color: cs.onSurface.withOpacity(0.1)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: cs.onSurface.withOpacity(0.22),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 14, 10),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: cs.primary.withOpacity(0.14),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(Icons.analytics_rounded,
                          size: 20, color: cs.primary),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'AI Beta Reader & Pacing Heatmap',
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            widget.node.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurface.withOpacity(0.6),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Refresh analysis',
                      icon: const Icon(Icons.refresh_rounded, size: 20),
                      onPressed: _loading ? null : _runAnalysis,
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: _loading
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const CircularProgressIndicator(strokeWidth: 2.5),
                            const SizedBox(height: 12),
                            Text(
                              hasKey
                                  ? 'Scanning pacing, dialogue & lore continuity...'
                                  : 'Computing pacing heatmap & prose metrics...',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: cs.onSurface.withOpacity(0.65),
                              ),
                            ),
                          ],
                        ),
                      )
                    : _buildBody(context, scrollCtrl, cs, hasKey),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBody(
    BuildContext context,
    ScrollController scrollCtrl,
    ColorScheme cs,
    bool hasKey,
  ) {
    final r = _report!;
    return ListView(
      controller: scrollCtrl,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 28),
      children: [
        // Top KPI Row
        Row(
          children: [
            _MetricCard(
              label: 'Words',
              value: '${r.totalWords}',
              color: cs.primary,
            ),
            const SizedBox(width: 8),
            _MetricCard(
              label: 'Dialogue',
              value: '${r.dialoguePercent}%',
              color: const Color(0xFF10B981),
            ),
            const SizedBox(width: 8),
            _MetricCard(
              label: 'Avg Sentence',
              value: '${r.avgSentenceWords.toStringAsFixed(1)}w',
              color: const Color(0xFFF59E0B),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Pacing Heatmap Strip
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest.withOpacity(0.35),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: cs.onSurface.withOpacity(0.08)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text(
                    'PARAGRAPH PACING HEATMAP',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const Spacer(),
                  _LegendDot(color: const Color(0xFF38BDF8), label: 'Calm'),
                  const SizedBox(width: 8),
                  _LegendDot(color: const Color(0xFFF59E0B), label: 'Steady'),
                  const SizedBox(width: 8),
                  _LegendDot(color: const Color(0xFFF43F5E), label: 'Tense'),
                ],
              ),
              const SizedBox(height: 12),
              if (r.paragraphPaces.isEmpty)
                Text(
                  'Write a few paragraphs to visualize your scene pacing.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: cs.onSurface.withOpacity(0.6),
                  ),
                )
              else if (r.paragraphPaces.length <= 24)
                SizedBox(
                  height: 54,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: r.paragraphPaces.map((p) {
                      final isSel = _selectedPace?.index == p.index;
                      final barColor = _paceColor(p.intensity);
                      return Expanded(
                        child: GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _selectedPace = p);
                          },
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 1.5),
                            height: 16 + (p.intensity * 36),
                            decoration: BoxDecoration(
                              color: barColor.withOpacity(isSel ? 1.0 : 0.72),
                              borderRadius: BorderRadius.circular(4),
                              border: isSel
                                  ? Border.all(color: cs.onSurface, width: 1.5)
                                  : null,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                )
              else
                SizedBox(
                  height: 54,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: r.paragraphPaces.map((p) {
                        final isSel = _selectedPace?.index == p.index;
                        final barColor = _paceColor(p.intensity);
                        return GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _selectedPace = p);
                          },
                          child: Container(
                            width: 10,
                            margin: const EdgeInsets.symmetric(horizontal: 1.5),
                            height: 16 + (p.intensity * 36),
                            decoration: BoxDecoration(
                              color: barColor.withOpacity(isSel ? 1.0 : 0.72),
                              borderRadius: BorderRadius.circular(4),
                              border: isSel
                                  ? Border.all(color: cs.onSurface, width: 1.5)
                                  : null,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
              if (_selectedPace != null) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: cs.surface.withOpacity(0.75),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Paragraph ${_selectedPace!.index} · ${_selectedPace!.label}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: _paceColor(_selectedPace!.intensity),
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '${_selectedPace!.wordCount} words',
                            style: TextStyle(
                              fontSize: 11,
                              color: cs.onSurface.withOpacity(0.55),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _selectedPace!.preview,
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurface.withOpacity(0.8),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Text(
                r.pacingVerdict,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: cs.onSurface.withOpacity(0.82),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Filler Word Radar
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest.withOpacity(0.35),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: cs.onSurface.withOpacity(0.08)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'CRUTCH / FILLER WORD RADAR',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 8),
              if (r.topFillerWords.isEmpty)
                Text(
                  'Clean prose! No repeated filler words detected.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: const Color(0xFF10B981),
                    fontWeight: FontWeight.w600,
                  ),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: r.topFillerWords.entries.map((e) {
                    return Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text(
                        '"${e.key}" × ${e.value}',
                        style: const TextStyle(fontSize: 11.5),
                      ),
                    );
                  }).toList(),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Craft AI Beta Reader Critique & Lore Check
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: cs.primary.withOpacity(0.08),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: cs.primary.withOpacity(0.24)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.auto_awesome_rounded, size: 16, color: cs.primary),
                  const SizedBox(width: 6),
                  Text(
                    'CRAFT AI BETA READER',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                      color: cs.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (!hasKey)
                Text(
                  'Add an AI API key in Craft AI to unlock full story critique and Lorebook continuity checks.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: cs.onSurface.withOpacity(0.75),
                  ),
                )
              else if (r.aiCritique == null || r.aiCritique!.isEmpty)
                Text(
                  'Write at least 25 words for a deep Craft AI Beta Reader critique.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: cs.onSurface.withOpacity(0.75),
                  ),
                )
              else
                Text(
                  r.aiCritique!,
                  style: const TextStyle(fontSize: 13, height: 1.45),
                ),
              if (r.loreWarnings.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text(
                  'Lore & Continuity Notes:',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFF59E0B),
                  ),
                ),
                const SizedBox(height: 4),
                for (final w in r.loreWarnings)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      '• $w',
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurface.withOpacity(0.85),
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _MetricCard({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withOpacity(0.25)),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                color: cs.onSurface.withOpacity(0.65),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            color: Theme.of(context).colorScheme.onSurface.withOpacity(0.65),
          ),
        ),
      ],
    );
  }
}
