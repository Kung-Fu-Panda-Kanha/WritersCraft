import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:path_provider/path_provider.dart';
import '../models/novel_models.dart';
import 'app_icon_service.dart';
import 'markdown_rich_text_converter.dart';

class ImportedDraftResult {
  final String suggestedTitle;
  final String? suggestedAuthor;
  final String? suggestedSynopsis;
  final List<StoryNode> nodes;

  const ImportedDraftResult({
    required this.suggestedTitle,
    this.suggestedAuthor,
    this.suggestedSynopsis,
    required this.nodes,
  });
}

class _ExtractedDocPayload {
  final String text;
  final List<PageIllustration> illustrations;

  const _ExtractedDocPayload({
    required this.text,
    this.illustrations = const [],
  });
}

/// Offline multi-format draft & media importer supporting:
/// .MD, .TXT, .DOCX (with embedded images), .EPUB (with illustrations),
/// .HTML/.HTM (with base64 images), .RTF, .PDF (text + embedded images + page renders),
/// and direct image files (.PNG/.JPG/.JPEG/.WEBP).
class DraftImportService {
  static const _imageExts = {'png', 'jpg', 'jpeg', 'webp', 'gif'};

  static Future<Directory> _createMediaDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(
      '${docs.path}${Platform.pathSeparator}imported_media${Platform.pathSeparator}${DateTime.now().millisecondsSinceEpoch}',
    );
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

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
    final fallbackTitle = cleanTitle.isEmpty ? 'Imported Page' : cleanTitle;

    // Direct image file import
    if (_imageExts.contains(ext)) {
      final mediaDir = await _createMediaDir();
      final outPath = '${mediaDir.path}${Platform.pathSeparator}img_0.$ext';
      await file.copy(outPath);
      final ill = PageIllustration(imagePath: outPath, caption: fallbackTitle);
      return ImportedDraftResult(
        suggestedTitle: fallbackTitle,
        nodes: [
          StoryNode(
            type: NodeType.chapter,
            title: fallbackTitle,
            plainText: ill.marker,
            illustrations: [ill],
            centerAligned: projectType == WritingProjectType.poetry,
          ),
        ],
      );
    }

    _ExtractedDocPayload payload;
    if (ext == 'docx') {
      payload = await _extractDocxWithImages(file);
    } else if (ext == 'epub') {
      payload = await _extractEpubWithImages(file);
    } else if (ext == 'html' || ext == 'htm') {
      payload = await _extractHtmlWithImages(await file.readAsString());
    } else if (ext == 'rtf') {
      payload = _ExtractedDocPayload(
        text: _extractRtfText(await file.readAsString()),
      );
    } else if (ext == 'pdf') {
      payload = await _extractPdfWithImages(file);
    } else {
      final rawStr = await file.readAsString();
      if (ext == 'json' || rawStr.trimLeft().startsWith('{')) {
        final structured = _tryParseStructuredJson(
          rawStr,
          fallbackTitle: fallbackTitle,
          projectType: projectType,
        );
        if (structured != null) return structured;
      }
      payload = _ExtractedDocPayload(text: rawStr);
    }

    final nodes = _splitIntoNodes(
      payload.text,
      allIllustrations: payload.illustrations,
      fallbackTitle: fallbackTitle,
      projectType: projectType,
    );

