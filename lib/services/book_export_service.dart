import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../models/novel_models.dart';
import 'epub_export_service.dart';

enum BookExportFormat {
  pdf('PDF Book', 'pdf', 'Print-ready illustrated book with covers'),
  epub('EPUB 3.0', 'epub', 'Kindle, Play Books & Apple Books'),
  html('Interactive HTML', 'html', 'Single-file illustrated web book with zoom'),
  markdown('Markdown', 'md', 'Clean structured manuscript'),
  txt('Plain Text', 'txt', 'Universal plain text file');

  const BookExportFormat(this.label, this.ext, this.subtitle);
  final String label;
  final String ext;
  final String subtitle;
}

/// Unified Multi-Format Book Exporter (.PDF, .EPUB, .HTML, .MD, .TXT)
/// Supports Front Cover, Mid-Page Illustrations, Back Cover, and direct Save-to-Device.
class BookExportService {
  static String _safeBaseName(String title) {
    final cleaned = title
        .replaceAll(RegExp(r'[^\w\s-]'), '')
        .trim()
        .replaceAll(RegExp(r'\s+'), '_');
    return cleaned.isEmpty ? 'NovelCraft_Book' : cleaned;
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

  /// Generates bytes for the requested format and saves directly to the user's chosen location
  /// (Downloads / Files) with automatic local fallback in NovelCraft/Exports.
  static Future<String> exportAndDownload(
    NovelProject novel,
    BookExportFormat format,
  ) async {
    final Uint8List bytes;
    switch (format) {
      case BookExportFormat.pdf:
        bytes = await _buildPdfBytes(novel);
        break;
      case BookExportFormat.epub:
        bytes = await EpubExportService.buildEpubBytes(novel);
        break;
      case BookExportFormat.html:
        bytes = Uint8List.fromList(utf8.encode(await _buildInteractiveHtml(novel)));
        break;
      case BookExportFormat.markdown:
        bytes = Uint8List.fromList(utf8.encode(novel.toMarkdown()));
        break;
      case BookExportFormat.txt:
        bytes = Uint8List.fromList(utf8.encode(novel.toPlainText()));
        break;
    }

    final fileName = '${_safeBaseName(novel.title)}.${format.ext}';

    // Try native OS Save Dialog (saves directly to Android Downloads / Desktop folder!)
    try {
      final savedPath = await FilePicker.platform.saveFile(
        dialogTitle: 'Download ${format.label}',
        fileName: fileName,
        bytes: bytes,
      );
      if (savedPath != null && savedPath.isNotEmpty) {
        return savedPath;
      }
    } catch (_) {
      // Fall through to app documents export directory
    }

    final dir = await getApplicationDocumentsDirectory();
    final exportsDir = Directory(
      '${dir.path}${Platform.pathSeparator}NovelCraft${Platform.pathSeparator}Exports',
    );
    if (!await exportsDir.exists()) {
      await exportsDir.create(recursive: true);
    }
    final outFile = File('${exportsDir.path}${Platform.pathSeparator}$fileName');
    await outFile.writeAsBytes(bytes, flush: true);
    return outFile.path;
  }

  static pw.MemoryImage? _tryLoadPdfImage(String? path) {
    if (path == null || path.isEmpty) return null;
    final f = File(path);
    if (!f.existsSync()) return null;
    try {
      return pw.MemoryImage(f.readAsBytesSync());
    } catch (_) {
      return null;
    }
  }

  /// Builds a real publication-style PDF with Front Cover, Chapters, Mid-Page Illustrations, and Back Cover.
  static Future<Uint8List> _buildPdfBytes(NovelProject novel) async {
    final doc = pw.Document(
      title: novel.title,
      author: novel.author.isEmpty ? 'NovelCraft Author' : novel.author,
      creator: 'NovelCraft Studio',
    );

    final frontImg = _tryLoadPdfImage(novel.frontCoverPath);

    // 1. Front Cover Page
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a5,
        margin: const pw.EdgeInsets.all(28),
        build: (_) => pw.Center(
          child: pw.Column(
            mainAxisAlignment: pw.MainAxisAlignment.center,
            children: [
              if (frontImg != null) ...[
                pw.Expanded(
                  child: pw.ClipRRect(
                    horizontalRadius: 8,
                    verticalRadius: 8,
                    child: pw.Image(frontImg, fit: pw.BoxFit.contain),
                  ),
                ),
                pw.SizedBox(height: 18),
              ] else ...[
                pw.Container(
                  width: 60,
                  height: 2,
                  color: PdfColors.grey600,
                ),
                pw.SizedBox(height: 24),
              ],
              pw.Text(
                novel.title,
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  fontSize: 24,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              if (novel.author.trim().isNotEmpty) ...[
                pw.SizedBox(height: 8),
                pw.Text(
                  'by ${novel.author.trim()}',
                  textAlign: pw.TextAlign.center,
                  style: const pw.TextStyle(
                    fontSize: 13,
                    color: PdfColors.grey700,
                  ),
                ),
              ],
              pw.SizedBox(height: 6),
              pw.Text(
                novel.genre.toUpperCase(),
                style: const pw.TextStyle(
                  fontSize: 9,
                  letterSpacing: 2,
                  color: PdfColors.grey600,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    // 2. Manuscript Chapters & Mid-Page Illustrations
    final sections = _flattenReadable(novel.nodes);
    for (int i = 0; i < sections.length; i++) {
      final s = sections[i];
      final widgets = <pw.Widget>[
        pw.Center(
          child: pw.Text(
            novel.labelForType(s.type).toUpperCase(),
            style: const pw.TextStyle(
              fontSize: 8.5,
              letterSpacing: 2,
              color: PdfColors.grey600,
            ),
          ),
        ),
        pw.SizedBox(height: 4),
        pw.Center(
          child: pw.Text(
            s.title,
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(
              fontSize: 17,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ),
        pw.SizedBox(height: 14),
      ];

      final usedIds = <String>{};
      int lastEnd = 0;
      for (final match in inlineImageTokenRegex.allMatches(s.plainText)) {
        final chunk = s.plainText.substring(lastEnd, match.start);
        for (final para in chunk.split(RegExp(r'\n+')).where((p) => p.trim().isNotEmpty)) {
          widgets.add(
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 8),
              child: pw.Text(
                para.trim(),
                textAlign: pw.TextAlign.justify,
                style: const pw.TextStyle(fontSize: 10.5, lineSpacing: 4),
              ),
            ),
          );
        }
        final illus = s.illustrationById(match.group(1) ?? '');
        if (illus != null) {
          final memImg = _tryLoadPdfImage(illus.imagePath);
          if (memImg != null) {
            usedIds.add(illus.id);
            widgets.add(
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 10),
                child: pw.Column(
                  children: [
                    pw.ConstrainedBox(
                      constraints: const pw.BoxConstraints(maxHeight: 240),
                      child: pw.Image(memImg, fit: pw.BoxFit.contain),
                    ),
                    if (illus.caption.trim().isNotEmpty) ...[
                      pw.SizedBox(height: 4),
                      pw.Text(
                        illus.caption.trim(),
                        textAlign: pw.TextAlign.center,
                        style: pw.TextStyle(
                          fontSize: 8.5,
                          fontStyle: pw.FontStyle.italic,
                          color: PdfColors.grey700,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }
        }
        lastEnd = match.end;
      }

      final tail = s.plainText.substring(lastEnd);
      for (final para in tail.split(RegExp(r'\n+')).where((p) => p.trim().isNotEmpty)) {
        widgets.add(
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 8),
            child: pw.Text(
              para.trim(),
              textAlign: pw.TextAlign.justify,
              style: const pw.TextStyle(fontSize: 10.5, lineSpacing: 4),
            ),
          ),
        );
      }

      for (final illus in s.illustrations) {
        if (!usedIds.contains(illus.id)) {
          final memImg = _tryLoadPdfImage(illus.imagePath);
          if (memImg != null) {
            widgets.add(
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 10),
                child: pw.Column(
                  children: [
                    pw.ConstrainedBox(
                      constraints: const pw.BoxConstraints(maxHeight: 240),
                      child: pw.Image(memImg, fit: pw.BoxFit.contain),
                    ),
                    if (illus.caption.trim().isNotEmpty) ...[
                      pw.SizedBox(height: 4),
                      pw.Text(
                        illus.caption.trim(),
                        textAlign: pw.TextAlign.center,
                        style: pw.TextStyle(
                          fontSize: 8.5,
                          fontStyle: pw.FontStyle.italic,
                          color: PdfColors.grey700,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }
        }
      }

      doc.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a5,
          margin: const pw.EdgeInsets.fromLTRB(28, 32, 28, 32),
          footer: (ctx) => pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text(
              '${ctx.pageNumber}',
              style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey600),
            ),
          ),
          build: (_) => widgets,
        ),
      );
    }

    // 3. Optional Back Cover Page
    final backImg = _tryLoadPdfImage(novel.backCoverPath);
    final blurb = novel.backCoverBlurb.trim().isNotEmpty
        ? novel.backCoverBlurb.trim()
        : novel.synopsis.trim();
    if (backImg != null || blurb.isNotEmpty) {
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a5,
          margin: const pw.EdgeInsets.all(28),
          build: (_) => pw.Center(
            child: pw.Column(
              mainAxisAlignment: pw.MainAxisAlignment.center,
              children: [
                if (backImg != null) ...[
                  pw.ConstrainedBox(
                    constraints: const pw.BoxConstraints(maxHeight: 250),
                    child: pw.Image(backImg, fit: pw.BoxFit.contain),
                  ),
                  pw.SizedBox(height: 16),
                ],
                if (blurb.isNotEmpty)
                  pw.Text(
                    blurb,
                    textAlign: pw.TextAlign.center,
                    style: const pw.TextStyle(fontSize: 10.5, lineSpacing: 4),
                  ),
                pw.SizedBox(height: 24),
                pw.Text(
                  'Crafted with NovelCraft',
                  style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return doc.save();
  }

  static String _escHtml(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');

  static Future<String?> _toDataUri(String? path) async {
    if (path == null || path.isEmpty) return null;
    final f = File(path);
    if (!f.existsSync()) return null;
    final bytes = await f.readAsBytes();
    final lower = path.toLowerCase();
    final mime = lower.endsWith('.png')
        ? 'image/png'
        : lower.endsWith('.webp')
            ? 'image/webp'
            : 'image/jpeg';
    return 'data:$mime;base64,${base64Encode(bytes)}';
  }

  /// Builds a standalone Interactive Illustrated HTML Book with covers, mid-page tap-to-zoom art & theme toggle.
  static Future<String> _buildInteractiveHtml(NovelProject novel) async {
    final buf = StringBuffer();
    final frontUri = await _toDataUri(novel.frontCoverPath);
    final backUri = await _toDataUri(novel.backCoverPath);
    final blurb = novel.backCoverBlurb.trim().isNotEmpty
        ? novel.backCoverBlurb.trim()
        : novel.synopsis.trim();

    buf.writeln('''<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8"/>
<meta name="viewport" content="width=device-width, initial-scale=1.0"/>
<title>${_escHtml(novel.title)}</title>
<style>
  :root { --bg:#0A0B0E; --card:#12141A; --fg:#E6EAF2; --muted:#9BA8C7; --border:#232630; }
  body.light { --bg:#FAF6EE; --card:#FFFFFF; --fg:#1F1D1A; --muted:#6B655D; --border:#E5DDD0; }
  body { margin:0; background:var(--bg); color:var(--fg); font-family:Georgia,serif; line-height:1.85; transition:all .2s; }
  .topbar { position:sticky; top:0; background:var(--card); border-bottom:1px solid var(--border); padding:10px 18px; display:flex; justify-content:space-between; align-items:center; font-family:system-ui,sans-serif; z-index:10; }
  .topbar button { background:transparent; color:var(--fg); border:1px solid var(--border); border-radius:8px; padding:6px 12px; cursor:pointer; }
  main { max-width:700px; margin:0 auto; padding:32px 22px 80px; }
  .cover { text-align:center; padding:36px 0 48px; border-bottom:1px solid var(--border); margin-bottom:44px; }
  .cover img { max-width:100%; max-height:70vh; border-radius:12px; box-shadow:0 16px 40px rgba(0,0,0,.45); }
  h1 { font-size:2em; margin:18px 0 6px; }
  h2 { font-size:1.5em; text-align:center; margin:48px 0 18px; }
  p { margin:0 0 1em; text-align:justify; }
  figure { margin:24px 0; text-align:center; }
  figure img { max-width:100%; border-radius:10px; cursor:zoom-in; border:1px solid var(--border); }
  figcaption { font-size:.85em; color:var(--muted); font-style:italic; margin-top:8px; }
  .lightbox { display:none; position:fixed; inset:0; background:rgba(0,0,0,.92); align-items:center; justify-content:center; z-index:99; padding:20px; }
  .lightbox img { max-width:96vw; max-height:92vh; border-radius:8px; }
</style>
</head>
<body>
<div class="topbar">
  <strong>${_escHtml(novel.title)}</strong>
  <button onclick="document.body.classList.toggle('light')">Light / Dark</button>
</div>
<main>
  <section class="cover">
    ${frontUri != null ? '<img src="$frontUri" alt="Front Cover"/>' : ''}
    <h1>${_escHtml(novel.title)}</h1>
    ${novel.author.isNotEmpty ? '<div style="color:var(--muted)">by ${_escHtml(novel.author)}</div>' : ''}
  </section>''');

    final sections = _flattenReadable(novel.nodes);
    for (final s in sections) {
      buf.writeln('<section>');
      buf.writeln('<h2>${_escHtml(s.title)}</h2>');
      final usedIds = <String>{};
      int lastEnd = 0;
      for (final m in inlineImageTokenRegex.allMatches(s.plainText)) {
        final chunk = s.plainText.substring(lastEnd, m.start);
        for (final para in chunk.split(RegExp(r'\n+')).where((p) => p.trim().isNotEmpty)) {
          buf.writeln('<p>${_escHtml(para.trim())}</p>');
        }
        final illus = s.illustrationById(m.group(1) ?? '');
        if (illus != null) {
          final uri = await _toDataUri(illus.imagePath);
          if (uri != null) {
            usedIds.add(illus.id);
            buf.writeln(
              '<figure><img src="$uri" onclick="openZoom(this.src)"/>'
              '${illus.caption.trim().isNotEmpty ? '<figcaption>${_escHtml(illus.caption.trim())}</figcaption>' : ''}</figure>',
            );
          }
        }
        lastEnd = m.end;
      }
      final tail = s.plainText.substring(lastEnd);
      for (final para in tail.split(RegExp(r'\n+')).where((p) => p.trim().isNotEmpty)) {
        buf.writeln('<p>${_escHtml(para.trim())}</p>');
      }
      for (final illus in s.illustrations) {
        if (!usedIds.contains(illus.id)) {
          final uri = await _toDataUri(illus.imagePath);
          if (uri != null) {
            buf.writeln(
              '<figure><img src="$uri" onclick="openZoom(this.src)"/>'
              '${illus.caption.trim().isNotEmpty ? '<figcaption>${_escHtml(illus.caption.trim())}</figcaption>' : ''}</figure>',
            );
          }
        }
      }
      buf.writeln('</section>');
    }

    if (backUri != null || blurb.isNotEmpty) {
      buf.writeln('<section class="cover" style="border-bottom:none;border-top:1px solid var(--border);margin-top:48px;">');
      if (backUri != null) buf.writeln('<img src="$backUri" alt="Back Cover"/>');
      if (blurb.isNotEmpty) buf.writeln('<p style="margin-top:20px;text-align:center;">${_escHtml(blurb)}</p>');
      buf.writeln('<div style="margin-top:24px;font-size:.8em;color:var(--muted);">Crafted with NovelCraft™</div>');
      buf.writeln('</section>');
    }

    buf.writeln('''</main>
<div id="lb" class="lightbox" onclick="this.style.display='none'"><img id="lbImg"/></div>
<script>function openZoom(src){document.getElementById('lbImg').src=src;document.getElementById('lb').style.display='flex';}</script>
</body></html>''');
    return buf.toString();
  }
}
