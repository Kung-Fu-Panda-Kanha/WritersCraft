import 'package:flutter/material.dart';
import '../models/novel_models.dart';
import '../theme/app_theme.dart';

class _EditorSnapshot {
  final String text;
  final TextSelection selection;
  final List<StyleSpan> spans;

  const _EditorSnapshot({
    required this.text,
    required this.selection,
    required this.spans,
  });
}

/// Custom multi-script Rich Text Editing Controller.
/// Uses Flutter's native HarfBuzz/Impeller text engine so bold, italic, underline,
/// strikethrough, headings, and highlights work seamlessly across Latin, Indic
/// (Devanagari, Odia, Bengali, Tamil, etc.), Arabic/Hebrew (RTL), Cyrillic, and CJK.
class RichTextEditingController extends TextEditingController {
  List<StyleSpan> _spans = [];
  String _lastText = '';
  String _fontPreset = 'system';
  bool _isRestoringHistory = false;

  // Active typing attributes applied when user types new characters at cursor.
  bool typingBold = false;
  bool typingItalic = false;
  bool typingUnderline = false;
  bool typingStrikethrough = false;
  int typingHeadingLevel = 0;
  int? typingHighlightColorValue;
  int? typingTextColorValue;

  final List<_EditorSnapshot> _undoStack = [];
  final List<_EditorSnapshot> _redoStack = [];
  static const int _maxHistory = 80;

  RichTextEditingController({
    super.text,
    List<StyleSpan>? initialSpans,
    String fontPreset = 'system',
  }) {
    _lastText = text;
    _fontPreset = fontPreset;
    _spans = _normalizeSpans(initialSpans ?? [], text.length);
    _pushHistorySnapshot();
  }

  List<StyleSpan> get spans => List.unmodifiable(_spans);
  String get fontPreset => _fontPreset;
  bool get canUndo => _undoStack.length > 1;
  bool get canRedo => _redoStack.isNotEmpty;

  void setFontPreset(String preset) {
    if (_fontPreset == preset) return;
    _fontPreset = preset;
    notifyListeners();
  }

