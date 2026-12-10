import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import '../models/novel_models.dart';
import '../state/app_state.dart';

/// NovelCraft 8.0 Writer's Craft Lab:
/// 1) Plot Timeline (persisted chronological story milestones)
/// 2) Quick Idea Scratchpad (global instant capture tray)
/// 3) Prose Analyzer (overused word detector, dialogue %, book-length & print page estimator)
/// 4) Portable `.writerscraft` Full Backup Export/Import
class WriterExtrasSheet extends StatefulWidget {
  final AppState appState;
  final int initialTab;

  const WriterExtrasSheet({
    super.key,
    required this.appState,
    this.initialTab = 0,
  });

  static Future<void> show(
    BuildContext context,
    AppState appState, {
    int initialTab = 0,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => WriterExtrasSheet(
        appState: appState,
        initialTab: initialTab,
      ),
    );
  }

  @override
  State<WriterExtrasSheet> createState() => _WriterExtrasSheetState();
}

class _WriterExtrasSheetState extends State<WriterExtrasSheet> {
  late int _tab;
  late TextEditingController _scratchCtrl;

  static const _stopWords = {
    'the', 'and', 'for', 'that', 'with', 'this', 'from', 'have', 'were',
    'they', 'their', 'what', 'when', 'where', 'which', 'into', 'about',
    'there', 'would', 'could', 'should', 'been', 'will', 'your', 'just',
    'like', 'then', 'than', 'them', 'over', 'some', 'only', 'also', 'back',
  };

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab;
    _scratchCtrl =
        TextEditingController(text: widget.appState.prefs.studioScratchpad);
  }

  @override
  void dispose() {
    _scratchCtrl.dispose();
    super.dispose();
  }

  Future<void> _addTimelineEvent(NovelProject novel) async {
    final eraCtrl = TextEditingController();
    final titleCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Timeline Event'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: eraCtrl,
              decoration: const InputDecoration(
                labelText: 'Date / Era / Day (e.g., Day 1 · Monsoon)',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: titleCtrl,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Event Title',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: notesCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Consequence / Notes',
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
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (ok == true && titleCtrl.text.trim().isNotEmpty) {
      HapticFeedback.selectionClick();
      widget.appState.addTimelineEvent(
        novel,
        TimelineEvent(
          era: eraCtrl.text.trim().isEmpty ? 'Milestone' : eraCtrl.text.trim(),
          title: titleCtrl.text.trim(),
          notes: notesCtrl.text.trim(),
        ),
      );
      if (mounted) setState(() {});
    }
  }

  Future<void> _exportPortableBackup() async {
    try {
      await widget.appState.saveNow();
      final archive = Archive();
      final jsonBytes =
          utf8.encode(NovelProject.encodeLibrary(widget.appState.novels));
      archive.addFile(ArchiveFile('library.json', jsonBytes.length, jsonBytes));
      final zipBytes = ZipEncoder().encode(archive);
      if (zipBytes == null) throw Exception('Zip encoding failed');
      final u8 = Uint8List.fromList(zipBytes);
      String? saved;
      try {
        saved = await FilePicker.platform.saveFile(
          dialogTitle: "Save Portable Writer's Craft Backup",
          fileName: 'WritersCraft_Backup.writerscraft',
          bytes: u8,
        );
      } catch (_) {}
      if (saved == null || saved.isEmpty) {
        final dir = await getApplicationDocumentsDirectory();
        final outDir = Directory(
          '${dir.path}${Platform.pathSeparator}NovelCraft${Platform.pathSeparator}Exports',
        );
        if (!await outDir.exists()) await outDir.create(recursive: true);
        final f =
            File('${outDir.path}${Platform.pathSeparator}WritersCraft_Backup.writerscraft');
        await f.writeAsBytes(u8, flush: true);
        saved = f.path;
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Saved portable backup: $saved')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Backup failed: $e')),
      );
    }
  }

  String _classifyBookLength(int words) {
    if (words < 7500) return 'Short Story';
    if (words < 17500) return 'Novelette';
    if (words < 40000) return 'Novella';
    return 'Full Novel';
  }

  List<MapEntry<String, int>> _topRepeatedWords(String text) {
    final cleaned = text
        .replaceAll(inlineImageTokenRegex, ' ')
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z\s]'), ' ');
    final counts = <String, int>{};
    for (final w in cleaned.split(RegExp(r'\s+'))) {
      if (w.length < 4 || _stopWords.contains(w)) continue;
      counts[w] = (counts[w] ?? 0) + 1;
    }
    final list = counts.entries.where((e) => e.value >= 3).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return list.take(8).toList();
  }

  @override
  Widget build(BuildContext context) {
    final novel = widget.appState.activeNovel;
    final node = widget.appState.activeNodePath?.node;
    final cs = Theme.of(context).colorScheme;
    final totalWords = novel?.totalWordCount ?? 0;
    final printPages = (totalWords / 250).ceil().clamp(1, 99999);
    final pageText = (node?.plainText ?? '').replaceAll(inlineImageTokenRegex, '');
    final repeated = _topRepeatedWords(pageText);

    return Container(
      height: MediaQuery.of(context).size.height * 0.82,
      decoration: BoxDecoration(
        color: Color(widget.appState.prefs.themePreset.cardHex).withOpacity(0.98),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
            child: Row(
              children: [
                Icon(Icons.auto_fix_high_rounded, color: cs.primary, size: 20),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Craft Lab & Timeline',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                ),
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
                ButtonSegment(value: 0, label: Text('Timeline', style: TextStyle(fontSize: 11.5))),
                ButtonSegment(value: 1, label: Text('Scratchpad', style: TextStyle(fontSize: 11.5))),
                ButtonSegment(value: 2, label: Text('Analyzer', style: TextStyle(fontSize: 11.5))),
              ],
              selected: {_tab},
              onSelectionChanged: (s) => setState(() => _tab = s.first),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 28),
              children: _tab == 0
                  ? [
                      if (novel != null) ...[
                        Align(
                          alignment: Alignment.centerRight,
                          child: FilledButton.tonalIcon(
                            onPressed: () => _addTimelineEvent(novel),
                            icon: const Icon(Icons.add_rounded, size: 16),
                            label: const Text('Add Event'),
                          ),
                        ),
                        const SizedBox(height: 10),
                        if (novel.timelineEvents.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 36),
                            child: Text(
                              'Map out major plot turns, dates, and arcs chronologically so your continuity stays airtight.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                color: cs.onSurface.withOpacity(0.55),
                              ),
                            ),
                          )
                        else
                          ...novel.timelineEvents.map((ev) => Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: cs.onSurface.withOpacity(0.04),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                      color: Theme.of(context).dividerColor),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      width: 8,
                                      height: 8,
                                      margin: const EdgeInsets.only(top: 5),
                                      decoration: BoxDecoration(
                                        color: cs.primary,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            ev.era.toUpperCase(),
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: 1.0,
                                              color: cs.primary,
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            ev.title,
                                            style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          if (ev.notes.isNotEmpty) ...[
                                            const SizedBox(height: 4),
                                            Text(
                                              ev.notes,
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                color: cs.onSurface
                                                    .withOpacity(0.65),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      icon: const Icon(
                                          Icons.delete_outline_rounded,
                                          size: 18),
                                      onPressed: () {
                                        widget.appState
                                            .removeTimelineEvent(novel, ev.id);
                                        setState(() {});
                                      },
                                    ),
                                  ],
                                ),
                              )),
                      ],
                    ]
                  : _tab == 1
                      ? [
                          Text(
                            'Quick Idea Scratchpad — auto-saves globally across all novels for 2 AM dialogue lines and plot twists.',
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurface.withOpacity(0.6),
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _scratchCtrl,
                            maxLines: 12,
                            decoration: InputDecoration(
                              hintText: 'Capture raw lines, twists, or reminders...',
                              filled: true,
                              fillColor: cs.onSurface.withOpacity(0.04),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            onChanged: (v) => widget.appState
                                .updatePreferences(studioScratchpad: v),
                          ),
                          const SizedBox(height: 14),
                          OutlinedButton.icon(
                            onPressed: _exportPortableBackup,
                            icon: const Icon(Icons.archive_outlined, size: 17),
                            label: const Text(
                                'Export Portable .writerscraft Full Backup'),
                          ),
                        ]
                      : [
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: cs.onSurface.withOpacity(0.04),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                  color: Theme.of(context).dividerColor),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceAround,
                              children: [
                                Column(
                                  children: [
                                    Text(
                                      _classifyBookLength(totalWords),
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15,
                                        color: cs.primary,
                                      ),
                                    ),
                                    const Text('Book Class',
                                        style: TextStyle(fontSize: 11)),
                                  ],
                                ),
                                Column(
                                  children: [
                                    Text(
                                      '~$printPages pp',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15,
                                        color: cs.primary,
                                      ),
                                    ),
                                    const Text('Est. Print Pages',
                                        style: TextStyle(fontSize: 11)),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'Overused Words on Active Page (3+ occurrences)',
                            style: TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 13),
                          ),
                          const SizedBox(height: 8),
                          if (repeated.isEmpty)
                            Text(
                              'No repeated words flagged on this page yet — clean prose!',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: cs.onSurface.withOpacity(0.55),
                              ),
                            )
                          else
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: repeated
                                  .map((e) => Chip(
                                        label: Text('${e.key} (${e.value}×)',
                                            style:
                                                const TextStyle(fontSize: 12)),
                                      ))
                                  .toList(),
                            ),
                        ],
            ),
          ),
        ],
      ),
    );
  }
}