    return ImportedDraftResult(
      suggestedTitle:
          cleanTitle.isEmpty ? 'Imported ${projectType.label}' : cleanTitle,
      nodes: nodes,
    );
  }

  /// Extracts Word (.docx) text AND embedded images (`word/media/*`), preserving
  /// each picture's exact inline position via `[[IMG:id]]` markers.
  static Future<_ExtractedDocPayload> _extractDocxWithImages(File file) async {
    final bytes = await file.readAsBytes();
    final archive = ZipDecoder().decodeBytes(bytes);

    ArchiveFile? docXml;
    ArchiveFile? relsXml;
    final mediaFiles = <String, ArchiveFile>{};

    for (final entry in archive) {
      if (!entry.isFile) continue;
      if (entry.name == 'word/document.xml') {
        docXml = entry;
      } else if (entry.name == 'word/_rels/document.xml.rels') {
        relsXml = entry;
      } else if (entry.name.startsWith('word/media/')) {
        mediaFiles[entry.name] = entry;
      }
    }
    if (docXml == null) return const _ExtractedDocPayload(text: '');

    // Map relationship IDs (rId5 -> word/media/image1.png)
    final rIdToTarget = <String, String>{};
    if (relsXml != null) {
      final relText =
          utf8.decode(relsXml.content as List<int>, allowMalformed: true);
      final relRegex = RegExp(
        r'Id="([^"]+)"[^>]*Target="([^"]+)"|Target="([^"]+)"[^>]*Id="([^"]+)"',
      );
      for (final m in relRegex.allMatches(relText)) {
        final id = m.group(1) ?? m.group(4) ?? '';
        final target = m.group(2) ?? m.group(3) ?? '';
        if (id.isNotEmpty && target.isNotEmpty) {
          final norm = target.startsWith('word/') ? target : 'word/$target';
          rIdToTarget[id] = norm;
        }
      }
    }

    Directory? mediaDir;
    final illustrations = <PageIllustration>[];
    final savedByArchivePath = <String, PageIllustration>{};
    int imgCounter = 0;

    Future<PageIllustration?> saveMedia(String archivePath) async {
      if (savedByArchivePath.containsKey(archivePath)) {
        return savedByArchivePath[archivePath];
      }
      final mf = mediaFiles[archivePath];
      if (mf == null) return null;
      final ext = archivePath.contains('.')
          ? archivePath.substring(archivePath.lastIndexOf('.') + 1).toLowerCase()
          : 'png';
      if (!_imageExts.contains(ext)) return null;
      mediaDir ??= await _createMediaDir();
      final outPath =
          '${mediaDir!.path}${Platform.pathSeparator}docx_${imgCounter++}.$ext';
      await File(outPath).writeAsBytes(mf.content as List<int>, flush: true);
      final ill = PageIllustration(imagePath: outPath);
      illustrations.add(ill);
      savedByArchivePath[archivePath] = ill;
      return ill;
    }

    final xml = utf8.decode(docXml.content as List<int>, allowMalformed: true);
    final paraRegex = RegExp(r'<w:p[\s>].*?</w:p>', dotAll: true);
    final textRegex = RegExp(r'<w:t[^>]*>(.*?)</w:t>', dotAll: true);
    final embedRegex = RegExp(r'r:(?:embed|id)="([^"]+)"');
    final paragraphs = <String>[];

    for (final pm in paraRegex.allMatches(xml)) {
      final pXml = pm.group(0) ?? '';
      final buf = StringBuffer();
      for (final tm in textRegex.allMatches(pXml)) {
        buf.write(_unescapeXml(tm.group(1) ?? ''));
      }
      final line = buf.toString();
      if (line.trim().isNotEmpty) {
        if (pXml.contains('Heading1') || pXml.contains('Heading2')) {
          paragraphs.add('# ${line.trim()}');
        } else {
          paragraphs.add(line);
        }
      }

      // Check for inline pictures in this paragraph
      for (final em in embedRegex.allMatches(pXml)) {
        final rId = em.group(1) ?? '';
        final target = rIdToTarget[rId];
        if (target != null) {
          final ill = await saveMedia(target);
          if (ill != null) {
            paragraphs.add(ill.marker);
          }
        }
      }

      if (line.trim().isEmpty && !embedRegex.hasMatch(pXml)) {
        paragraphs.add('');
      }
    }

    // Append any unreferenced word/media images so nothing is missed
    for (final entryPath in mediaFiles.keys) {
      if (!savedByArchivePath.containsKey(entryPath)) {
        final ill = await saveMedia(entryPath);
        if (ill != null) paragraphs.add(ill.marker);
      }
    }

    return _ExtractedDocPayload(
      text: paragraphs.join('\n').trim(),
      illustrations: illustrations,
    );
  }

  /// Extracts EPUB chapters AND embedded illustrations, placing `[[IMG:id]]`
  /// markers inline where `<img src="...">` appears.
  static Future<_ExtractedDocPayload> _extractEpubWithImages(File file) async {
    final bytes = await file.readAsBytes();
    final archive = ZipDecoder().decodeBytes(bytes);

    Directory? mediaDir;
    final imageByBasename = <String, PageIllustration>{};
    final illustrations = <PageIllustration>[];
    int imgCounter = 0;

    for (final entry in archive) {
      if (!entry.isFile) continue;
      final ext = entry.name.contains('.')
          ? entry.name.substring(entry.name.lastIndexOf('.') + 1).toLowerCase()
          : '';
      if (_imageExts.contains(ext)) {
        mediaDir ??= await _createMediaDir();
        final outPath =
            '${mediaDir!.path}${Platform.pathSeparator}epub_${imgCounter++}.$ext';
        await File(outPath).writeAsBytes(entry.content as List<int>, flush: true);
        final ill = PageIllustration(imagePath: outPath);
        illustrations.add(ill);
        final base = entry.name.split('/').last.toLowerCase();
        imageByBasename[base] = ill;
      }
    }

    final htmlEntries = archive
        .where((e) =>
            e.isFile &&
            (e.name.toLowerCase().endsWith('.xhtml') ||
                e.name.toLowerCase().endsWith('.html') ||
                e.name.toLowerCase().endsWith('.htm')))
        .toList()
      ..sort((a, b) => a.name.compareTo(b.name));

    final chapters = <String>[];
    final usedIds = <String>{};

    for (final entry in htmlEntries) {
      final lowName = entry.name.toLowerCase();
      if (lowName.contains('nav.') || lowName.contains('toc.')) continue;
      var rawHtml =
          utf8.decode(entry.content as List<int>, allowMalformed: true);
      // Replace <img ... src="..."> and <image ... href="..."> with markers
      rawHtml = rawHtml.replaceAllMapped(
        RegExp(
          r'<(?:img|image)[^>]+(?:src|href)="([^"]+)"[^>]*>',
          caseSensitive: false,
        ),
        (m) {
          final src = Uri.decodeFull(m.group(1) ?? '');
          final base = src.split('/').last.toLowerCase();
          final ill = imageByBasename[base];
          if (ill != null) {
            usedIds.add(ill.id);
            return '\n${ill.marker}\n';
          }
          return '';
        },
      );
      final text = _extractHtmlText(rawHtml).trim();
      if (text.isNotEmpty) {
        chapters.add(text);
      }
    }

    // Append any unused EPUB images (e.g. cover art) at top/bottom
    final leftover = illustrations.where((i) => !usedIds.contains(i.id)).toList();
    if (leftover.isNotEmpty) {
      chapters.insert(0, leftover.map((i) => i.marker).join('\n'));
    }

    return _ExtractedDocPayload(
      text: chapters.join('\n\n'),
      illustrations: illustrations,
    );
  }

  /// Extracts HTML text and decodes embedded `data:image/...;base64,...` pictures.
  static Future<_ExtractedDocPayload> _extractHtmlWithImages(String html) async {
    Directory? mediaDir;
    final illustrations = <PageIllustration>[];
    int imgCounter = 0;

    final dataImgRegex = RegExp(
      r'<img[^>]+src="data:image/(png|jpeg|jpg|webp|gif);base64,([^"]+)"[^>]*>',
      caseSensitive: false,
    );

    final matches = dataImgRegex.allMatches(html).toList();
    var working = html;
    for (final m in matches.reversed) {
      final ext = (m.group(1) ?? 'png').toLowerCase();
      final b64 = (m.group(2) ?? '').replaceAll(RegExp(r'\s+'), '');
      try {
        final decoded = base64Decode(b64);
        mediaDir ??= await _createMediaDir();
        final outPath =
            '${mediaDir!.path}${Platform.pathSeparator}html_${imgCounter++}.$ext';
        await File(outPath).writeAsBytes(decoded, flush: true);
        final ill = PageIllustration(imagePath: outPath);
        illustrations.insert(0, ill);
        working = working.replaceRange(m.start, m.end, '\n${ill.marker}\n');
      } catch (_) {}
    }

    return _ExtractedDocPayload(
      text: _extractHtmlText(working),
      illustrations: illustrations,
    );
  }

  /// Extracts PDF text streams + embedded JPEG images, and on Android uses
  /// native `PdfRenderer` to render visual pages when the PDF is scanned or image-heavy.
  static Future<_ExtractedDocPayload> _extractPdfWithImages(File file) async {
    final bytes = await file.readAsBytes();
    final mediaDir = await _createMediaDir();
    final illustrations = <PageIllustration>[];
    final textBuffer = StringBuffer();

    // 1. Extract embedded JPEG images (SOI FF D8 FF ... EOI FF D9)
    int imgCount = 0;
    int i = 0;
    while (i < bytes.length - 4 && imgCount < 25) {
      if (bytes[i] == 0xFF && bytes[i + 1] == 0xD8 && bytes[i + 2] == 0xFF) {
        int end = -1;
        for (int j = i + 3; j < bytes.length - 1; j++) {
          if (bytes[j] == 0xFF && bytes[j + 1] == 0xD9) {
            end = j + 2;
            break;
          }
        }
        if (end > i + 1024) {
          final jpg = Uint8List.sublistView(bytes, i, end);
          final outPath =
              '${mediaDir.path}${Platform.pathSeparator}pdf_img_${imgCount++}.jpg';
          await File(outPath).writeAsBytes(jpg, flush: true);
          illustrations.add(
            PageIllustration(imagePath: outPath, caption: 'PDF Image $imgCount'),
          );
          i = end;
          continue;
        }
      }
      i++;
    }

    // 2. Extract text from uncompressed or FlateDecode PDF streams
    final latin = latin1.decode(bytes, allowInvalid: true);
    final streamRegex = RegExp(r'stream\r?\n(.*?)\r?\nendstream', dotAll: true);
    for (final m in streamRegex.allMatches(latin)) {
      final rawStream = m.group(1) ?? '';
      if (rawStream.isEmpty) continue;
      String decoded = rawStream;
      if (!rawStream.contains('BT') && !rawStream.contains('Tj')) {
        try {
          final inflated = ZLibDecoder().decodeBytes(latin1.encode(rawStream));
          decoded = latin1.decode(inflated, allowInvalid: true);
        } catch (_) {
          continue;
        }
      }
      if (decoded.contains('Tj') || decoded.contains('TJ')) {
        final chunk = _extractPdfTextOperators(decoded);
        if (chunk.isNotEmpty) {
          textBuffer.writeln(chunk);
        }
      }
    }

    final extractedText = textBuffer.toString().trim();

    // 3. On Android, if PDF had little text or no extracted JPEGs (e.g. PNG/vector/scanned PDF),
    // render up to 15 pages with native Android PdfRenderer so pictures & layouts appear!
    if (Platform.isAndroid &&
        (extractedText.length < 120 || illustrations.isEmpty)) {
      final renderedPaths = await AppIconService.renderPdfPages(
        file.path,
        mediaDir.path,
        maxPages: 15,
      );
      if (renderedPaths.isNotEmpty) {
        final pageBlocks = <String>[];
        final pageIllustrations = <PageIllustration>[];
        for (int p = 0; p < renderedPaths.length; p++) {
          final ill = PageIllustration(
            imagePath: renderedPaths[p],
            caption: 'Page ${p + 1}',
          );
          pageIllustrations.add(ill);
          pageBlocks.add('# Page ${p + 1}\n${ill.marker}');
        }
        if (extractedText.isNotEmpty) {
          pageBlocks.add('# Extracted Text\n$extractedText');
        }
        return _ExtractedDocPayload(
          text: pageBlocks.join('\n\n'),
          illustrations: [...pageIllustrations, ...illustrations],
        );
      }
    }

    final finalBuf = StringBuffer();
    if (extractedText.isNotEmpty) {
      finalBuf.writeln(extractedText);
    }
    for (final ill in illustrations) {
      finalBuf.writeln('\n${ill.marker}');
    }
    if (finalBuf.toString().trim().isEmpty) {
      finalBuf.writeln(
        'Imported PDF (no plain text layer detected).',
      );
    }

    return _ExtractedDocPayload(
      text: finalBuf.toString().trim(),
      illustrations: illustrations,
    );
  }

  static String _extractPdfTextOperators(String stream) {
    final out = StringBuffer();
    final btRegex = RegExp(r'BT(.*?)ET', dotAll: true);
    final strRegex = RegExp(r'\(([^()\\]*(?:\\.[^()\\]*)*)\)');
    for (final bt in btRegex.allMatches(stream)) {
      final block = bt.group(1) ?? '';
      final lineBuf = StringBuffer();
      for (final sm in strRegex.allMatches(block)) {
        final raw = (sm.group(1) ?? '')
            .replaceAll(r'\n', '\n')
            .replaceAll(r'\r', '')
            .replaceAll(r'\t', ' ')
            .replaceAll(r'\(', '(')
            .replaceAll(r'\)', ')')
            .replaceAll(r'\\', r'\');
        lineBuf.write(raw);
      }
      final cleaned = lineBuf.toString().trim();
      if (cleaned.isNotEmpty) {
        out.writeln(cleaned);
      }
    }
    return out.toString().trim();
  }

  static String _unescapeXml(String input) {
    return input
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'");
  }

  static String _extractHtmlText(String html) {
    var s = html
        .replaceAll(
            RegExp(r'<script[^>]*>.*?</script>', dotAll: true, caseSensitive: false),
            '')
        .replaceAll(
            RegExp(r'<style[^>]*>.*?</style>', dotAll: true, caseSensitive: false),
            '');
    s = s.replaceAllMapped(
      RegExp(r'<h1[^>]*>(.*?)</h1>', dotAll: true, caseSensitive: false),
      (m) => '\n# ${_stripTags(m.group(1) ?? '').trim()}\n',
    );
    s = s.replaceAllMapped(
      RegExp(r'<h[23][^>]*>(.*?)</h[23]>', dotAll: true, caseSensitive: false),
      (m) => '\n## ${_stripTags(m.group(1) ?? '').trim()}\n',
    );
    s = s
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</(p|div|li|blockquote|tr)>', caseSensitive: false), '\n');
    return _decodeHtmlEntities(_stripTags(s))
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }

  static String _stripTags(String input) =>
      input.replaceAll(RegExp(r'<[^>]+>'), '');

  static String _decodeHtmlEntities(String input) {
    return _unescapeXml(input)
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&mdash;', '—')
        .replaceAll('&ndash;', '–')
        .replaceAll('&hellip;', '…')
        .replaceAll('&lsquo;', '‘')
        .replaceAll('&rsquo;', '’')
        .replaceAll('&ldquo;', '“')
        .replaceAll('&rdquo;', '”');
  }

  static String _extractRtfText(String rtf) {
    var s = rtf
        .replaceAll(RegExp(r'\{\\\*\\[^}]+\}'), '')
        .replaceAll(RegExp(r'\\par\b|\\line\b'), '\n')
        .replaceAll(RegExp(r'\\tab\b'), '    ')
        .replaceAll(RegExp(r"\\'[0-9a-fA-F]{2}"), '')
        .replaceAll(RegExp(r'\\[a-zA-Z]+-?\d*\s?'), '')
        .replaceAll('{', '')
        .replaceAll('}', '');
    return s.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  }

  static List<StoryNode> _splitIntoNodes(
    String rawText, {
    required List<PageIllustration> allIllustrations,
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

    final illById = <String, PageIllustration>{
      for (final ill in allIllustrations) ill.id: ill,
    };

    return sections.map((sec) {
      final bodyText = sec.$2.join('\n').trim();
      final nodeIlls = <PageIllustration>[];
      for (final m in inlineImageTokenRegex.allMatches(bodyText)) {
        final id = m.group(1);
        if (id != null && illById.containsKey(id)) {
          nodeIlls.add(illById[id]!);
        }
      }
      final converted = MarkdownRichTextConverter.convert(bodyText);
      return StoryNode(
        type: NodeType.chapter,
        title: sec.$1.isEmpty ? fallbackTitle : sec.$1,
        plainText: converted.plainText,
        spans: converted.spans,
        illustrations: nodeIlls,
        centerAligned: projectType == WritingProjectType.poetry,
      );
    }).toList();
  }

  /// Parses hierarchical Writer's Craft JSON (e.g. `writers-craft-v6` with
  /// `arcs` -> `subArcs` -> `chapters` -> `units`, or `nodes`/`children`) into
  /// a nested StoryNode tree instead of dumping raw JSON text.
  static ImportedDraftResult? _tryParseStructuredJson(
    String rawText, {
    required String fallbackTitle,
    required WritingProjectType projectType,
  }) {
    try {
      final decoded = jsonDecode(rawText);
      if (decoded is! Map<String, dynamic>) return null;

      // Single NovelProject exported directly via NovelProject.toJson()
      if (decoded['nodes'] is List && (decoded['nodes'] as List).isNotEmpty) {
        final first = (decoded['nodes'] as List).first;
        if (first is Map<String, dynamic> && first.containsKey('plainText')) {
          final proj = NovelProject.fromJson(decoded);
          return ImportedDraftResult(
            suggestedTitle: proj.title.trim().isEmpty ? fallbackTitle : proj.title,
            suggestedAuthor: proj.author,
            suggestedSynopsis: proj.synopsis,
            nodes: proj.nodes,
          );
        }
      }

      const rootChildKeys = [
        'arcs',
        'nodes',
        'chapters',
        'subArcs',
        'sub_arcs',
        'parts',
        'sections',
        'units',
        'pages',
        'children',
      ];
      List<dynamic>? rootList;
      String? rootKey;
      for (final k in rootChildKeys) {
        if (decoded[k] is List && (decoded[k] as List).isNotEmpty) {
          rootList = decoded[k] as List<dynamic>;
          rootKey = k;
          break;
        }
      }
      if (rootList == null || rootKey == null) return null;

      final title = (decoded['title'] ?? decoded['name'] ?? fallbackTitle)
          .toString()
          .trim();
      final author = (decoded['author'] ?? '').toString().trim();
      final synopsis =
          (decoded['subtitle'] ?? decoded['synopsis'] ?? decoded['description'] ?? '')
              .toString()
              .trim();

      final defaultRootType = _nodeTypeForKey(rootKey, depth: 0);
      final nodes = <StoryNode>[];
      for (int i = 0; i < rootList.length; i++) {
        final item = rootList[i];
        if (item is Map<String, dynamic>) {
          nodes.add(_parseJsonNode(
            item,
            defaultType: defaultRootType,
            depth: 0,
            index: i + 1,
            projectType: projectType,
          ));
        }
      }
      if (nodes.isEmpty) return null;

      return ImportedDraftResult(
        suggestedTitle: title.isEmpty ? fallbackTitle : title,
        suggestedAuthor: author.isEmpty ? null : author,
        suggestedSynopsis: synopsis.isEmpty ? null : synopsis,
        nodes: nodes,
      );
    } catch (_) {
      return null;
    }
  }

  static NodeType _nodeTypeForKey(String key, {required int depth}) {
    final k = key.toLowerCase();
    if (k.contains('subarc') || k.contains('sub_arc') || k == 'part' || k == 'parts') {
      return NodeType.subArc;
    }
    if (k.contains('arc')) return NodeType.arc;
    if (k.contains('chapter')) return NodeType.chapter;
    if (k.contains('unit') || k.contains('scene') || k.contains('page') || k.contains('section')) {
      return NodeType.unit;
    }
    switch (depth) {
      case 0:
        return NodeType.arc;
      case 1:
        return NodeType.subArc;
      case 2:
        return NodeType.chapter;
      default:
        return NodeType.unit;
    }
  }

  static NodeType _parseExplicitNodeType(dynamic raw, NodeType fallback) {
    if (raw == null) return fallback;
    final s = raw.toString().trim().toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '');
    if (s == 'arc') return NodeType.arc;
    if (s == 'subarc' || s == 'part') return NodeType.subArc;
    if (s == 'chapter') return NodeType.chapter;
    if (s == 'unit' || s == 'scene' || s == 'page') return NodeType.unit;
    return fallback;
  }

  static StoryNode _parseJsonNode(
    Map<String, dynamic> map, {
    required NodeType defaultType,
    required int depth,
    required int index,
    required WritingProjectType projectType,
  }) {
    final nodeType = _parseExplicitNodeType(
      map['type'] ?? map['level'] ?? map['nodeType'],
      defaultType,
    );
    final title = (map['title'] ??
            map['name'] ??
            map['heading'] ??
            '${nodeType.label} $index')
        .toString()
        .trim();

    // Recursively extract child nodes from any nested hierarchy list
    const childKeys = [
      'subArcs',
      'sub_arcs',
      'chapters',
      'units',
      'scenes',
      'pages',
      'sections',
      'children',
      'nodes',
    ];
    final children = <StoryNode>[];
    final consumedKeys = <String>{
      'id',
      'type',
      'level',
      'nodeType',
      'title',
      'name',
      'heading',
      'pov',
      'povCharacter',
      'setting',
      'status',
      'notes',
      'isExpanded',
    };

    for (final ck in childKeys) {
      final val = map[ck];
      if (val is List) {
        consumedKeys.add(ck);
        final childType = _nodeTypeForKey(ck, depth: depth + 1);
        for (int i = 0; i < val.length; i++) {
          final c = val[i];
          if (c is Map<String, dynamic>) {
            children.add(_parseJsonNode(
              c,
              defaultType: childType,
              depth: depth + 1,
              index: i + 1,
              projectType: projectType,
            ));
          } else if (c != null && c.toString().trim().isNotEmpty) {
            children.add(StoryNode(
              type: childType,
              title: '${childType.label} ${i + 1}',
              plainText: c.toString().trim(),
            ));
          }
        }
      }
    }

    // Build readable body text from primary text keys + any extra structured fields
    final bodyBuf = StringBuffer();
    const primaryTextKeys = [
      'plainText',
      'content',
      'text',
      'body',
      'markdown',
      'subtitle',
      'summary',
      'description',
      'overview',
    ];
    for (final pk in primaryTextKeys) {
      if (map.containsKey(pk)) {
        consumedKeys.add(pk);
        final formatted = _formatJsonValue(map[pk]);
        if (formatted.isNotEmpty) {
          if (bodyBuf.isNotEmpty) bodyBuf.writeln('\n');
          bodyBuf.write(formatted);
        }
      }
    }

    // Include any remaining domain-specific fields (e.g. builds, arcana, tips, combos)
    for (final entry in map.entries) {
      if (consumedKeys.contains(entry.key)) continue;
      final formatted = _formatJsonValue(entry.value);
      if (formatted.isEmpty) continue;
      final label = _humanizeKey(entry.key);
      if (bodyBuf.isNotEmpty) bodyBuf.writeln('\n');
      if (formatted.contains('\n')) {
        bodyBuf.writeln('## $label');
        bodyBuf.write(formatted);
      } else {
        bodyBuf.write('**$label:** $formatted');
      }
    }

    final converted = MarkdownRichTextConverter.convert(bodyBuf.toString().trim());
    return StoryNode(
      type: nodeType,
      title: title.isEmpty ? '${nodeType.label} $index' : title,
      plainText: converted.plainText,
      spans: converted.spans,
      povCharacter: (map['povCharacter'] ?? map['pov'] ?? '').toString().trim(),
      setting: (map['setting'] ?? '').toString().trim(),
      notes: (map['notes'] ?? '').toString().trim(),
      isExpanded: true,
      centerAligned: projectType == WritingProjectType.poetry,
      children: children,
    );
  }

  static String _formatJsonValue(dynamic val, {int indent = 0}) {
    if (val == null) return '';
    if (val is String) return val.trim();
    if (val is num || val is bool) return val.toString();
    final pad = '  ' * indent;
    if (val is List) {
      final lines = <String>[];
      for (final item in val) {
        final s = _formatJsonValue(item, indent: indent + 1);
        if (s.isNotEmpty) {
          lines.add('$pad- $s');
        }
      }
      return lines.join('\n');
    }
    if (val is Map) {
      final lines = <String>[];
      for (final e in val.entries) {
        final s = _formatJsonValue(e.value, indent: indent + 1);
        if (s.isNotEmpty) {
          final k = _humanizeKey(e.key.toString());
          if (s.contains('\n')) {
            lines.add('$pad**$k:**\n$s');
          } else {
            lines.add('$pad**$k:** $s');
          }
        }
      }
      return lines.join('\n');
    }
    return val.toString().trim();
  }

  static String _humanizeKey(String raw) {
    final spaced = raw
        .replaceAll('_', ' ')
        .replaceAllMapped(RegExp(r'([a-z])([A-Z])'), (m) => '${m[1]} ${m[2]}')
        .trim();
    if (spaced.isEmpty) return raw;
    return spaced[0].toUpperCase() + spaced.substring(1);
  }
}
