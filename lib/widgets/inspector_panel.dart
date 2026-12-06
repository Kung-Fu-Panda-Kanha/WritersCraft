import 'package:flutter/material.dart';
import '../models/novel_models.dart';
import '../state/app_state.dart';
import 'hierarchy_sidebar.dart';

class InspectorPanel extends StatefulWidget {
  final AppState appState;

  const InspectorPanel({super.key, required this.appState});

  @override
  State<InspectorPanel> createState() => _InspectorPanelState();
}

class _InspectorPanelState extends State<InspectorPanel> {
  final _povController = TextEditingController();
  final _settingController = TextEditingController();
  final _notesController = TextEditingController();
  String? _loadedNodeId;

  @override
  void dispose() {
    _povController.dispose();
    _settingController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _syncFields(StoryNode node) {
    if (_loadedNodeId == node.id) return;
    _loadedNodeId = node.id;
    _povController.text = node.povCharacter;
    _settingController.text = node.setting;
    _notesController.text = node.notes;
  }

  @override
  Widget build(BuildContext context) {
    final path = widget.appState.activeNodePath;
    final colorScheme = Theme.of(context).colorScheme;

    if (path == null) {
      return Container(
        color: Theme.of(context).cardTheme.color,
        padding: const EdgeInsets.all(20),
        child: Center(
          child: Text(
            'Select any page to inspect metadata, switch page type, and track goals.',
            textAlign: TextAlign.center,
            style: TextStyle(color: colorScheme.onSurface.withOpacity(0.55)),
          ),
        ),
      );
    }

    final node = path.node;
    _syncFields(node);

    final goal = node.targetWordCount <= 0 ? 1500 : node.targetWordCount;
    final progress = (node.totalWordCount / goal).clamp(0.0, 1.0);

    return Container(
      color: Theme.of(context).cardTheme.color,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'PAGE INSPECTOR',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
            ),
          ),
          const SizedBox(height: 12),

          // Flexible Page Type Switcher
          const Text('Page Type',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: NodeType.values.map((t) {
              final selected = node.type == t;
              return ChoiceChip(
                avatar: Icon(
                  HierarchySidebar.iconForType(t),
                  size: 15,
                  color: Color(t.defaultColorValue),
                ),
                label: Text(path.novel.labelForType(t), style: const TextStyle(fontSize: 12)),
                selected: selected,
                onSelected: (_) => widget.appState.changeNodeType(node, t),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),

          // Status Selector
          const Text('Status',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: WritingStatus.values.map((status) {
              final selected = node.status == status;
              return ChoiceChip(
                label: Text(status.label, style: const TextStyle(fontSize: 12)),
                selected: selected,
                selectedColor: Color(status.colorValue).withOpacity(0.24),
                onSelected: (_) =>
                    widget.appState.updateNodeMeta(node, status: status),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),

          // POV Character
          TextField(
            controller: _povController,
            decoration: const InputDecoration(
              labelText: 'POV Character',
              hintText: 'e.g., Aarav',
              prefixIcon: Icon(Icons.person_outline_rounded, size: 18),
              border: OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (val) =>
                widget.appState.updateNodeMeta(node, povCharacter: val),
          ),
          const SizedBox(height: 12),

          // Setting / Location
          TextField(
            controller: _settingController,
            decoration: const InputDecoration(
              labelText: 'Setting / Location',
              hintText: 'e.g., Old Riverfront Study',
              prefixIcon: Icon(Icons.place_outlined, size: 18),
              border: OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (val) =>
                widget.appState.updateNodeMeta(node, setting: val),
          ),
          const SizedBox(height: 12),

          // Notes
          TextField(
            controller: _notesController,
            maxLines: 5,
            decoration: const InputDecoration(
              labelText: 'Notes & Plot Beats',
              hintText: 'Foreshadowing, continuity, or scene beats...',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
            ),
            onChanged: (val) => widget.appState.updateNodeMeta(node, notes: val),
          ),

          const SizedBox(height: 18),
          Divider(color: Theme.of(context).dividerColor),
          const SizedBox(height: 12),

          // Interactive Word Goal Card
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest.withOpacity(0.35),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      '${path.novel.labelForType(node.type)} Word Goal',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${(progress * 100).round()}%',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: colorScheme.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '${node.totalWordCount} / $goal words',
                  style: TextStyle(
                    fontSize: 13,
                    color: colorScheme.onSurface.withOpacity(0.75),
                  ),
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 7,
                  ),
                ),
                const SizedBox(height: 8),
                Slider(
                  value: goal.toDouble().clamp(250, 10000),
                  min: 250,
                  max: 10000,
                  divisions: 39,
                  label: '$goal words',
                  onChanged: (v) => widget.appState.updateNodeMeta(
                    node,
                    targetWordCount: v.round(),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),
          FilledButton.tonalIcon(
            onPressed: () async {
              final exportPath = await widget.appState.exportActiveNovel();
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    exportPath != null
                        ? 'Exported Markdown to: $exportPath'
                        : 'Export failed.',
                  ),
                ),
              );
            },
            icon: const Icon(Icons.download_rounded, size: 18),
            label: const Text('Export Novel (.md)'),
          ),
        ],
      ),
    );
  }
}
