import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/novel_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'page_style_sheet.dart';

class HierarchySidebar extends StatelessWidget {
  final AppState appState;
  final VoidCallback? onNodeSelected;

  const HierarchySidebar({
    super.key,
    required this.appState,
    this.onNodeSelected,
  });

  static IconData iconForType(NodeType type) {
    switch (type) {
      case NodeType.arc:
        return Icons.auto_stories_rounded;
      case NodeType.subArc:
        return Icons.account_tree_rounded;
      case NodeType.chapter:
        return Icons.menu_book_rounded;
      case NodeType.unit:
        return Icons.description_outlined;
    }
  }

  static String shortTagForType(NodeType type) {
    switch (type) {
      case NodeType.arc:
        return 'ARC';
      case NodeType.subArc:
        return 'SUB';
      case NodeType.chapter:
        return 'CH';
      case NodeType.unit:
        return 'UNIT';
    }
  }

  @override
  Widget build(BuildContext context) {
    final novel = appState.activeNovel;
    if (novel == null) return const SizedBox.shrink();

    final query = appState.searchQuery.trim().toLowerCase();
    final activeNodeId = appState.activeNodePath?.node.id;
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      color: Theme.of(context).cardTheme.color,
      child: Column(
        children: [
          // Novel Header & Flexible Root Add Button
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 10, 10),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 30,
                  decoration: BoxDecoration(
                    color: Color(novel.coverColorValue),
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        novel.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      Text(
                        '${novel.totalWordCount} words · ${novel.nodes.length} top pages',
                        style: TextStyle(
                          fontSize: 11,
                          color: colorScheme.onSurface.withOpacity(0.6),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Rename Hierarchy Levels (Arc/Sub-Arc/Chapter/Unit)',
                  icon: const Icon(Icons.label_outline_rounded, size: 19),
                  onPressed: () => _showHierarchyLabelsDialog(context, novel),
                ),
                PopupMenuButton<NodeType>(
                  tooltip: 'Add Top-Level Page (Arc, Sub-Arc, Chapter, or Unit)',
                  icon: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.add_rounded,
                      size: 18,
                      color: colorScheme.onPrimaryContainer,
                    ),
                  ),
                  onSelected: (type) => _showNameDialog(
                    context,
                    title: 'New ${type.label}',
                    hint: 'Enter ${type.label.toLowerCase()} title...',
                    onSubmit: (val) {
                      appState.addRootNode(type, val);
                      onNodeSelected?.call();
                    },
                  ),
                  itemBuilder: (_) => NodeType.values
                      .map(
                        (type) => PopupMenuItem(
                          value: type,
                          child: Row(
                            children: [
                              Icon(iconForType(type),
                                  size: 17, color: Color(type.defaultColorValue)),
                              const SizedBox(width: 10),
                              Text('Add ${novel.labelForType(type)}'),
                            ],
                          ),
                        ),
                      )
                      .toList(),
                ),
              ],
            ),
          ),

          // Search Box
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: TextField(
              onChanged: appState.setSearchQuery,
              decoration: InputDecoration(
                hintText: 'Search any arc, chapter, unit...',
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
                isDense: true,
                filled: true,
                fillColor: colorScheme.surfaceContainerHighest.withOpacity(0.35),
                contentPadding: const EdgeInsets.symmetric(vertical: 9),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
              style: const TextStyle(fontSize: 13),
            ),
          ),

          Divider(height: 1, color: Theme.of(context).dividerColor),

          // Flexible Recursive Tree
          Expanded(
            child: novel.nodes.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.account_tree_outlined,
                            size: 40,
                            color: colorScheme.primary.withOpacity(0.4),
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'Start Your Outline',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Add an Arc, Chapter, or Unit in any order you prefer.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: colorScheme.onSurface.withOpacity(0.6),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            alignment: WrapAlignment.center,
                            children: NodeType.values.map((t) {
                              return ActionChip(
                                avatar: Icon(iconForType(t), size: 15),
                                label: Text(t.label, style: const TextStyle(fontSize: 12)),
                                onPressed: () => _showNameDialog(
                                  context,
                                  title: 'New ${t.label}',
                                  hint: 'Enter ${t.label.toLowerCase()} title...',
                                  onSubmit: (val) {
                                    appState.addRootNode(t, val);
                                    onNodeSelected?.call();
                                  },
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: novel.nodes.length,
                    itemBuilder: (context, idx) {
                      final node = novel.nodes[idx];
                      if (query.isNotEmpty && !_nodeMatches(node, query)) {
                        return const SizedBox.shrink();
                      }
                      return _buildNodeBranch(
                        context,
                        siblings: novel.nodes,
                        node: node,
                        index: idx,
                        depth: 0,
                        activeNodeId: activeNodeId,
                        query: query,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  bool _nodeMatches(StoryNode node, String q) {
    if (node.title.toLowerCase().contains(q) ||
        node.plainText.toLowerCase().contains(q) ||
        node.povCharacter.toLowerCase().contains(q)) {
      return true;
    }
    return node.children.any((c) => _nodeMatches(c, q));
  }

  Widget _buildNodeBranch(
    BuildContext context, {
    required List<StoryNode> siblings,
    required StoryNode node,
    required int index,
    required int depth,
    required String? activeNodeId,
    required String query,
  }) {
    final isExpanded = query.isNotEmpty || node.isExpanded;
    final hasChildren = node.children.isNotEmpty;
    final isSelected = node.id == activeNodeId;
    final indent = (depth * 14.0).clamp(0.0, 56.0);

    final rowWidget = _InteractiveTreeRow(
          indent: indent,
          isExpanded: isExpanded,
          hasChildren: hasChildren,
          isSelected: isSelected,
          node: node,
          onSelect: () {
            appState.selectNode(node.id);
            onNodeSelected?.call();
          },
          onToggleExpand: () => appState.toggleNodeExpanded(node),
          onAddChild: (childType) => _showNameDialog(
            context,
            title: 'New ${childType.label} inside "${node.title}"',
            hint: 'Enter ${childType.label.toLowerCase()} title...',
            onSubmit: (val) {
              appState.addChildNode(node, childType, val);
              onNodeSelected?.call();
            },
          ),
          canMoveUp: index > 0,
          canMoveDown: index < siblings.length - 1,
          onMenuAction: (action) {
            if (action == 'rename') {
              final activeNovel = appState.activeNovel;
              if (activeNovel != null) {
                PageStyleSheet.show(
                  context,
                  appState: appState,
                  node: node,
                  novel: activeNovel,
                );
              }
            } else if (action == 'up') {
              appState.moveNodeInList(siblings, index, index - 1);
            } else if (action == 'down') {
              appState.moveNodeInList(siblings, index, index + 1);
            } else if (action == 'delete') {
              _confirmDelete(
                context,
                node.title,
                () => appState.deleteNodeFromList(siblings, node),
              );
            } else if (action.startsWith('type:')) {
              final nextType = NodeType.fromName(action.substring(5));
              appState.changeNodeType(node, nextType);
            }
          },
        );

    final draggableRow = DragTarget<({List<StoryNode> siblings, int index})>(
      onWillAcceptWithDetails: (details) =>
          identical(details.data.siblings, siblings) &&
          details.data.index != index,
      onAcceptWithDetails: (details) {
        HapticFeedback.mediumImpact();
        appState.moveNodeInList(siblings, details.data.index, index);
      },
      builder: (ctx, candidateData, rejectedData) {
        final isHoveredTarget = candidateData.isNotEmpty;
        return LongPressDraggable<({List<StoryNode> siblings, int index})>(
          data: (siblings: siblings, index: index),
          onDragStarted: () => HapticFeedback.selectionClick(),
          feedback: Material(
            color: Colors.transparent,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 250),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Theme.of(context).cardTheme.color,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.primary,
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.35),
                      blurRadius: 12,
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(iconForType(node.type),
                        size: 16, color: Color(node.accentColorValue)),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        node.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          childWhenDragging: Opacity(opacity: 0.35, child: rowWidget),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            decoration: isHoveredTarget
                ? BoxDecoration(
                    border: Border(
                      top: BorderSide(
                        color: Theme.of(context).colorScheme.primary,
                        width: 2,
                      ),
                    ),
                  )
                : null,
            child: rowWidget,
          ),
        );
      },
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        draggableRow,
        AnimatedSize(
          duration: const Duration(milliseconds: 210),
          curve: Curves.easeOutCubic,
          child: (hasChildren && isExpanded)
              ? Column(
                  children: [
                    for (int i = 0; i < node.children.length; i++)
                      if (query.isEmpty || _nodeMatches(node.children[i], query))
                        _buildNodeBranch(
                          context,
                          siblings: node.children,
                          node: node.children[i],
                          index: i,
                          depth: depth + 1,
                          activeNodeId: activeNodeId,
                          query: query,
                        ),
                  ],
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }


  Future<void> _showHierarchyLabelsDialog(
    BuildContext context,
    NovelProject novel,
  ) async {
    final arcCtrl = TextEditingController(text: novel.labelForType(NodeType.arc));
    final subCtrl = TextEditingController(text: novel.labelForType(NodeType.subArc));
    final chCtrl = TextEditingController(text: novel.labelForType(NodeType.chapter));
    final unitCtrl = TextEditingController(text: novel.labelForType(NodeType.unit));

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Custom Hierarchy Labels', style: TextStyle(fontSize: 17)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Keep defaults (Arc / Sub-Arc / Chapter / Unit) or rename any level for this novel.',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: arcCtrl,
                decoration: const InputDecoration(
                  labelText: 'Level 1 (Default: Arc)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: subCtrl,
                decoration: const InputDecoration(
                  labelText: 'Level 2 (Default: Sub-Arc)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: chCtrl,
                decoration: const InputDecoration(
                  labelText: 'Level 3 (Default: Chapter)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: unitCtrl,
                decoration: const InputDecoration(
                  labelText: 'Level 4 (Default: Unit)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              appState.updateHierarchyLabels({});
              Navigator.pop(ctx);
            },
            child: const Text('Reset Defaults'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              appState.updateHierarchyLabels({
                NodeType.arc.name: arcCtrl.text.trim().isEmpty ? 'Arc' : arcCtrl.text.trim(),
                NodeType.subArc.name: subCtrl.text.trim().isEmpty ? 'Sub-Arc' : subCtrl.text.trim(),
                NodeType.chapter.name: chCtrl.text.trim().isEmpty ? 'Chapter' : chCtrl.text.trim(),
                NodeType.unit.name: unitCtrl.text.trim().isEmpty ? 'Unit' : unitCtrl.text.trim(),
              });
              Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _showNameDialog(
    BuildContext context, {
    required String title,
    String hint = '',
    String initialValue = '',
    required ValueChanged<String> onSubmit,
  }) async {
    final controller = TextEditingController(text: initialValue);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title, style: const TextStyle(fontSize: 17)),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            hintText: hint,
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
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    if (result != null && result.trim().isNotEmpty) {
      onSubmit(result.trim());
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    String itemName,
    VoidCallback onConfirm,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Page?'),
        content: Text(
          'Are you sure you want to delete "$itemName" and any sub-pages inside it?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) onConfirm();
  }
}

class _InteractiveTreeRow extends StatefulWidget {
  final double indent;
  final bool isExpanded;
  final bool hasChildren;
  final bool isSelected;
  final StoryNode node;
  final VoidCallback onSelect;
  final VoidCallback onToggleExpand;
  final ValueChanged<NodeType> onAddChild;
  final bool canMoveUp;
  final bool canMoveDown;
  final ValueChanged<String> onMenuAction;

  const _InteractiveTreeRow({
    required this.indent,
    required this.isExpanded,
    required this.hasChildren,
    required this.isSelected,
    required this.node,
    required this.onSelect,
    required this.onToggleExpand,
    required this.onAddChild,
    required this.canMoveUp,
    required this.canMoveDown,
    required this.onMenuAction,
  });

  @override
  State<_InteractiveTreeRow> createState() => _InteractiveTreeRowState();
}

class _InteractiveTreeRowState extends State<_InteractiveTreeRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final node = widget.node;
    final accent = Color(node.accentColorValue);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Padding(
        padding: EdgeInsets.fromLTRB(6 + widget.indent, 2, 6, 2),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          decoration: BoxDecoration(
            color: widget.isSelected
                ? colorScheme.primaryContainer.withOpacity(0.85)
                : _hovered
                    ? colorScheme.surfaceContainerHighest.withOpacity(0.45)
                    : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: widget.isSelected
                ? Border.all(color: colorScheme.primary.withOpacity(0.4), width: 1)
                : null,
          ),
          child: InkWell(
            onTap: widget.onSelect,
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: Row(
                children: [
                  if (widget.hasChildren)
                    GestureDetector(
                      onTap: widget.onToggleExpand,
                      behavior: HitTestBehavior.opaque,
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: AnimatedRotation(
                          turns: widget.isExpanded ? 0.25 : 0.0,
                          duration: const Duration(milliseconds: 160),
                          child: Icon(
                            Icons.chevron_right_rounded,
                            size: 16,
                            color: colorScheme.onSurface.withOpacity(0.6),
                          ),
                        ),
                      ),
                    )
                  else
                    const SizedBox(width: 14),
                  const SizedBox(width: 2),
                  Icon(
                    HierarchySidebar.iconForType(node.type),
                    size: 15.5,
                    color: accent,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      node.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.styledNodeTitle(
                        fontPreset: node.titleFontPreset,
                        italic: node.titleItalic,
                        bold: node.titleBold || widget.isSelected || node.type == NodeType.arc,
                        fontSize: 13,
                        boldWeight: FontWeight.w600,
                        normalWeight: FontWeight.w400,
                        color: widget.isSelected
                            ? colorScheme.onPrimaryContainer
                            : colorScheme.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                    decoration: BoxDecoration(
                      color: accent.withOpacity(0.14),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      HierarchySidebar.shortTagForType(node.type),
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                  ),
                  // Flexible '+' button: add ANY sub-page type directly inside this node
                  SizedBox(
                    width: 26,
                    height: 26,
                    child: PopupMenuButton<NodeType>(
                      padding: EdgeInsets.zero,
                      tooltip: 'Add Sub-Page (Arc, Sub-Arc, Chapter, or Unit)',
                      icon: Icon(
                        Icons.add_rounded,
                        size: 16,
                        color: colorScheme.onSurface.withOpacity(0.7),
                      ),
                      onSelected: widget.onAddChild,
                      itemBuilder: (_) => node.suggestedChildTypes
                          .map(
                            (childType) => PopupMenuItem(
                              value: childType,
                              child: Row(
                                children: [
                                  Icon(
                                    HierarchySidebar.iconForType(childType),
                                    size: 16,
                                    color: Color(childType.defaultColorValue),
                                  ),
                                  const SizedBox(width: 8),
                                  Text('Add ${childType.label}'),
                                ],
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ),
                  // More Actions (Rename, Change Type, Move, Delete)
                  SizedBox(
                    width: 24,
                    height: 26,
                    child: PopupMenuButton<String>(
                      padding: EdgeInsets.zero,
                      icon: Icon(
                        Icons.more_vert_rounded,
                        size: 15,
                        color: colorScheme.onSurface.withOpacity(0.55),
                      ),
                      onSelected: widget.onMenuAction,
                      itemBuilder: (_) => [
                        const PopupMenuItem(value: 'rename', child: Text('Rename & Style')),
                        if (widget.canMoveUp)
                          const PopupMenuItem(value: 'up', child: Text('Move Up')),
                        if (widget.canMoveDown)
                          const PopupMenuItem(value: 'down', child: Text('Move Down')),
                        const PopupMenuDivider(),
                        ...NodeType.values
                            .where((t) => t != node.type)
                            .map(
                              (t) => PopupMenuItem(
                                value: 'type:${t.name}',
                                child: Text('Convert to ${t.label}'),
                              ),
                            ),
                        const PopupMenuDivider(),
                        const PopupMenuItem(
                          value: 'delete',
                          child: Text(
                            'Delete',
                            style: TextStyle(color: Colors.redAccent),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
