import 'package:flutter/material.dart';
import '../models/novel_models.dart';
import '../theme/app_theme.dart';

class RichTextConversionResult {
  final String plainText;
  final List<StyleSpan> spans;

  const RichTextConversionResult({
    required this.plainText,
    required this.spans,
  });
}

/// Converts Markdown syntax (`#`/`##`/`###`, `**bold**`, `*italic*`, `~~strike~~`,
/// `* `/` - ` bullets, `> quotes`, `---`) into native Writer's Craft `StyleSpan`s
/// so imported `.md` and `.json` files render styled right inside the Write editor
/// and Book Reader without raw `*` or `#` symbols.
class MarkdownRichTextConverter {
  static bool containsMarkdownSyntax(String text) {
    return RegExp(
      r'(?:^|\n)\s*(?:#{1,4}\s+|[\*\-]\s+|>\s+)|\*\*[^*\n]+\*\*|\*[^*\n]+\*|~~[^~\n]+~~',
    ).hasMatch(text);
  }

  static RichTextConversionResult convert(String raw) {
    if (raw.isEmpty) {
      return const RichTextConversionResult(plainText: '', spans: []);
    }
    final normalized = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final lines = normalized.split('\n');
    final out = StringBuffer();
    final spans = <StyleSpan>[];

    for (int li = 0; li < lines.length; li++) {
      if (li > 0) out.write('\n');
      final rawLine = lines[li];
      final trimmed = rawLine.trim();

      // Preserve inline image markers verbatim
      if (inlineImageTokenRegex.hasMatch(trimmed) &&
          trimmed.replaceAll(inlineImageTokenRegex, '').trim().isEmpty) {
        out.write(trimmed);
        continue;
      }

      // Scene break divider
      if (trimmed == '---' || trimmed == '***' || trimmed == '* * *') {
        out.write('✦   ✦   ✦');
        continue;
      }

      int headingLevel = 0;
      bool lineItalic = false;
      String working = rawLine;

      // Headings (#, ##, ###, ####)
      final hMatch = RegExp(r'^\s*(#{1,4})\s+(.+)$').firstMatch(rawLine);
      if (hMatch != null) {
        final hashes = hMatch.group(1)!.length;
        headingLevel = hashes.clamp(1, 3);
        working = hMatch.group(2)!.trim();
      } else {
        // Blockquote (> ...)
        final qMatch = RegExp(r'^\s*>\s?(.*)$').firstMatch(rawLine);
        if (qMatch != null) {
          lineItalic = true;
          working = qMatch.group(1)!;
        } else {
          // Unordered bullets (* item or - item)
          final bMatch = RegExp(r'^(\s*)[\*\-]\s+(.*)$').firstMatch(rawLine);
          if (bMatch != null) {
            final indent = bMatch.group(1)!;
            working = '$indent• ${bMatch.group(2)!}';
          }
        }
      }

      final lineStart = out.length;
      _parseInlineInto(
        working,
        out: out,
        spans: spans,
        baseHeading: headingLevel,
        baseBold: headingLevel > 0,
        baseItalic: lineItalic,
      );
      final lineEnd = out.length;

      // Ensure whole heading or blockquote line carries its base style even if no inline markers
      if ((headingLevel > 0 || lineItalic) && lineEnd > lineStart) {
        final hasSpanCovering = spans.any(
          (s) => s.start <= lineStart && s.end >= lineEnd,
        );
        if (!hasSpanCovering) {
          spans.add(StyleSpan(
            start: lineStart,
            end: lineEnd,
            bold: headingLevel > 0,
            italic: lineItalic,
            headingLevel: headingLevel,
          ));
        }
      }
    }

    return RichTextConversionResult(
      plainText: out.toString(),
      spans: spans,
    );
  }

  static void _parseInlineInto(
    String input, {
    required StringBuffer out,
    required List<StyleSpan> spans,
    required int baseHeading,
    required bool baseBold,
    required bool baseItalic,
  }) {
    final tokenRegex = RegExp(
      r'(\*\*\*[^*\n]+?\*\*\*|\*\*[^*\n]+?\*\*|__[^_\n]+?__|~~[^~\n]+?~~|`[^`\n]+?`|\*[^*\n]+?\*)',
    );
    int last = 0;

    for (final m in tokenRegex.allMatches(input)) {
      if (m.start > last) {
        final plainChunk = input.substring(last, m.start);
        final s = out.length;
        out.write(plainChunk);
        if ((baseHeading > 0 || baseBold || baseItalic) && out.length > s) {
          spans.add(StyleSpan(
            start: s,
            end: out.length,
            bold: baseBold,
            italic: baseItalic,
            headingLevel: baseHeading,
          ));
        }
      }

      final tok = m.group(0)!;
      String inner = tok;
      bool bold = baseBold;
      bool italic = baseItalic;
      bool strike = false;

      if (tok.startsWith('***') && tok.endsWith('***') && tok.length > 6) {
        inner = tok.substring(3, tok.length - 3);
        bold = true;
        italic = true;
      } else if (tok.startsWith('**') && tok.endsWith('**') && tok.length > 4) {
        inner = tok.substring(2, tok.length - 2);
        bold = true;
      } else if (tok.startsWith('__') && tok.endsWith('__') && tok.length > 4) {
        inner = tok.substring(2, tok.length - 2);
        bold = true;
      } else if (tok.startsWith('~~') && tok.endsWith('~~') && tok.length > 4) {
        inner = tok.substring(2, tok.length - 2);
        strike = true;
      } else if (tok.startsWith('`') && tok.endsWith('`') && tok.length > 2) {
        inner = tok.substring(1, tok.length - 1);
        bold = true;
      } else if (tok.startsWith('*') && tok.endsWith('*') && tok.length > 2) {
        inner = tok.substring(1, tok.length - 1);
        italic = true;
      }

      final s = out.length;
      out.write(inner);
      final e = out.length;
      if (e > s && (bold || italic || strike || baseHeading > 0)) {
        spans.add(StyleSpan(
          start: s,
          end: e,
          bold: bold,
          italic: italic,
          strikethrough: strike,
          headingLevel: baseHeading,
        ));
      }
      last = m.end;
    }

    if (last < input.length) {
      final tail = input.substring(last);
      final s = out.length;
      out.write(tail);
      if ((baseHeading > 0 || baseBold || baseItalic) && out.length > s) {
        spans.add(StyleSpan(
          start: s,
          end: out.length,
          bold: baseBold,
          italic: baseItalic,
          headingLevel: baseHeading,
        ));
      }
    }
  }

