import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:path_provider/path_provider.dart';
import '../models/novel_models.dart';

/// Pure-Dart EPUB 3.0 Illustrated E-Book Exporter (zero internet or server required).
/// Embeds Front Cover, mid-page illustrations with captions, and Back Cover into a real `.epub`.
class EpubExportService {
  static String _esc(String text) => text
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');

  static String _mimeForPath(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    return 'image/jpeg';
  }

  static String _extForPath(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.png')) return 'png';
    if (lower.endsWith('.webp')) return 'webp';
    if (lower.endsWith('.gif')) return 'gif';
    return 'jpg';
  }

  static List<StoryNode> _flattenReadable(List<StoryNode> nodes) {
    final list = <StoryNode>[];
    for (final n in nodes) {
      if (n.plainText.trim().isNotEmpty || n.illustrations.isNotEmpty || n.children.isEmpty) {
        list.add(n);
      }
      list.addAll(_flattenReadable(n.children));
    }
    return list;
  }

  static Future<Uint8List> buildEpubBytes(NovelProject novel) async {
    final archive = Archive();

    // 1. mimetype (MUST be first and uncompressed per EPUB spec)
    final mimeBytes = utf8.encode('application/epub+zip');
    archive.addFile(ArchiveFile.noCompress('mimetype', mimeBytes.length, mimeBytes));

    // 2. META-INF/container.xml
    const containerXml = '''<?xml version="1.0" encoding="UTF-8"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
  </rootfiles>
</container>''';
    final containerBytes = utf8.encode(containerXml);
    archive.addFile(ArchiveFile('META-INF/container.xml', containerBytes.length, containerBytes));

    // 3. Editorial CSS stylesheet (with responsive illustration figures & covers)
    const css = '''
body { font-family: Georgia, serif; line-height: 1.75; margin: 5%; color: #1c1917; }
h1, h2 { text-align: center; font-weight: 700; margin-bottom: 1em; }
p { text-indent: 1.4em; margin: 0 0 0.75em 0; text-align: justify; }
p.first { text-indent: 0; }
.ornament { text-align: center; letter-spacing: 0.4em; color: #78716c; margin-bottom: 1.5em; }
figure.illus { margin: 1.5em 0; text-align: center; page-break-inside: avoid; }
figure.illus img { max-width: 100%; max-height: 75vh; border-radius: 6px; }
figure.illus figcaption { font-size: 0.85em; font-style: italic; color: #57534e; margin-top: 0.5em; }
.cover-wrap { text-align: center; padding: 2em 1em; }
.cover-wrap img { max-width: 100%; max-height: 85vh; border-radius: 8px; }
.blurb { margin-top: 1.5em; text-align: left; text-indent: 0; line-height: 1.7; }
''';
    final cssBytes = utf8.encode(css);
    archive.addFile(ArchiveFile('OEBPS/style.css', cssBytes.length, cssBytes));

    final manifestItems = StringBuffer();
    final spineItems = StringBuffer();
    final navLinks = StringBuffer();
    manifestItems.writeln('<item id="css" href="style.css" media-type="text/css"/>');
    manifestItems.writeln('<item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>');

    int imgCounter = 0;

    // 4. Optional Front Cover Page
    final frontPath = novel.frontCoverPath;
    if (frontPath != null && File(frontPath).existsSync()) {
      final bytes = await File(frontPath).readAsBytes();
      final ext = _extForPath(frontPath);
      final href = 'images/front_cover.$ext';
      archive.addFile(ArchiveFile('OEBPS/$href', bytes.length, bytes));
      manifestItems.writeln(
        '<item id="cover_img" href="$href" media-type="${_mimeForPath(frontPath)}" properties="cover-image"/>',
      );
      final coverXhtml = '''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE html>
<html xmlns="http://www.w3.org/1999/xhtml">
<head><title>Cover</title><link rel="stylesheet" type="text/css" href="style.css"/></head>
<body>
  <div class="cover-wrap">
    <img src="$href" alt="${_esc(novel.title)}"/>
    <h1>${_esc(novel.title)}</h1>
    ${novel.author.isNotEmpty ? '<p style="text-align:center;text-indent:0;">by ${_esc(novel.author)}</p>' : ''}
  </div>
</body>
</html>''';
      final cb = utf8.encode(coverXhtml);
      archive.addFile(ArchiveFile('OEBPS/cover.xhtml', cb.length, cb));
      manifestItems.writeln('<item id="cover_page" href="cover.xhtml" media-type="application/xhtml+xml"/>');
      spineItems.writeln('<itemref idref="cover_page"/>');
      navLinks.writeln('<li><a href="cover.xhtml">Front Cover</a></li>');
    }

    // 5. Chapters / Pages with mid-page embedded illustrations
    final sections = _flattenReadable(novel.nodes);
    for (int i = 0; i < sections.length; i++) {
      final s = sections[i];
      final fileName = 'page_${i + 1}.xhtml';
      final itemId = 'page_${i + 1}';

      final bodyHtml = StringBuffer();
      final usedIds = <String>{};
      int pCounter = 0;

      // Split text into segments around [[IMG:<id>]] markers
      int lastEnd = 0;
      for (final match in inlineImageTokenRegex.allMatches(s.plainText)) {
        final chunk = s.plainText.substring(lastEnd, match.start);
        for (final para in chunk.split(RegExp(r'\n+')).where((p) => p.trim().isNotEmpty)) {
          final cls = pCounter == 0 ? ' class="first"' : '';
          bodyHtml.writeln('<p$cls>${_esc(para.trim())}</p>');
          pCounter++;
        }
        final imgId = match.group(1) ?? '';
        final illus = s.illustrationById(imgId);
        if (illus != null && File(illus.imagePath).existsSync()) {
          usedIds.add(illus.id);
          imgCounter++;
          final ext = _extForPath(illus.imagePath);
          final href = 'images/img_$imgCounter.$ext';
          final imgBytes = await File(illus.imagePath).readAsBytes();
          archive.addFile(ArchiveFile('OEBPS/$href', imgBytes.length, imgBytes));
          manifestItems.writeln(
            '<item id="img_$imgCounter" href="$href" media-type="${_mimeForPath(illus.imagePath)}"/>',
          );
          final capHtml = illus.caption.trim().isEmpty
              ? ''
              : '<figcaption>${_esc(illus.caption.trim())}</figcaption>';
          bodyHtml.writeln('<figure class="illus"><img src="$href" alt="Illustration"/>$capHtml</figure>');
        }
        lastEnd = match.end;
      }

      // Remaining text after last marker
      final tail = s.plainText.substring(lastEnd);
      for (final para in tail.split(RegExp(r'\n+')).where((p) => p.trim().isNotEmpty)) {
        final cls = pCounter == 0 ? ' class="first"' : '';
        bodyHtml.writeln('<p$cls>${_esc(para.trim())}</p>');
        pCounter++;
      }

      // Any unreferenced illustrations on this page appended cleanly at bottom
      for (final illus in s.illustrations) {
        if (!usedIds.contains(illus.id) && File(illus.imagePath).existsSync()) {
          imgCounter++;
          final ext = _extForPath(illus.imagePath);
          final href = 'images/img_$imgCounter.$ext';
          final imgBytes = await File(illus.imagePath).readAsBytes();
          archive.addFile(ArchiveFile('OEBPS/$href', imgBytes.length, imgBytes));
          manifestItems.writeln(
            '<item id="img_$imgCounter" href="$href" media-type="${_mimeForPath(illus.imagePath)}"/>',
          );
          final capHtml = illus.caption.trim().isEmpty
              ? ''
              : '<figcaption>${_esc(illus.caption.trim())}</figcaption>';
          bodyHtml.writeln('<figure class="illus"><img src="$href" alt="Illustration"/>$capHtml</figure>');
        }
      }

      final xhtml = '''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE html>
<html xmlns="http://www.w3.org/1999/xhtml">
<head>
  <title>${_esc(s.title)}</title>
  <link rel="stylesheet" type="text/css" href="style.css"/>
</head>
<body>
  <h2>${_esc(s.title)}</h2>
  <div class="ornament">— ✦ —</div>
  ${bodyHtml.toString()}
</body>
</html>''';

      final bytes = utf8.encode(xhtml);
      archive.addFile(ArchiveFile('OEBPS/$fileName', bytes.length, bytes));
      manifestItems.writeln('<item id="$itemId" href="$fileName" media-type="application/xhtml+xml"/>');
      spineItems.writeln('<itemref idref="$itemId"/>');
      navLinks.writeln('<li><a href="$fileName">${_esc(s.title)}</a></li>');
    }

    // 6. Optional Back Cover Page
    final backPath = novel.backCoverPath;
    final hasBackImg = backPath != null && File(backPath).existsSync();
    final blurb = novel.backCoverBlurb.trim().isNotEmpty
        ? novel.backCoverBlurb.trim()
        : novel.synopsis.trim();
    if (hasBackImg || blurb.isNotEmpty) {
      String backImgHtml = '';
      if (hasBackImg) {
        final bytes = await File(backPath).readAsBytes();
        final ext = _extForPath(backPath);
        final href = 'images/back_cover.$ext';
        archive.addFile(ArchiveFile('OEBPS/$href', bytes.length, bytes));
        manifestItems.writeln(
          '<item id="back_cover_img" href="$href" media-type="${_mimeForPath(backPath)}"/>',
        );
        backImgHtml = '<img src="$href" alt="Back Cover"/>';
      }
      final backXhtml = '''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE html>
<html xmlns="http://www.w3.org/1999/xhtml">
<head><title>Back Cover</title><link rel="stylesheet" type="text/css" href="style.css"/></head>
<body>
  <div class="cover-wrap">
    $backImgHtml
    ${blurb.isNotEmpty ? '<p class="blurb">${_esc(blurb)}</p>' : ''}
    <p style="text-align:center;text-indent:0;margin-top:2em;font-size:0.8em;color:#78716c;">Crafted with NovelCraft™</p>
  </div>
</body>
</html>''';
      final bb = utf8.encode(backXhtml);
      archive.addFile(ArchiveFile('OEBPS/back_cover.xhtml', bb.length, bb));
      manifestItems.writeln('<item id="back_cover_page" href="back_cover.xhtml" media-type="application/xhtml+xml"/>');
      spineItems.writeln('<itemref idref="back_cover_page"/>');
      navLinks.writeln('<li><a href="back_cover.xhtml">Back Cover</a></li>');
    }

    // 7. Navigation TOC (OEBPS/nav.xhtml)
    final navXhtml = '''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE html>
<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">
<head><title>Contents</title><link rel="stylesheet" type="text/css" href="style.css"/></head>
<body>
  <nav epub:type="toc">
    <h1>${_esc(novel.title)}</h1>
    <ol>${navLinks.toString()}</ol>
  </nav>
</body>
</html>''';
    final navBytes = utf8.encode(navXhtml);
    archive.addFile(ArchiveFile('OEBPS/nav.xhtml', navBytes.length, navBytes));

    // 8. Package metadata (OEBPS/content.opf)
    final author = novel.author.trim().isEmpty ? 'Unknown Author' : novel.author.trim();
    final opf = '''<?xml version="1.0" encoding="UTF-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="bookid">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:identifier id="bookid">urn:uuid:${_esc(novel.id)}</dc:identifier>
    <dc:title>${_esc(novel.title)}</dc:title>
    <dc:creator>${_esc(author)}</dc:creator>
    <dc:language>en</dc:language>
    <meta property="dcterms:modified">${DateTime.now().toUtc().toIso8601String().split('.').first}Z</meta>
  </metadata>
  <manifest>
    ${manifestItems.toString()}
  </manifest>
  <spine>
    ${spineItems.toString()}
  </spine>
</package>''';
    final opfBytes = utf8.encode(opf);
    archive.addFile(ArchiveFile('OEBPS/content.opf', opfBytes.length, opfBytes));

    final epubBytes = ZipEncoder().encode(archive);
    if (epubBytes == null) {
      throw Exception('Failed to encode EPUB archive.');
    }
    return Uint8List.fromList(epubBytes);
  }

  static Future<String> exportNovelToEpub(NovelProject novel) async {
    final epubBytes = await buildEpubBytes(novel);
    final dir = await getApplicationDocumentsDirectory();
    final exportsDir = Directory(
      '${dir.path}${Platform.pathSeparator}NovelCraft${Platform.pathSeparator}Exports',
    );
    if (!await exportsDir.exists()) {
      await exportsDir.create(recursive: true);
    }
    final safeName = novel.title
        .replaceAll(RegExp(r'[^\w\s-]'), '')
        .trim()
        .replaceAll(RegExp(r'\s+'), '_');
    final fileName = '${safeName.isEmpty ? 'novel' : safeName}.epub';
    final outFile = File('${exportsDir.path}${Platform.pathSeparator}$fileName');
    await outFile.writeAsBytes(epubBytes, flush: true);
    return outFile.path;
  }
}
