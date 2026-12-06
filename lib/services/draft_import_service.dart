import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import '../models/novel_models.dart';

class ImportedDraftResult {
  final String suggestedTitle;
  final List<StoryNode> nodes;

  const ImportedDraftResult({
    required this.suggestedTitle,
    required this.nodes,
  });
}

/// Offline multi-format draft importer supporting .TXT, .MD, and .DOCX files.
/// Uses the bundled `archive` package for .DOCX XML extraction (zero extra dependencies)
/// and automatically splits Markdown / Chapter / Poem / Scene headings into separate pages.
class DraftImportService {
  static Future<ImportedDraftResult> importFile(
    String filePath, {
    WritingProjectType projectType = WritingProjectType.novel,
  }) async {
    final file = File(filePath);
    final name = file.uri.pathSegments.isNotEmpty
        ? file.uri.pathSegments.last
        : 'Imported Draft';
    final ext = name.contains('.')
        ? name.substring(name.lastIndexOf('.') + 1).toLowerCase()
        : 'txt';
    final cleanTitle = name.replaceAll(RegExp(r'\.[^.]+$'), '').trim();

    String rawText;
    if (ext == 'docx') {
      rawText = await _extractDocxText(file);
    } else {
      rawText = await file.readAsString();
    }

    final nodes = _splitIntoNodes(
      rawText,
      fallbackTitle: cleanTitle.isEmpty ? 'Imported Page' : cleanTitle,
      projectType: projectType,
    );

    return ImportedDraftResult(
      suggestedTitle: cleanTitle.isEmpty ? 'Imported ${projectType.label}' : cleanTitle,
      nodes: nodes,
    );
  }

  static Future<String> _extractDocxText(File file) async {
    final bytes = await file.readAsBytes();
    final archive = ZipDecoder().decodeBytes(bytes);
    ArchiveFile? docXml;
    for (final entry in archive) {
      if (entry.name == 'word/document.xml') {
        docXml = entry;
        break;
      }
    }
    if (docXml == null) return '';
    final xml = utf8.decode(docXml.content as List<int>, allowMalformed: true);

    // Split by Word paragraphs (<w:p ...>...</w:p>) and extract all <w:t> text runs
    final paraRegex = RegExp(r'<w:p[\s>].*?</w:p>', dotAll: true);
    final textRegex = RegExp(r'<w:t[^>]*>(.*?)</w:t>', dotAll: true);
    final paragraphs = <String>[];

    for (final pm in paraRegex.allMatches(xml)) {
      final pXml = pm.group(0) ?? '';
      final buf = StringBuffer();
      for (final tm in textRegex.allMatches(pXml)) {
        buf.write(_unescapeXml(tm.group(1) ?? ''));
      }
      final line = buf.toString();
      if (line.trim().isNotEmpty) {
        // Detect Word heading styles (Heading1 / Heading2) to prefix '#' for auto-split
        if (pXml.contains('Heading1') || pXml.contains('Heading2')) {
          paragraphs.add('# ${line.trim()}');
        } else {
          paragraphs.add(line);
        }
      } else {
        paragraphs.add('');
      }
    }
    return paragraphs.join('\n').trim();
  }

  static String _unescapeXml(String input) {
    return input
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'");
  }

  static List<StoryNode> _splitIntoNodes(
    String rawText, {
    required String fallbackTitle,
    required WritingProjectType projectType,
  }) {
    final normalized = rawText.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final lines = normalized.split('\n');

    final headingRegex = RegExp(
      r'^(#{1,3}\s+.+|(?:Chapter|CHAPTER|Part|PART|Arc|ARC|Poem|POEM|Scene|SCENE|Act|ACT)\s+[\dIVXivx]+.*)$',
    );

    final sections = <(String title, List<String> body)>[];
    String currentTitle = fallbackTitle;
    var currentBody = <String>[];

    for (final line in lines) {
      final trimmed = line.trim();
      if (headingRegex.hasMatch(trimmed)) {
        if (currentBody.any((l) => l.trim().isNotEmpty)) {
          sections.add((currentTitle, currentBody));
        }
        currentTitle = trimmed.replaceFirst(RegExp(r'^#{1,3}\s+'), '').trim();
        currentBody = <String>[];
      } else {
        currentBody.add(line);
      }
    }
    if (currentBody.any((l) => l.trim().isNotEmpty) || sections.isEmpty) {
      sections.add((currentTitle, currentBody));
    }

    final defaultType = projectType == WritingProjectType.poetry
        ? NodeType.chapter
        : NodeType.chapter;

    return sections.map((sec) {
      return StoryNode(
        type: defaultType,
        title: sec.$1.isEmpty ? fallbackTitle : sec.$1,
        plainText: sec.$2.join('\n').trim(),
        centerAligned: projectType == WritingProjectType.poetry,
      );
    }).toList();
  }
}
