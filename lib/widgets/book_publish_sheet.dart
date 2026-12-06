import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../models/novel_models.dart';
import '../services/book_export_service.dart';
import '../state/app_state.dart';

/// Book Covers (Front Cover, Back Cover, Blurb) & Multi-Format Book Export (.PDF, .EPUB, .HTML, .MD, .TXT).
class BookPublishSheet extends StatefulWidget {
  final AppState appState;
  final NovelProject novel;
  final int initialTab; // 0 = Covers, 1 = Export

  const BookPublishSheet({
    super.key,
    required this.appState,
    required this.novel,
    this.initialTab = 1,
  });

  static Future<void> show(
    BuildContext context,
    AppState appState, {
    NovelProject? novel,
    int initialTab = 1,
  }) {
    final target = novel ?? appState.activeNovel;
    if (target == null) return Future.value();
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BookPublishSheet(
        appState: appState,
        novel: target,
        initialTab: initialTab,
      ),
    );
  }

  @override
  State<BookPublishSheet> createState() => _BookPublishSheetState();
}

class _BookPublishSheetState extends State<BookPublishSheet> {
  late int _tab;
  late TextEditingController _blurbCtrl;
  BookExportFormat? _exportingFormat;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab;
    _blurbCtrl = TextEditingController(text: widget.novel.backCoverBlurb);
  }

  @override
  void dispose() {
    _blurbCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickCover({required bool isFront}) async {
    final res = await FilePicker.platform.pickFiles(type: FileType.image);
    final file = res?.files.single;
    if (file?.path == null) return;
    if (file!.size > 8 * 1024 * 1024) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please choose a cover image under 8 MB for smooth performance.'),
        ),
      );
      return;
    }
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(
      '${docs.path}${Platform.pathSeparator}NovelCraft${Platform.pathSeparator}Covers',
    );
    if (!await dir.exists()) await dir.create(recursive: true);
    final ext = (file.extension?.isNotEmpty ?? false) ? file.extension! : 'jpg';
    final prefix = isFront ? 'front' : 'back';
    final dest =
        '${dir.path}${Platform.pathSeparator}${prefix}_${widget.novel.id}_${DateTime.now().millisecondsSinceEpoch}.$ext';
    await File(file.path!).copy(dest);
    widget.appState.updateNovelCovers(
      widget.novel,
      frontCoverPath: isFront ? dest : null,
      backCoverPath: isFront ? null : dest,
    );
    if (mounted) setState(() {});
  }

  Future<void> _runExport(BookExportFormat format) async {
    if (_exportingFormat != null) return;
    setState(() => _exportingFormat = format);
    try {
      await widget.appState.saveNow();
      final savedPath =
          await BookExportService.exportAndDownload(widget.novel, format);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Saved ${format.label}: $savedPath'),
          duration: const Duration(seconds: 4),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Export failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _exportingFormat = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefs = widget.appState.prefs;
    final cs = Theme.of(context).colorScheme;
    final novel = widget.novel;

    return Container(
      height: MediaQuery.of(context).size.height * 0.82,
      decoration: BoxDecoration(
        color: Color(prefs.themePreset.cardHex).withOpacity(0.98),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
            child: Row(
              children: [
                Icon(Icons.auto_stories_outlined, color: cs.primary, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Book Covers & Export',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        novel.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: cs.onSurface.withOpacity(0.55),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<int>(
              segments: const [
                ButtonSegment(
                  value: 0,
                  icon: Icon(Icons.image_outlined, size: 16),
                  label: Text('Book Covers'),
                ),
                ButtonSegment(
                  value: 1,
                  icon: Icon(Icons.download_rounded, size: 16),
                  label: Text('Download Book'),
                ),
              ],
              selected: {_tab},
              onSelectionChanged: (s) => setState(() => _tab = s.first),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
              children: _tab == 0
                  ? [
                      Text(
                        'Add a custom Front Cover and Back Cover (max 8 MB each). They appear in your Library, Book Reader, and exported PDF / EPUB / HTML books.',
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.45,
                          color: cs.onSurface.withOpacity(0.6),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: _CoverSlotCard(
                              title: 'Front Cover',
                              imagePath: novel.frontCoverPath,
                              onUpload: () => _pickCover(isFront: true),
                              onClear: () {
                                widget.appState.updateNovelCovers(
                                  novel,
                                  clearFrontCover: true,
                                );
                                setState(() {});
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _CoverSlotCard(
                              title: 'Back Cover',
                              imagePath: novel.backCoverPath,
                              onUpload: () => _pickCover(isFront: false),
                              onClear: () {
                                widget.appState.updateNovelCovers(
                                  novel,
                                  clearBackCover: true,
                                );
                                setState(() {});
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'BACK COVER BLURB / SYNOPSIS',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.1,
                          color: cs.onSurface.withOpacity(0.55),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _blurbCtrl,
                        maxLines: 4,
                        decoration: InputDecoration(
                          hintText:
                              'Write the teaser text shown on the back cover of your book...',
                          filled: true,
                          fillColor: cs.onSurface.withOpacity(0.04),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onChanged: (val) => widget.appState.updateNovelCovers(
                          novel,
                          backCoverBlurb: val,
                        ),
                      ),
                    ]
                  : [
                      Text(
                        'Download your complete novel at any time — including Front Cover, Back Cover, and all mid-page illustrations.',
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.45,
                          color: cs.onSurface.withOpacity(0.6),
                        ),
                      ),
                      const SizedBox(height: 14),
                      ...BookExportFormat.values.map((fmt) {
                        final busy = _exportingFormat == fmt;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Material(
                            color: cs.onSurface.withOpacity(0.04),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                              side: BorderSide(color: Theme.of(context).dividerColor),
                            ),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: _exportingFormat == null
                                  ? () => _runExport(fmt)
                                  : null,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 13),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 42,
                                      height: 42,
                                      decoration: BoxDecoration(
                                        color: cs.primary.withOpacity(0.14),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Center(
                                        child: Text(
                                          '.${fmt.ext.toUpperCase()}',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                            color: cs.primary,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            fmt.label,
                                            style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            fmt.subtitle,
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              color: cs.onSurface.withOpacity(0.55),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (busy)
                                      const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    else
                                      Icon(
                                        Icons.download_rounded,
                                        size: 20,
                                        color: cs.primary,
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                    ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CoverSlotCard extends StatelessWidget {
  final String title;
  final String? imagePath;
  final VoidCallback onUpload;
  final VoidCallback onClear;

  const _CoverSlotCard({
    required this.title,
    required this.imagePath,
    required this.onUpload,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hasFile = imagePath != null && File(imagePath!).existsSync();

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: cs.onSurface.withOpacity(0.04),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        children: [
          AspectRatio(
            aspectRatio: 2 / 3,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: hasFile
                  ? Image.file(
                      File(imagePath!),
                      fit: BoxFit.cover,
                      cacheWidth: 480,
                    )
                  : Container(
                      color: cs.onSurface.withOpacity(0.05),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.add_photo_alternate_outlined,
                            size: 28,
                            color: cs.onSurface.withOpacity(0.35),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'No $title',
                            style: TextStyle(
                              fontSize: 11,
                              color: cs.onSurface.withOpacity(0.45),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            title,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: FilledButton.tonal(
                  onPressed: onUpload,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    minimumSize: const Size(0, 32),
                  ),
                  child: Text(
                    hasFile ? 'Change' : 'Upload',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
              ),
              if (hasFile) ...[
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'Remove cover',
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  onPressed: onClear,
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
