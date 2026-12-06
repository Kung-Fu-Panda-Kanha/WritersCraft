import 'package:flutter/material.dart';
import '../models/novel_models.dart';
import 'rich_text_controller.dart';

class FormattingToolbar extends StatelessWidget {
  final RichTextEditingController controller;
  final ScriptDirectionMode directionMode;
  final ValueChanged<ScriptDirectionMode> onDirectionChanged;
  final ValueChanged<String> onFontPresetChanged;
  final VoidCallback onFormatApplied;

  const FormattingToolbar({
    super.key,
    required this.controller,
    required this.directionMode,
    required this.onDirectionChanged,
    required this.onFontPresetChanged,
    required this.onFormatApplied,
  });

  static const _highlightAmber = 0x55FDE047;
  static const _highlightMint = 0x5586EFAC;
  static const _highlightRose = 0x55FDA4AF;

  static const _smartPunct = ['—', '“”', '…', '।', '॥', '* * *'];

  void _insertSymbol(String symbol) {
    final text = controller.text;
    final sel = controller.selection;
    final start = sel.isValid ? sel.start.clamp(0, text.length) : text.length;
    final end = sel.isValid ? sel.end.clamp(0, text.length) : text.length;
    final nextText = text.replaceRange(start, end, symbol);
    final cursorOffset = symbol == '“”' ? start + 1 : start + symbol.length;
    controller.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: cursorOffset),
    );
    onFormatApplied();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return Container(
          height: 44,
          decoration: BoxDecoration(
            color: Theme.of(context).cardTheme.color,
            border: Border(
              bottom: BorderSide(color: Theme.of(context).dividerColor),
            ),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                _ToolButton(
                  icon: Icons.undo_rounded,
                  tooltip: 'Undo',
                  enabled: controller.canUndo,
                  onTap: () {
                    controller.undo();
                    onFormatApplied();
                  },
                ),
                _ToolButton(
                  icon: Icons.redo_rounded,
                  tooltip: 'Redo',
                  enabled: controller.canRedo,
                  onTap: () {
                    controller.redo();
                    onFormatApplied();
                  },
                ),
                const _ToolbarDivider(),
                _ToolButton(
                  icon: Icons.format_bold_rounded,
                  tooltip: 'Bold',
                  isActive: controller.typingBold,
                  onTap: () {
                    controller.toggleBold();
                    onFormatApplied();
                  },
                ),
                _ToolButton(
                  icon: Icons.format_italic_rounded,
                  tooltip: 'Italic',
                  isActive: controller.typingItalic,
                  onTap: () {
                    controller.toggleItalic();
                    onFormatApplied();
                  },
                ),
                _ToolButton(
                  icon: Icons.format_underlined_rounded,
                  tooltip: 'Underline',
                  isActive: controller.typingUnderline,
                  onTap: () {
                    controller.toggleUnderline();
                    onFormatApplied();
                  },
                ),
                _ToolButton(
                  icon: Icons.format_strikethrough_rounded,
                  tooltip: 'Strikethrough',
                  isActive: controller.typingStrikethrough,
                  onTap: () {
                    controller.toggleStrikethrough();
                    onFormatApplied();
                  },
                ),
                const _ToolbarDivider(),
                _TextToolButton(
                  label: 'H1',
                  tooltip: 'Heading 1',
                  isActive: controller.typingHeadingLevel == 1,
                  onTap: () {
                    controller.setHeadingLevel(1);
                    onFormatApplied();
                  },
                ),
                _TextToolButton(
                  label: 'H2',
                  tooltip: 'Heading 2',
                  isActive: controller.typingHeadingLevel == 2,
                  onTap: () {
                    controller.setHeadingLevel(2);
                    onFormatApplied();
                  },
                ),
                const _ToolbarDivider(),
                // Smart Punctuation Quick-Keys for Novelists (Em-Dash, Curly Quotes, Indic Dandas, Scene Break)
                ..._smartPunct.map(
                  (sym) => _TextToolButton(
                    label: sym,
                    tooltip: 'Insert $sym',
                    onTap: () => _insertSymbol(sym),
                  ),
                ),
                const _ToolbarDivider(),
                PopupMenuButton<int?>(
                  tooltip: 'Highlight',
                  onSelected: (color) {
                    controller.setHighlight(color);
                    onFormatApplied();
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: _highlightAmber, child: Text('Warm Yellow')),
                    PopupMenuItem(value: _highlightMint, child: Text('Soft Mint')),
                    PopupMenuItem(value: _highlightRose, child: Text('Soft Rose')),
                    PopupMenuItem(value: null, child: Text('Clear Highlight')),
                  ],
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
                    decoration: BoxDecoration(
                      color: controller.typingHighlightColorValue != null
                          ? Color(controller.typingHighlightColorValue!)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.border_color_rounded,
                      size: 17,
                      color: colorScheme.onSurface,
                    ),
                  ),
                ),
                _ToolButton(
                  icon: Icons.format_clear_rounded,
                  tooltip: 'Clear Formatting',
                  onTap: () {
                    controller.clearFormatting();
                    onFormatApplied();
                  },
                ),
                const _ToolbarDivider(),
                PopupMenuButton<ScriptDirectionMode>(
                  tooltip: 'Script Direction (Auto / LTR / RTL)',
                  onSelected: onDirectionChanged,
                  itemBuilder: (_) => ScriptDirectionMode.values
                      .map(
                        (mode) => PopupMenuItem(
                          value: mode,
                          child: Text('${mode.label} Script'),
                        ),
                      )
                      .toList(),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      color: colorScheme.surfaceContainerHighest.withOpacity(0.4),
                    ),
                    child: Text(
                      directionMode.label,
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                PopupMenuButton<String>(
                  tooltip: 'Typography Preset',
                  onSelected: onFontPresetChanged,
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'system', child: Text('System Multi-Script')),
                    PopupMenuItem(value: 'serif', child: Text('Literary Serif')),
                    PopupMenuItem(value: 'sans', child: Text('Modern Sans')),
                    PopupMenuItem(value: 'mono', child: Text('Typewriter Mono')),
                  ],
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      color: colorScheme.surfaceContainerHighest.withOpacity(0.4),
                    ),
                    child: Text(
                      controller.fontPreset[0].toUpperCase() +
                          controller.fontPreset.substring(1),
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ToolbarDivider extends StatelessWidget {
  const _ToolbarDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 20,
      margin: const EdgeInsets.symmetric(horizontal: 6),
      color: Theme.of(context).dividerColor,
    );
  }
}

class _ToolButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool isActive;
  final bool enabled;
  final VoidCallback onTap;

  const _ToolButton({
    required this.icon,
    required this.tooltip,
    this.isActive = false,
    this.enabled = true,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.all(6),
          margin: const EdgeInsets.symmetric(horizontal: 1.5),
          decoration: BoxDecoration(
            color: isActive ? colorScheme.primary.withOpacity(0.2) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            icon,
            size: 18,
            color: !enabled
                ? colorScheme.onSurface.withOpacity(0.28)
                : isActive
                    ? colorScheme.primary
                    : colorScheme.onSurface.withOpacity(0.85),
          ),
        ),
      ),
    );
  }
}

class _TextToolButton extends StatelessWidget {
  final String label;
  final String tooltip;
  final bool isActive;
  final VoidCallback onTap;

  const _TextToolButton({
    required this.label,
    required this.tooltip,
    this.isActive = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
          margin: const EdgeInsets.symmetric(horizontal: 1.5),
          decoration: BoxDecoration(
            color: isActive ? colorScheme.primary.withOpacity(0.2) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: isActive
                  ? colorScheme.primary
                  : colorScheme.onSurface.withOpacity(0.85),
            ),
          ),
        ),
      ),
    );
  }
}