  void loadDocument({
    required String newText,
    required List<StyleSpan> newSpans,
    required String fontPreset,
  }) {
    _isRestoringHistory = true;
    _fontPreset = fontPreset;
    _lastText = newText;
    _spans = _normalizeSpans(newSpans, newText.length);
    _undoStack.clear();
    _redoStack.clear();
    value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: newText.length),
    );
    _pushHistorySnapshot();
    _syncTypingStyleFromSelection();
    _isRestoringHistory = false;
  }

  @override
  set value(TextEditingValue newValue) {
    final oldText = _lastText;
    final nextText = newValue.text;

    if (!_isRestoringHistory && oldText != nextText) {
      _adjustSpansForTextDiff(oldText, nextText);
      _lastText = nextText;
      _pushHistorySnapshot();
      _redoStack.clear();
    } else {
      _lastText = nextText;
    }

    super.value = newValue;

    if (!_isRestoringHistory && oldText == nextText) {
      _syncTypingStyleFromSelection();
    }
  }

  void _pushHistorySnapshot() {
    if (_undoStack.isNotEmpty) {
      final top = _undoStack.last;
      if (top.text == text && _spansEqual(top.spans, _spans)) return;
    }
    _undoStack.add(
      _EditorSnapshot(
        text: text,
        selection: selection,
        spans: List<StyleSpan>.from(_spans),
      ),
    );
    if (_undoStack.length > _maxHistory) {
      _undoStack.removeAt(0);
    }
  }

  void undo() {
    if (!canUndo) return;
    _isRestoringHistory = true;
    final current = _undoStack.removeLast();
    _redoStack.add(current);
    final prev = _undoStack.last;
    _spans = List<StyleSpan>.from(prev.spans);
    _lastText = prev.text;
    super.value = TextEditingValue(
      text: prev.text,
      selection: prev.selection.isValid && prev.selection.end <= prev.text.length
          ? prev.selection
          : TextSelection.collapsed(offset: prev.text.length),
    );
    _syncTypingStyleFromSelection();
    _isRestoringHistory = false;
    notifyListeners();
  }

  void redo() {
    if (!canRedo) return;
    _isRestoringHistory = true;
    final next = _redoStack.removeLast();
    _undoStack.add(next);
    _spans = List<StyleSpan>.from(next.spans);
    _lastText = next.text;
    super.value = TextEditingValue(
      text: next.text,
      selection: next.selection.isValid && next.selection.end <= next.text.length
          ? next.selection
          : TextSelection.collapsed(offset: next.text.length),
    );
    _syncTypingStyleFromSelection();
    _isRestoringHistory = false;
    notifyListeners();
  }

  /// Syncs toolbar active toggles when the user moves the cursor or selects text.
  void _syncTypingStyleFromSelection() {
    if (!selection.isValid || text.isEmpty) return;
    final probeIndex = selection.isCollapsed
        ? (selection.start > 0 ? selection.start - 1 : 0)
        : selection.start;
    if (probeIndex < 0 || probeIndex >= text.length) return;

    final span = _spanAt(probeIndex);
    if (span != null) {
      typingBold = span.bold;
      typingItalic = span.italic;
      typingUnderline = span.underline;
      typingStrikethrough = span.strikethrough;
      typingHeadingLevel = span.headingLevel;
      typingHighlightColorValue = span.highlightColorValue;
      typingTextColorValue = span.textColorValue;
    } else {
      typingBold = false;
      typingItalic = false;
      typingUnderline = false;
      typingStrikethrough = false;
      typingHeadingLevel = 0;
      typingHighlightColorValue = null;
      typingTextColorValue = null;
    }
  }

  StyleSpan? _spanAt(int index) {
    for (final s in _spans) {
      if (index >= s.start && index < s.end) return s;
    }
    return null;
  }

  /// Computes minimal prefix/suffix diff to keep span offsets accurate even under
  /// multi-character IME composition (Devanagari, Odia, Arabic, CJK, paste, etc.).
  void _adjustSpansForTextDiff(String oldText, String newText) {
    int prefix = 0;
    final minLen = oldText.length < newText.length ? oldText.length : newText.length;
    while (prefix < minLen && oldText.codeUnitAt(prefix) == newText.codeUnitAt(prefix)) {
      prefix++;
    }

    int oldSuffix = oldText.length;
    int newSuffix = newText.length;
    while (oldSuffix > prefix &&
        newSuffix > prefix &&
        oldText.codeUnitAt(oldSuffix - 1) == newText.codeUnitAt(newSuffix - 1)) {
      oldSuffix--;
      newSuffix--;
    }

    final deletedCount = oldSuffix - prefix;
    final insertedCount = newSuffix - prefix;
    final delta = insertedCount - deletedCount;

    final updated = <StyleSpan>[];
    for (final span in _spans) {
      if (span.end <= prefix) {
        // Strictly before edit
        updated.add(span);
      } else if (span.start >= oldSuffix) {
        // Strictly after edit
        updated.add(span.copyWith(start: span.start + delta, end: span.end + delta));
      } else {
        // Overlapping edit
        final newStart = span.start < prefix ? span.start : prefix;
        final newEnd = (span.end > oldSuffix ? span.end + delta : prefix);
        if (newEnd > newStart) {
          updated.add(span.copyWith(start: newStart, end: newEnd));
        }
      }
    }

    if (insertedCount > 0) {
      final insertedSpan = StyleSpan(
        start: prefix,
        end: prefix + insertedCount,
        bold: typingBold,
        italic: typingItalic,
        underline: typingUnderline,
        strikethrough: typingStrikethrough,
        headingLevel: typingHeadingLevel,
        highlightColorValue: typingHighlightColorValue,
        textColorValue: typingTextColorValue,
      );
      if (!insertedSpan.isEmptyStyle) {
        updated.add(insertedSpan);
      }
    }

    _spans = _normalizeSpans(updated, newText.length);
  }

  // --- Formatting Toggle Commands ---

  void toggleBold() {
    typingBold = !typingBold;
    _applyToSelection((s) => s.copyWith(bold: typingBold));
  }

  void toggleItalic() {
    typingItalic = !typingItalic;
    _applyToSelection((s) => s.copyWith(italic: typingItalic));
  }

  void toggleUnderline() {
    typingUnderline = !typingUnderline;
    _applyToSelection((s) => s.copyWith(underline: typingUnderline));
  }

  void toggleStrikethrough() {
    typingStrikethrough = !typingStrikethrough;
    _applyToSelection((s) => s.copyWith(strikethrough: typingStrikethrough));
  }

  void setHeadingLevel(int level) {
    typingHeadingLevel = typingHeadingLevel == level ? 0 : level;
    if (typingHeadingLevel > 0) {
      typingBold = true;
    }
    _applyToSelection(
      (s) => s.copyWith(
        headingLevel: typingHeadingLevel,
        bold: typingHeadingLevel > 0 ? true : s.bold,
      ),
    );
  }

  void setHighlight(int? colorValue) {
    typingHighlightColorValue =
        typingHighlightColorValue == colorValue ? null : colorValue;
    _applyToSelection(
      (s) => typingHighlightColorValue == null
          ? s.copyWith(clearHighlight: true)
          : s.copyWith(highlightColorValue: typingHighlightColorValue),
    );
  }

  void setTextColor(int? colorValue) {
    typingTextColorValue =
        typingTextColorValue == colorValue ? null : colorValue;
    _applyToSelection(
      (s) => typingTextColorValue == null
          ? s.copyWith(clearTextColor: true)
          : s.copyWith(textColorValue: typingTextColorValue),
    );
  }

  void clearFormatting() {
    typingBold = false;
    typingItalic = false;
    typingUnderline = false;
    typingStrikethrough = false;
    typingHeadingLevel = 0;
    typingHighlightColorValue = null;
    typingTextColorValue = null;
    if (!selection.isValid || selection.isCollapsed) {
      notifyListeners();
      return;
    }
    _applyToSelection(
      (s) => StyleSpan(start: s.start, end: s.end),
    );
  }

  void _applyToSelection(StyleSpan Function(StyleSpan current) transform) {
    if (!selection.isValid || selection.isCollapsed) {
      notifyListeners();
      return;
    }

    final selStart = selection.start.clamp(0, text.length);
    final selEnd = selection.end.clamp(0, text.length);
    if (selStart >= selEnd) {
      notifyListeners();
      return;
    }

    // Build per-segment flat map across [0, text.length)
    final boundaries = <int>{0, text.length, selStart, selEnd};
    for (final s in _spans) {
      boundaries.add(s.start.clamp(0, text.length));
      boundaries.add(s.end.clamp(0, text.length));
    }
    final sorted = boundaries.toList()..sort();

    final rebuilt = <StyleSpan>[];
    for (int i = 0; i < sorted.length - 1; i++) {
      final a = sorted[i];
      final b = sorted[i + 1];
      if (a >= b) continue;

      final existing = _spanAt(a) ?? StyleSpan(start: a, end: b);
      var seg = existing.copyWith(start: a, end: b);
      if (a >= selStart && b <= selEnd) {
        seg = transform(seg).copyWith(start: a, end: b);
      }
      if (!seg.isEmptyStyle) {
        rebuilt.add(seg);
      }
    }

    _spans = _normalizeSpans(rebuilt, text.length);
    _pushHistorySnapshot();
    _redoStack.clear();
    notifyListeners();
  }

  /// Clamps, sorts, resolves overlaps, and merges adjacent identical spans.
  List<StyleSpan> _normalizeSpans(List<StyleSpan> raw, int maxLen) {
    if (maxLen <= 0 || raw.isEmpty) return [];
    final valid = raw
        .map((s) => s.copyWith(
              start: s.start.clamp(0, maxLen),
              end: s.end.clamp(0, maxLen),
            ))
        .where((s) => s.end > s.start && !s.isEmptyStyle)
        .toList();

    if (valid.isEmpty) return [];

    final boundaries = <int>{};
    for (final s in valid) {
      boundaries.add(s.start);
      boundaries.add(s.end);
    }
    final sortedBounds = boundaries.toList()..sort();

    final merged = <StyleSpan>[];
    for (int i = 0; i < sortedBounds.length - 1; i++) {
      final a = sortedBounds[i];
      final b = sortedBounds[i + 1];
      if (a >= b) continue;

      StyleSpan? winner;
      for (final s in valid) {
        if (s.start <= a && s.end >= b) {
          winner = s.copyWith(start: a, end: b);
        }
      }
      if (winner == null || winner.isEmptyStyle) continue;

      if (merged.isNotEmpty &&
          merged.last.end == winner.start &&
          merged.last.hasSameStyle(winner)) {
        merged[merged.length - 1] = merged.last.copyWith(end: winner.end);
      } else {
        merged.add(winner);
      }
    }
    return merged;
  }

  bool _spansEqual(List<StyleSpan> a, List<StyleSpan> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i].start != b[i].start ||
          a[i].end != b[i].end ||
          !a[i].hasSameStyle(b[i])) {
        return false;
      }
    }
    return true;
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final accent = theme.colorScheme.primary;
    final baseStyle = (style ?? const TextStyle(fontSize: 16, height: 1.7)).copyWith(
      fontFamily: AppTheme.primaryFontFamilyForPreset(_fontPreset),
      fontFamilyFallback: AppTheme.fontFallbacksForPreset(_fontPreset),
    );

    if (text.isEmpty || _spans.isEmpty) {
      return TextSpan(style: baseStyle, text: text);
    }

    final children = <InlineSpan>[];
    int cursor = 0;
    final baseSize = baseStyle.fontSize ?? 16.0;

    for (final span in _spans) {
      final sStart = span.start.clamp(0, text.length);
      final sEnd = span.end.clamp(0, text.length);
      if (sStart >= sEnd) continue;

      if (sStart > cursor) {
        children.add(TextSpan(text: text.substring(cursor, sStart), style: baseStyle));
      }

      final decorations = <TextDecoration>[];
      if (span.underline) decorations.add(TextDecoration.underline);
      if (span.strikethrough) decorations.add(TextDecoration.lineThrough);

      double fontSize = baseSize;
      FontWeight? weight = span.bold ? FontWeight.w700 : baseStyle.fontWeight;
      double? letterSpacing = baseStyle.letterSpacing;
      double? lineHeight = baseStyle.height;
      Color? spanColor = baseStyle.color;

      if (span.headingLevel == 1) {
        fontSize = (baseSize * 1.62).clamp(24.0, 34.0);
        weight = FontWeight.w800;
        letterSpacing = -0.5;
        lineHeight = 1.32;
        spanColor = accent;
      } else if (span.headingLevel == 2) {
        fontSize = (baseSize * 1.32).clamp(20.0, 28.0);
        weight = FontWeight.w700;
        letterSpacing = -0.2;
        lineHeight = 1.42;
        spanColor = Color.lerp(baseStyle.color, accent, 0.45);
      } else if (span.headingLevel == 3) {
        fontSize = (baseSize * 1.12).clamp(17.5, 23.0);
        weight = FontWeight.w700;
        letterSpacing = 0.35;
        lineHeight = 1.5;
        spanColor = (baseStyle.color ?? theme.colorScheme.onSurface).withOpacity(0.86);
      }

      if (span.textColorValue != null) {
        spanColor = AppTheme.adaptiveInkColor(span.textColorValue!, brightness);
      }

      children.add(
        TextSpan(
          text: text.substring(sStart, sEnd),
          style: baseStyle.copyWith(
            fontSize: fontSize,
            fontWeight: weight,
            letterSpacing: letterSpacing,
            height: lineHeight,
            fontStyle: span.italic ? FontStyle.italic : FontStyle.normal,
            decoration: decorations.isEmpty
                ? TextDecoration.none
                : TextDecoration.combine(decorations),
            backgroundColor: span.highlightColorValue != null
                ? Color(span.highlightColorValue!)
                : null,
            color: spanColor,
          ),
        ),
      );

      cursor = sEnd;
    }

    if (cursor < text.length) {
      children.add(TextSpan(text: text.substring(cursor), style: baseStyle));
    }

    return TextSpan(style: baseStyle, children: children);
  }
}
