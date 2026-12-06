import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../models/novel_models.dart';
import '../state/app_state.dart';

/// Persisted Interactive World Map Pinboard — upload a fantasy/city map (under 10 MB),
/// pinch to zoom, and tap anywhere to drop saved location pins for this novel.
class WorldMapSheet extends StatefulWidget {
  final AppState appState;

  const WorldMapSheet({super.key, required this.appState});

  static Future<void> show(BuildContext context, AppState appState) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => WorldMapSheet(appState: appState),
    );
  }

  @override
  State<WorldMapSheet> createState() => _WorldMapSheetState();
}

class _WorldMapSheetState extends State<WorldMapSheet> {
  Future<void> _pickMapImage(NovelProject novel) async {
    final res = await FilePicker.platform.pickFiles(type: FileType.image);
    final file = res?.files.single;
    if (file?.path == null) return;
    if (file!.size > 10 * 1024 * 1024) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please choose a map image under 10 MB for smooth performance.'),
        ),
      );
      return;
    }
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(
      '${docs.path}${Platform.pathSeparator}NovelCraft${Platform.pathSeparator}Maps',
    );
    if (!await dir.exists()) await dir.create(recursive: true);
    final dest =
        '${dir.path}${Platform.pathSeparator}world_map_${novel.id}_${DateTime.now().millisecondsSinceEpoch}.png';
    await File(file.path!).copy(dest);
    widget.appState.setNovelWorldMapImage(novel, dest);
    if (mounted) setState(() {});
  }

  Future<void> _addPinAt(NovelProject novel, double nx, double ny) async {
    final nameCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Drop Location Pin'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Location Name',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: noteCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Lore / Scene Notes',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save Pin'),
          ),
        ],
      ),
    );
    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      widget.appState.addWorldMapPin(
        novel,
        WorldMapPin(
          name: nameCtrl.text.trim(),
          notes: noteCtrl.text.trim(),
          dx: nx.clamp(0.05, 0.95),
          dy: ny.clamp(0.05, 0.95),
        ),
      );
      if (mounted) setState(() {});
    }
  }

  Future<void> _inspectPin(NovelProject novel, WorldMapPin pin) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.place_rounded,
                size: 20, color: Theme.of(ctx).colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                pin.name,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        content: Text(
          pin.notes.isEmpty ? 'No lore notes added for this location yet.' : pin.notes,
          style: const TextStyle(fontSize: 14, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () {
              widget.appState.removeWorldMapPin(novel, pin.id);
              Navigator.pop(ctx);
              if (mounted) setState(() {});
            },
            style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
            child: const Text('Delete Pin'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final novel = widget.appState.activeNovel;
    if (novel == null) return const SizedBox.shrink();
    final prefs = widget.appState.prefs;
    final colorScheme = Theme.of(context).colorScheme;
    final mapPath = novel.worldMapImagePath;
    final hasImage = mapPath != null && File(mapPath).existsSync();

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
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 6),
            child: Row(
              children: [
                Icon(Icons.map_outlined, color: colorScheme.primary, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'World Map Pinboard',
                        style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        '${novel.worldMapPins.length} saved pins · Saved with "${novel.title}"',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: colorScheme.onSurface.withOpacity(0.5),
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _pickMapImage(novel),
                  icon: const Icon(Icons.upload_file_rounded, size: 16),
                  label: const Text('Map'),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Tap anywhere to drop a saved pin · Tap a pin to inspect or delete.',
                style: TextStyle(
                  fontSize: 11.5,
                  color: colorScheme.onSurface.withOpacity(0.55),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: InteractiveViewer(
                  minScale: 1.0,
                  maxScale: 3.5,
                  child: LayoutBuilder(
                    builder: (context, box) => GestureDetector(
                      onTapUp: (details) {
                        final local = details.localPosition;
                        _addPinAt(
                          novel,
                          local.dx / box.maxWidth,
                          local.dy / box.maxHeight,
                        );
                      },
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (hasImage)
                            Image.file(File(mapPath), fit: BoxFit.cover)
                          else
                            Container(
                              decoration: BoxDecoration(
                                color: const Color(0xFF0C0E14),
                                border: Border.all(
                                  color: Theme.of(context).dividerColor,
                                ),
                              ),
                              child: CustomPaint(
                                painter: _SubtleGridPainter(),
                                child: Center(
                                  child: Text(
                                    'Tap anywhere to drop a location pin\nor upload your own map above',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      height: 1.5,
                                      color: colorScheme.onSurface.withOpacity(0.4),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ...novel.worldMapPins.map(
                            (pin) => Positioned(
                              left: (pin.dx * box.maxWidth) - 16,
                              top: (pin.dy * box.maxHeight) - 16,
                              child: GestureDetector(
                                onTap: () => _inspectPin(novel, pin),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(5),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF161922),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: colorScheme.primary,
                                          width: 1.5,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: colorScheme.primary.withOpacity(0.45),
                                            blurRadius: 10,
                                          ),
                                        ],
                                      ),
                                      child: Icon(
                                        Icons.place_rounded,
                                        size: 15,
                                        color: colorScheme.primary,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xDE0A0B0E),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(
                                          color: Colors.white.withOpacity(0.14),
                                        ),
                                      ),
                                      child: Text(
                                        pin.name,
                                        style: const TextStyle(
                                          color: Color(0xFFE6EAF2),
                                          fontSize: 10,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SubtleGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Colors.white.withOpacity(0.04)
      ..strokeWidth = 1;
    const step = 36.0;
    for (double x = step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
    }
    for (double y = step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