  /// Builds a styled [TextSpan] for Book Reader from a chunk of text and
  /// either existing [StyleSpan]s or raw Markdown syntax.
  static TextSpan buildRichTextSpan({
    required String chunk,
    required int chunkOffsetInPage,
    required List<StyleSpan> pageSpans,
    required TextStyle baseStyle,
    required Color accentColor,
    Brightness brightness = Brightness.dark,
    bool indentParagraphs = false,
  }) {
    // If the chunk still contains raw Markdown and has no spans covering it,
    // convert it on the fly for clean Book Reader display.
    final relevantSpans = pageSpans
        .where((s) =>
            s.end > chunkOffsetInPage &&
            s.start < chunkOffsetInPage + chunk.length)
        .toList();

    String text = chunk;
    List<StyleSpan> spans;
    if (relevantSpans.isEmpty && containsMarkdownSyntax(chunk)) {
      final converted = convert(chunk);
      text = converted.plainText;
      spans = converted.spans;
    } else {
      spans = relevantSpans
          .map((s) => s.copyWith(
                start: (s.start - chunkOffsetInPage).clamp(0, chunk.length),
                end: (s.end - chunkOffsetInPage).clamp(0, chunk.length),
              ))
          .where((s) => s.end > s.start)
          .toList();
    }

    if (spans.isEmpty) {
      final display = indentParagraphs
          ? text.split('\n').map((l) => l.trim().isEmpty || l.trimLeft().startsWith('•') ? l : '\u2003$l').join('\n')
          : text;
      return TextSpan(text: display, style: baseStyle);
    }

    // Collect boundary points to build non-overlapping styled segments
    final points = <int>{0, text.length};
    for (final s in spans) {
      points.add(s.start.clamp(0, text.length));
      points.add(s.end.clamp(0, text.length));
    }
    final sorted = points.toList()..sort();
    final children = <TextSpan>[];

    for (int i = 0; i < sorted.length - 1; i++) {
      final a = sorted[i];
      final b = sorted[i + 1];
      if (b <= a) continue;
      bool bold = false;
      bool italic = false;
      bool underline = false;
      bool strike = false;
      int heading = 0;
      int? textColorVal;
      int? highlightVal;
      for (final s in spans) {
        if (s.start <= a && s.end >= b) {
          if (s.bold) bold = true;
          if (s.italic) italic = true;
          if (s.underline) underline = true;
          if (s.strikethrough) strike = true;
          if (s.headingLevel > heading) heading = s.headingLevel;
          if (s.textColorValue != null) textColorVal = s.textColorValue;
          if (s.highlightColorValue != null) highlightVal = s.highlightColorValue;
        }
      }
      final baseSize = baseStyle.fontSize ?? 16.0;
      double size = baseSize;
      Color? color = baseStyle.color;
      double? letterSpacing = baseStyle.letterSpacing;
      double? lineHeight = baseStyle.height;
      FontWeight? weight = bold ? FontWeight.w700 : baseStyle.fontWeight;

      if (heading == 1) {
        size = (baseSize * 1.62).clamp(24.0, 34.0);
        weight = FontWeight.w800;
        letterSpacing = -0.5;
        lineHeight = 1.35;
        color = accentColor;
      } else if (heading == 2) {
        size = (baseSize * 1.32).clamp(20.0, 28.0);
        weight = FontWeight.w700;
        letterSpacing = -0.2;
        lineHeight = 1.45;
        color = Color.lerp(baseStyle.color, accentColor, 0.45);
      } else if (heading == 3) {
        size = (baseSize * 1.12).clamp(17.5, 23.0);
        weight = FontWeight.w700;
        letterSpacing = 0.35;
        lineHeight = 1.55;
        color = (baseStyle.color ?? accentColor).withOpacity(0.88);
      }

      if (textColorVal != null) {
        color = AppTheme.adaptiveInkColor(textColorVal, brightness);
      }

      final decorations = <TextDecoration>[];
      if (underline) decorations.add(TextDecoration.underline);
      if (strike) decorations.add(TextDecoration.lineThrough);

      var segText = text.substring(a, b);
      if (indentParagraphs && heading == 0 && (a == 0 || text[a - 1] == '\n')) {
        if (segText.trimLeft().isNotEmpty && !segText.trimLeft().startsWith('•')) {
          segText = '\u2003$segText';
        }
      }

      children.add(TextSpan(
        text: segText,
        style: baseStyle.copyWith(
          fontSize: size,
          fontWeight: weight,
          letterSpacing: letterSpacing,
          height: lineHeight,
          fontStyle: italic ? FontStyle.italic : baseStyle.fontStyle,
          color: color,
          backgroundColor: highlightVal != null ? Color(highlightVal) : null,
          decoration: decorations.isEmpty
              ? null
              : TextDecoration.combine(decorations),
        ),
      ));
    }

    return TextSpan(style: baseStyle, children: children);
  }
}
