import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/novel_models.dart';
import '../services/studio_audio_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'hierarchy_sidebar.dart';

/// Sleek Obsidian Noir bottom sheet for renaming any Arc, Sub-Arc, Chapter, or Unit
/// and customizing its Title Font, Bold/Italic styling, and Accent Color.
class PageStyleSheet {
  static const List<(String, String, String)> _fontOptions = [
    ('system', 'System', 'Aa'),
    ('serif', 'Serif', 'Aa'),
    ('garamond', 'Book', 'Aa'),
    ('editorial', 'Editorial', 'Aa'),
    ('sans', 'Sans', 'Aa'),
    ('condensed', 'Display', 'Aa'),
    ('calligraphy', 'Script', 'Aa'),
    ('mono', 'Mono', 'Aa'),
  ];

  static const List<int> _accentSwatches = [
    0xFF6366F1, // Indigo (Arc)
    0xFF14B8A6, // Teal (Sub-Arc)
    0xFFD97706, // Amber (Chapter)
    0xFF9BA8C7, // Platinum (Unit)
    0xFF38BDF8, // Cyber Cyan
    0xFFF472B6, // Dusk Rose
    0xFFA855F7, // Plasma Violet
    0xFF10B981, // Emerald
  ];

  static Future<void> show(
    BuildContext context, {
    required AppState appState,
    required StoryNode node,
    required NovelProject novel,
  }) async {
    final titleCtrl = TextEditingController(text: node.title);
    String selectedFont = node.titleFontPreset;
    bool isItalic = node.titleItalic;
    bool isBold = node.titleBold;
    int selectedColor = node.accentColorValue;
    String? selectedMoodTrack = node.moodTrackId;
    String selectedMoodAmbient = node.moodAmbient;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final colorScheme = Theme.of(ctx).colorScheme;
          final accent = Color(selectedColor);
          final previewTitle = titleCtrl.text.trim().isEmpty
              ? 'Untitled ${novel.labelForType(node.type)}'
              : titleCtrl.text.trim();

          return Container(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom,
            ),
            decoration: BoxDecoration(
              color: Color(appState.prefs.themePreset.cardHex).withOpacity(0.98),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
              border: Border.all(color: Theme.of(ctx).dividerColor),
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Drag handle
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: colorScheme.onSurface.withOpacity(0.22),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),

                  // Header
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: accent.withOpacity(0.16),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          HierarchySidebar.iconForType(node.type),
                          size: 18,
                          color: accent,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Rename & Style ${novel.labelForType(node.type)}',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              'Applies across Sidebar, Corkboard, Editor & Book',
                              style: TextStyle(
                                fontSize: 11,
                                color: colorScheme.onSurface.withOpacity(0.55),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 20),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Live Styled Preview Card
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest.withOpacity(0.28),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: accent.withOpacity(0.45)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 4,
                          height: 36,
                          decoration: BoxDecoration(
                            color: accent,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                novel.shortTagForType(node.type),
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.0,
                                  color: accent,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                previewTitle,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.styledNodeTitle(
                                  fontPreset: selectedFont,
                                  italic: isItalic,
                                  bold: isBold,
                                  fontSize: 18,
                                  color: colorScheme.onSurface,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Title Input Field
                  TextField(
                    controller: titleCtrl,
                    autofocus: true,
                    onChanged: (_) => setModalState(() {}),
                    decoration: InputDecoration(
                      labelText: '${novel.labelForType(node.type)} Title',
                      hintText: 'Enter title...',
                      filled: true,
                      fillColor: colorScheme.surfaceContainerHighest.withOpacity(0.22),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      suffixIcon: titleCtrl.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 18),
                              onPressed: () {
                                titleCtrl.clear();
                                setModalState(() {});
                              },
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Font Family Selector
                  Text(
                    'TITLE FONT',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.1,
                      color: colorScheme.onSurface.withOpacity(0.55),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: _fontOptions.map((opt) {
                      final active = selectedFont == opt.$1;
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setModalState(() => selectedFont = opt.$1);
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: BoxDecoration(
                                color: active
                                    ? accent.withOpacity(0.18)
                                    : colorScheme.surfaceContainerHighest
                                        .withOpacity(0.24),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: active
                                      ? accent
                                      : Theme.of(ctx).dividerColor,
                                  width: active ? 1.4 : 1,
                                ),
                              ),
                              child: Column(
                                children: [
                                  Text(
                                    opt.$3,
                                    style: AppTheme.styledNodeTitle(
                                      fontPreset: opt.$1,
                                      italic: false,
                                      bold: true,
                                      fontSize: 17,
                                      color: active
                                          ? accent
                                          : colorScheme.onSurface,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    opt.$2,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight:
                                          active ? FontWeight.w700 : FontWeight.w500,
                                      color: active
                                          ? accent
                                          : colorScheme.onSurface.withOpacity(0.65),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),

                  // Bold & Italic Style Toggles
                  Row(
                    children: [
                      Expanded(
                        child: FilterChip(
                          selected: isBold,
                          showCheckmark: false,
                          avatar: Icon(
                            Icons.format_bold_rounded,
                            size: 16,
                            color: isBold ? accent : null,
                          ),
                          label: const Text('Bold Title'),
                          selectedColor: accent.withOpacity(0.18),
                          side: BorderSide(
                            color: isBold ? accent : Theme.of(ctx).dividerColor,
                          ),
                          onSelected: (v) {
                            HapticFeedback.selectionClick();
                            setModalState(() => isBold = v);
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilterChip(
                          selected: isItalic,
                          showCheckmark: false,
                          avatar: Icon(
                            Icons.format_italic_rounded,
                            size: 16,
                            color: isItalic ? accent : null,
                          ),
                          label: const Text('Italic Title'),
                          selectedColor: accent.withOpacity(0.18),
                          side: BorderSide(
                            color: isItalic ? accent : Theme.of(ctx).dividerColor,
                          ),
                          onSelected: (v) {
                            HapticFeedback.selectionClick();
                            setModalState(() => isItalic = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Accent Swatches
                  Text(
                    'PAGE ACCENT',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.1,
                      color: colorScheme.onSurface.withOpacity(0.55),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: _accentSwatches.map((hex) {
                      final active = selectedColor == hex;
                      return GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setModalState(() => selectedColor = hex);
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: Color(hex),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: active ? Colors.white : Colors.transparent,
                              width: 2.2,
                            ),
                            boxShadow: active
                                ? [
                                    BoxShadow(
                                      color: Color(hex).withOpacity(0.55),
                                      blurRadius: 10,
                                    ),
                                  ]
                                : null,
                          ),
                          child: active
                              ? const Icon(Icons.check_rounded,
                                  size: 15, color: Colors.white)
                              : null,
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 20),

                  // Living Book Atmosphere Binding (auto-plays in Book Reader!)
                  Text(
                    'LIVING BOOK ATMOSPHERE',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.1,
                      color: colorScheme.onSurface.withOpacity(0.55),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      ChoiceChip(
                        label: const Text('No Auto Track', style: TextStyle(fontSize: 11)),
                        selected: selectedMoodTrack == null,
                        showCheckmark: false,
                        onSelected: (_) => setModalState(() => selectedMoodTrack = null),
                      ),
                      ...StudioAudioService.builtInTracks.map((t) => ChoiceChip(
                            label: Text(t.title, style: const TextStyle(fontSize: 11)),
                            selected: selectedMoodTrack == t.id,
                            showCheckmark: false,
                            onSelected: (_) => setModalState(() => selectedMoodTrack = t.id),
                          )),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Text('Ambient:', style: TextStyle(fontSize: 11.5)),
                      const SizedBox(width: 8),
                      for (final amb in const [('off', 'Off'), ('rain', 'Rain'), ('vinyl', 'Vinyl')])
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            visualDensity: VisualDensity.compact,
                            label: Text(amb.$2, style: const TextStyle(fontSize: 11)),
                            selected: selectedMoodAmbient == amb.$1,
                            showCheckmark: false,
                            onSelected: (_) => setModalState(() => selectedMoodAmbient = amb.$1),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // Action Buttons
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(ctx),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: FilledButton.icon(
                          onPressed: () {
                            final trimmed = titleCtrl.text.trim();
                            appState.updateNodeMeta(
                              node,
                              title: trimmed.isEmpty ? node.title : trimmed,
                              titleFontPreset: selectedFont,
                              titleItalic: isItalic,
                              titleBold: isBold,
                              accentColorValue: selectedColor,
                              moodTrackId: selectedMoodTrack,
                              clearMoodTrack: selectedMoodTrack == null,
                              moodAmbient: selectedMoodAmbient,
                            );
                            HapticFeedback.mediumImpact();
                            Navigator.pop(ctx);
                          },
                          icon: const Icon(Icons.check_rounded, size: 18),
                          label: const Text('Save Changes'),
                          style: FilledButton.styleFrom(
                            backgroundColor: accent,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
