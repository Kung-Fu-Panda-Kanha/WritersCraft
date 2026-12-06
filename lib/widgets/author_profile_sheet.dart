import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import '../models/novel_models.dart';
import '../services/app_icon_service.dart';
import '../state/app_state.dart';
import 'cloud_account_sheet.dart';

/// Renders the user's circular Author PFP applying their exact saved crop alignment & zoom scale.
class AuthorAvatarView extends StatelessWidget {
  final String? imagePath;
  final double alignX;
  final double alignY;
  final double scale;
  final double size;
  final Widget fallback;
  final int cacheWidth;

  const AuthorAvatarView({
    super.key,
    required this.imagePath,
    required this.alignX,
    required this.alignY,
    required this.scale,
    required this.size,
    required this.fallback,
    this.cacheWidth = 320,
  });

  @override
  Widget build(BuildContext context) {
    final hasFile = imagePath != null && File(imagePath!).existsSync();
    return SizedBox(
      width: size,
      height: size,
      child: ClipOval(
        child: hasFile
            ? Transform.scale(
                scale: scale.clamp(1.0, 3.0),
                child: Image.file(
                  File(imagePath!),
                  width: size,
                  height: size,
                  fit: BoxFit.cover,
                  alignment: Alignment(
                    alignX.clamp(-1.0, 1.0),
                    alignY.clamp(-1.0, 1.0),
                  ),
                  cacheWidth: cacheWidth,
                ),
              )
            : Center(child: fallback),
      ),
    );
  }
}

/// Interactive, futuristic Author Profile Studio with:
/// - 3D-Tilt & 3D-Flippable Front/Back Author ID Card
/// - Interactive Circular PFP Cropper (drag to pan + zoom slider)
/// - Live Author Level/XP, Unlockable Achievements, Writing DNA, Archetype & Card Finish
/// - Permanent Author Name (auto-fills new novels) & Google Drive backup sync
class AuthorProfileSheet extends StatefulWidget {
  final AppState appState;

  const AuthorProfileSheet({super.key, required this.appState});

  static Future<void> show(BuildContext context, AppState appState) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AuthorProfileSheet(appState: appState),
    );
  }

  @override
  State<AuthorProfileSheet> createState() => _AuthorProfileSheetState();
}

class _AuthorProfileSheetState extends State<AuthorProfileSheet>
    with TickerProviderStateMixin {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _bioCtrl;
  late final TextEditingController _sigCtrl;
  final GlobalKey _cardBoundaryKey = GlobalKey();
  late final AnimationController _ringCtrl;
  late final AnimationController _flipCtrl;

  double _tiltX = 0.0;
  double _tiltY = 0.0;
  bool _showBack = false;
  bool _backingUp = false;
  int _profileTab = 0; // 0 = Overview & Activity, 1 = Customize

  static const List<(String, int)> _auraSwatches = [
    ('Cyber Cyan', 0xFF38BDF8),
    ('Plasma Violet', 0xFFA855F7),
    ('Emerald Pulse', 0xFF10B981),
    ('Solar Gold', 0xFFF59E0B),
    ('Neon Rose', 0xFFF472B6),
    ('Platinum Ice', 0xFF9BA8C7),
  ];

  static const List<String> _archetypes = [
    'Worldbuilder',
    'Plot Architect',
    'Midnight Scribe',
    'Lorekeeper',
    'Mythmaker',
    'Poet',
  ];

  static const List<(String, String)> _cardStyles = [
    ('holographic', 'Holographic'),
    ('carbon', 'Obsidian Carbon'),
    ('solar', 'Solar Glass'),
  ];

  static const List<String> _statuses = [
    'In the Zone',
    'Drafting',
    'Poetry Flow',
    'Worldbuilding',
    'Editing',
  ];

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.appState.prefs.authorName);
    _bioCtrl = TextEditingController(text: widget.appState.prefs.authorBio);
    _sigCtrl = TextEditingController(text: widget.appState.prefs.authorSignature);
    _ringCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..repeat();
    _flipCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
  }

  @override
  void dispose() {
    _ringCtrl.dispose();
    _flipCtrl.dispose();
    _nameCtrl.dispose();
    _bioCtrl.dispose();
    _sigCtrl.dispose();
    super.dispose();
  }

  void _toggleFlip() {
    HapticFeedback.mediumImpact();
    setState(() {
      _showBack = !_showBack;
      _tiltX = 0.0;
      _tiltY = 0.0;
    });
    if (_showBack) {
      _flipCtrl.forward();
    } else {
      _flipCtrl.reverse();
    }
  }

  (int level, String rank, double progress, int nextGoal) _computeRank(int words) {
    if (words >= 50000) return (5, 'Grand Novelist', 1.0, 50000);
    if (words >= 10000) {
      return (4, 'World Architect', ((words - 10000) / 40000).clamp(0.0, 1.0), 50000);
    }
    if (words >= 2500) {
      return (3, 'Chronicler', ((words - 2500) / 7500).clamp(0.0, 1.0), 10000);
    }
    if (words >= 500) {
      return (2, 'Storyteller', ((words - 500) / 2000).clamp(0.0, 1.0), 2500);
    }
    return (1, 'Spark', (words / 500).clamp(0.0, 1.0), 500);
  }

  String _serialCode(String name, int novels) {
    final hash = name.codeUnits.fold<int>(17, (acc, c) => (acc * 31 + c) & 0xFFFF);
    final hex = hash.toRadixString(16).toUpperCase().padLeft(4, '0');
    return 'NC-$hex-${novels.toString().padLeft(2, '0')}';
  }

  Future<void> _pickAvatar() async {
    HapticFeedback.selectionClick();
    final res = await FilePicker.platform.pickFiles(type: FileType.image);
    final picked = res?.files.single;
    if (picked?.path == null) return;
    if (picked!.size > 8 * 1024 * 1024) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please pick an avatar image under 8 MB.'),
        ),
      );
      return;
    }

    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(
      '${docs.path}${Platform.pathSeparator}NovelCraft${Platform.pathSeparator}Profile',
    );
    if (!await dir.exists()) await dir.create(recursive: true);
    final ext = (picked.extension?.isNotEmpty ?? false) ? picked.extension! : 'jpg';
    final dest =
        '${dir.path}${Platform.pathSeparator}author_avatar_${DateTime.now().millisecondsSinceEpoch}.$ext';
    await File(picked.path!).copy(dest);
    widget.appState.updateAuthorProfile(
      authorAvatarPath: dest,
      authorAvatarAlignX: 0.0,
      authorAvatarAlignY: 0.0,
      authorAvatarScale: 1.0,
    );
    if (!mounted) return;
    setState(() {});
    // Immediately open interactive crop/frame studio so the user can choose the exact portion!
    await _openAvatarCropper(dest);
  }

  Future<void> _openAvatarCropper(String imagePath) async {
    if (!File(imagePath).existsSync()) return;
    double ax = widget.appState.prefs.authorAvatarAlignX;
    double ay = widget.appState.prefs.authorAvatarAlignY;
    double sc = widget.appState.prefs.authorAvatarScale;
    final ringColor = Color(widget.appState.prefs.authorRingColorValue);

    final applied = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withOpacity(0.86),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          backgroundColor: Color(widget.appState.prefs.themePreset.cardHex),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: BorderSide(color: ringColor.withOpacity(0.45)),
          ),
          title: Row(
            children: [
              Icon(Icons.crop_free_rounded, color: ringColor, size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Frame Your PFP',
                  style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
                ),
              ),
              TextButton(
                onPressed: () => setDlgState(() {
                  ax = 0.0;
                  ay = 0.0;
                  sc = 1.0;
                }),
                child: const Text('Reset', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Drag inside the circle to position & slide below to zoom.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(ctx).colorScheme.onSurface.withOpacity(0.65),
                ),
              ),
              const SizedBox(height: 16),
              GestureDetector(
                onPanUpdate: (d) {
                  setDlgState(() {
                    // Dragging right moves image right -> shifts alignment left
                    ax = (ax - d.delta.dx / (85 * sc)).clamp(-1.0, 1.0);
                    ay = (ay - d.delta.dy / (85 * sc)).clamp(-1.0, 1.0);
                  });
                },
                child: Container(
                  width: 214,
                  height: 214,
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: ringColor, width: 2.5),
                    boxShadow: [
                      BoxShadow(
                        color: ringColor.withOpacity(0.35),
                        blurRadius: 18,
                      ),
                    ],
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      AuthorAvatarView(
                        imagePath: imagePath,
                        alignX: ax,
                        alignY: ay,
                        scale: sc,
                        size: 204,
                        cacheWidth: 640,
                        fallback: const SizedBox.shrink(),
                      ),
                      // Subtle crosshair guides
                      IgnorePointer(
                        child: Container(
                          width: 204,
                          height: 204,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withOpacity(0.22),
                              width: 1,
                            ),
                          ),
                          child: CustomPaint(painter: _CropGridPainter()),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  const Icon(Icons.zoom_out_rounded, size: 18),
                  Expanded(
                    child: Slider(
                      value: sc,
                      min: 1.0,
                      max: 3.0,
                      divisions: 40,
                      activeColor: ringColor,
                      onChanged: (v) => setDlgState(() => sc = v),
                    ),
                  ),
                  const Icon(Icons.zoom_in_rounded, size: 18),
                ],
              ),
              Text(
                'Zoom ${sc.toStringAsFixed(2)}×',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: ringColor,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(ctx, true),
              icon: const Icon(Icons.check_rounded, size: 17),
              label: const Text('Set Avatar'),
              style: FilledButton.styleFrom(
                backgroundColor: ringColor,
                foregroundColor: Colors.black,
              ),
            ),
          ],
        ),
      ),
    );

    if (applied == true) {
      HapticFeedback.mediumImpact();
      widget.appState.updateAuthorProfile(
        authorAvatarAlignX: ax,
        authorAvatarAlignY: ay,
        authorAvatarScale: sc,
      );
      if (mounted) setState(() {});
    }
  }

  Future<void> _exportCardPng({bool shareAfter = false}) async {
    try {
      final boundary = _cardBoundaryKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;
      final docs = await getApplicationDocumentsDirectory();
      final dir = Directory(
        '${docs.path}${Platform.pathSeparator}NovelCraft${Platform.pathSeparator}Exports',
      );
      if (!await dir.exists()) await dir.create(recursive: true);
      final outPath =
          '${dir.path}${Platform.pathSeparator}WritersCraft_AuthorCard_${DateTime.now().millisecondsSinceEpoch}.png';
      await File(outPath).writeAsBytes(byteData.buffer.asUint8List(), flush: true);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      if (shareAfter) {
        final shared = await AppIconService.shareFile(
          outPath,
          text: "My Writer's Craft Author Pass",
        );
        if (!mounted) return;
        if (!shared) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Saved Author Card PNG to Exports!')),
          );
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Saved Author Card PNG to Exports!')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not export card image: $e')),
      );
    }
  }

  Future<void> _syncNow() async {
    if (widget.appState.googleAccount == null) {
      await CloudAccountSheet.show(context, widget.appState);
      if (mounted) setState(() {});
      return;
    }
    setState(() => _backingUp = true);
    try {
      widget.appState.updateAuthorProfile(
        authorName: _nameCtrl.text,
        authorBio: _bioCtrl.text,
      );
      await widget.appState.backupToGoogleDrive();
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profile, PFP Crop & Novels synced to Google Drive.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Drive sync failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _backingUp = false);
    }
  }

  List<Color> _cardGradientColors(String style, Color ringColor) {
    switch (style) {
      case 'carbon':
        return [
          const Color(0xFF0A0B0E),
          const Color(0xFF14161D),
          Color.lerp(const Color(0xFF0C0E14), ringColor, 0.14)!,
        ];
      case 'solar':
        return [
          Color.lerp(const Color(0xFF17131B), ringColor, 0.24)!,
          Color.lerp(const Color(0xFF10131C), ringColor, 0.10)!,
          const Color(0xFF0B0D12),
        ];
      case 'holographic':
      default:
        return [
          const Color(0xFF0E121B),
          Color.lerp(const Color(0xFF131926), ringColor, 0.22)!,
          const Color(0xFF090C12),
        ];
    }
  }

  Widget _buildCardFront({
    required Color ringColor,
    required String? avatarPath,
    required double alignX,
    required double alignY,
    required double scale,
    required int level,
    required String rankTitle,
    required double xpProgress,
    required int nextGoal,
    required String displayName,
    required String displayBio,
    required String archetype,
    required int totalNovels,
    required int totalWords,
    required int activeDays,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            // Animated Rotating Neon Aura Ring + Custom-Cropped PFP
            GestureDetector(
              onTap: _pickAvatar,
              child: SizedBox(
                width: 76,
                height: 76,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    AnimatedBuilder(
                      animation: _ringCtrl,
                      builder: (_, __) => Transform.rotate(
                        angle: _ringCtrl.value * 2 * math.pi,
                        child: Container(
                          width: 76,
                          height: 76,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: SweepGradient(
                              colors: [
                                ringColor,
                                ringColor.withOpacity(0.1),
                                Colors.white.withOpacity(0.85),
                                ringColor,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    Container(
                      width: 68,
                      height: 68,
                      decoration: const BoxDecoration(
                        color: Color(0xFF0D1017),
                        shape: BoxShape.circle,
                      ),
                      child: AuthorAvatarView(
                        imagePath: avatarPath,
                        alignX: alignX,
                        alignY: alignY,
                        scale: scale,
                        size: 68,
                        fallback: Icon(
                          Icons.person_rounded,
                          size: 34,
                          color: ringColor.withOpacity(0.85),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: ringColor,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFF0D1017),
                            width: 2,
                          ),
                        ),
                        child: const Icon(
                          Icons.camera_alt_rounded,
                          size: 12,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2.5),
                        decoration: BoxDecoration(
                          color: ringColor.withOpacity(0.16),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: ringColor.withOpacity(0.45)),
                        ),
                        child: Text(
                          'LV.$level · ${rankTitle.toUpperCase()}',
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.9,
                            color: ringColor,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2.5),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '✦ $archetype',
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            color: Colors.white.withOpacity(0.85),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    displayBio,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Colors.white.withOpacity(0.68),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Author Rank XP Progress Bar
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'AUTHOR XP',
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
                color: Colors.white.withOpacity(0.55),
              ),
            ),
            Text(
              level >= 5
                  ? 'MAX RANK · $totalWords words'
                  : '$totalWords / $nextGoal words to Lv.${level + 1}',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: ringColor,
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: xpProgress,
            minHeight: 5,
            backgroundColor: Colors.white.withOpacity(0.1),
            valueColor: AlwaysStoppedAnimation<Color>(ringColor),
          ),
        ),
        const SizedBox(height: 13),

        // 3 Neon Stat Chips
        Row(
          children: [
            _NeonStatTile(label: 'NOVELS', value: '$totalNovels', accent: ringColor),
            const SizedBox(width: 8),
            _NeonStatTile(label: 'WORDS', value: '$totalWords', accent: ringColor),
            const SizedBox(width: 8),
            _NeonStatTile(label: 'ACTIVE DAYS', value: '$activeDays', accent: ringColor),
          ],
        ),
        const SizedBox(height: 10),

        // Interactive Card Footer Strip
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: ringColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  '${widget.appState.prefs.authorStatus} · ${_serialCode(displayName, totalNovels)}',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontFamily: 'monospace',
                    letterSpacing: 0.6,
                    color: Colors.white.withOpacity(0.55),
                  ),
                ),
              ],
            ),
            if (false) Text(
              'ID ${_serialCode(displayName, totalNovels)}',
              style: TextStyle(
                fontSize: 9.5,
                fontFamily: 'monospace',
                letterSpacing: 1.0,
                color: Colors.white.withOpacity(0.42),
              ),
            ),
            InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: _toggleFlip,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: ringColor.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: ringColor.withOpacity(0.4)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.flip_rounded, size: 12, color: ringColor),
                    const SizedBox(width: 5),
                    Text(
                      'Flip Back',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: ringColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCardBack({
    required Color ringColor,
    required String displayName,
    required String displayBio,
    required int level,
    required String rankTitle,
    required String archetype,
    required int totalNovels,
    required int totalWords,
    required int totalPages,
    required int todayWords,
    required int dailyGoal,
  }) {
    final appState = widget.appState;
    final avgWordsPerPage = totalPages == 0 ? 0 : (totalWords / totalPages).round();
    final dailyProgress = (todayWords / dailyGoal).clamp(0.0, 1.0);
    final badges = <(String, IconData, bool)>[
      ('First Spark', Icons.auto_stories_rounded, totalNovels >= 1),
      ('Wordsmith', Icons.edit_note_rounded, totalWords >= 500),
      ('Page Crafter', Icons.layers_rounded, totalPages >= 5),
      ('Lore Weaver', Icons.public_rounded,
          appState.totalLoreEntries > 0 || appState.totalMapPins > 0),
      ('Audio Muse', Icons.music_note_rounded,
          appState.prefs.soundtracks.isNotEmpty),
      ('Cloud Guard', Icons.cloud_done_rounded, appState.googleAccount != null),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Metallic Top Stripe + Procedural Barcode
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "WRITER'S CRAFT STUDIO PASS",
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.4,
                      color: ringColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${_serialCode(displayName, totalNovels)} · $archetype',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontFamily: 'monospace',
                      color: Colors.white.withOpacity(0.62),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              width: 58,
              height: 24,
              child: CustomPaint(
                painter: _BarcodePainter(
                  seed: displayName.hashCode,
                  color: ringColor.withOpacity(0.85),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 11),

        // Today's Daily Goal Progress
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'TODAY\'S GOAL',
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.1,
                color: Colors.white.withOpacity(0.55),
              ),
            ),
            Text(
              '$todayWords / $dailyGoal words',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: ringColor,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: LinearProgressIndicator(
            value: dailyProgress,
            minHeight: 4.5,
            backgroundColor: Colors.white.withOpacity(0.1),
            valueColor: AlwaysStoppedAnimation<Color>(ringColor),
          ),
        ),
        const SizedBox(height: 11),

        // Unlockable Achievements Grid
        Text(
          'UNLOCKED ACHIEVEMENTS',
          style: TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.1,
            color: Colors.white.withOpacity(0.55),
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: badges.map((b) {
            final unlocked = b.$3;
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: unlocked
                    ? ringColor.withOpacity(0.16)
                    : Colors.white.withOpacity(0.04),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: unlocked
                      ? ringColor.withOpacity(0.5)
                      : Colors.white.withOpacity(0.1),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    b.$2,
                    size: 12,
                    color: unlocked ? ringColor : Colors.white.withOpacity(0.28),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    b.$1,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: unlocked
                          ? Colors.white
                          : Colors.white.withOpacity(0.32),
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 11),

        // Writing DNA Insights Row
        Row(
          children: [
            _NeonStatTile(label: 'PAGES', value: '$totalPages', accent: ringColor),
            const SizedBox(width: 8),
            _NeonStatTile(
                label: 'AVG W/PAGE', value: '$avgWordsPerPage', accent: ringColor),
            const SizedBox(width: 8),
            _NeonStatTile(
              label: 'TRACKS',
              value: '${appState.prefs.soundtracks.length}',
              accent: ringColor,
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Backside Actions: Copy Author Card + Flip to Front
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () {
                final summary =
                    '✦ $displayName — Lv.$level $rankTitle ($archetype)\n'
                    '$displayBio\n'
                    'Novels: $totalNovels · Words: $totalWords · Pages: $totalPages · Writer\'s Craft Studio';
                Clipboard.setData(ClipboardData(text: summary));
                HapticFeedback.lightImpact();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Copied Author Card bio & stats to clipboard.'),
                  ),
                );
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.copy_rounded,
                        size: 12, color: Colors.white.withOpacity(0.85)),
                    const SizedBox(width: 5),
                    const Text(
                      'Copy Bio',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: _exportCardPng,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.image_outlined,
                        size: 12, color: Colors.white.withOpacity(0.85)),
                    const SizedBox(width: 5),
                    const Text(
                      'Save PNG',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: _toggleFlip,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: ringColor.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: ringColor.withOpacity(0.4)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.flip_rounded, size: 12, color: ringColor),
                    const SizedBox(width: 5),
                    Text(
                      'Flip Front',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: ringColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = widget.appState;
    final prefs = appState.prefs;
    final colorScheme = Theme.of(context).colorScheme;
    final ringColor = Color(prefs.authorRingColorValue);
    final avatarPath = prefs.authorAvatarPath;
    final hasAvatar = avatarPath != null && File(avatarPath).existsSync();
    final totalWords = appState.totalStudioWords;
    final totalNovels = appState.novels.length;
    final totalPages = appState.totalStudioPages;
    final activeDays = appState.totalWritingDays;
    final todayWords = appState.todayWordsWritten;
    final (level, rankTitle, xpProgress, nextGoal) = _computeRank(totalWords);
    final displayName =
        _nameCtrl.text.trim().isEmpty ? 'Author' : _nameCtrl.text.trim();
    final displayBio = _bioCtrl.text.trim().isEmpty
        ? 'Crafting worlds, one chapter at a time.'
        : _bioCtrl.text.trim();

    return Container(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      decoration: BoxDecoration(
        color: Color(prefs.themePreset.cardHex).withOpacity(0.98),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(color: ringColor.withOpacity(0.35)),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag Handle
            Center(
              child: Container(
                width: 42,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: ringColor.withOpacity(0.45),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),

            // Header
            Row(
              children: [
                Icon(Icons.badge_outlined, color: ringColor, size: 20),
                const SizedBox(width: 8),
                const Text(
                  'Author Identity Studio',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const Spacer(),
                Text(
                  'Tilt · Double-tap flip',
                  style: TextStyle(
                    fontSize: 10.5,
                    color: ringColor.withOpacity(0.85),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Interactive 3D-Tilt + 3D-Flippable Front/Back Author ID Card
            GestureDetector(
              onDoubleTap: _toggleFlip,
              onPanUpdate: (d) {
                setState(() {
                  _tiltY = (_tiltY + d.delta.dx * 0.008).clamp(-0.24, 0.24);
                  _tiltX = (_tiltX - d.delta.dy * 0.008).clamp(-0.20, 0.20);
                });
              },
              onPanEnd: (_) {
                HapticFeedback.lightImpact();
                setState(() {
                  _tiltX = 0.0;
                  _tiltY = 0.0;
                });
              },
              onPanCancel: () => setState(() {
                _tiltX = 0.0;
                _tiltY = 0.0;
              }),
              child: AnimatedBuilder(
                animation: _flipCtrl,
                builder: (context, _) {
                  final flipAngle = _flipCtrl.value * math.pi;
                  final isBackVisible = flipAngle > math.pi / 2;
                  return TweenAnimationBuilder<Offset>(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    tween: Tween<Offset>(end: Offset(_tiltX, _tiltY)),
                    builder: (context, offset, _) {
                      final cardColors =
                          _cardGradientColors(prefs.authorCardStyle, ringColor);
                      return Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.identity()
                          ..setEntry(3, 2, 0.0014)
                          ..rotateX(offset.dx)
                          ..rotateY(offset.dy + flipAngle),
                        child: RepaintBoundary(
                          key: _cardBoundaryKey,
                          child: Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(22),
                            gradient: LinearGradient(
                              begin: Alignment(
                                  -1.0 + offset.dy * 2.4, -1.0 + offset.dx * 2.4),
                              end: Alignment(
                                  1.0 + offset.dy * 2.4, 1.0 + offset.dx * 2.4),
                              colors: cardColors,
                            ),
                            border: Border.all(
                              color: ringColor.withOpacity(0.55),
                              width: 1.25,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: ringColor.withOpacity(0.24),
                                blurRadius: 24,
                                offset:
                                    Offset(-offset.dy * 16, offset.dx * 16 + 8),
                              ),
                            ],
                          ),
                          child: isBackVisible
                              ? Transform(
                                  alignment: Alignment.center,
                                  transform: Matrix4.identity()..rotateY(math.pi),
                                  child: _buildCardBack(
                                    ringColor: ringColor,
                                    displayName: displayName,
                                    displayBio: displayBio,
                                    level: level,
                                    rankTitle: rankTitle,
                                    archetype: prefs.authorArchetype,
                                    totalNovels: totalNovels,
                                    totalWords: totalWords,
                                    totalPages: totalPages,
                                    todayWords: todayWords,
                                    dailyGoal: prefs.dailyWordGoal,
                                  ),
                                )
                              : _buildCardFront(
                                  ringColor: ringColor,
                                  avatarPath: avatarPath,
                                  alignX: prefs.authorAvatarAlignX,
                                  alignY: prefs.authorAvatarAlignY,
                                  scale: prefs.authorAvatarScale,
                                  level: level,
                                  rankTitle: rankTitle,
                                  xpProgress: xpProgress,
                                  nextGoal: nextGoal,
                                  displayName: displayName,
                                  displayBio: displayBio,
                                  archetype: prefs.authorArchetype,
                                  totalNovels: totalNovels,
                                  totalWords: totalWords,
                                  activeDays: activeDays,
                                ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 12),

            // Clean 2-Tab Segmented Switcher (Zero Clutter: Overview & Activity vs Customize)
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(
                  value: 0,
                  icon: Icon(Icons.insights_rounded, size: 16),
                  label: Text('Overview & Activity'),
                ),
                ButtonSegment(
                  value: 1,
                  icon: Icon(Icons.tune_rounded, size: 16),
                  label: Text('Customize'),
                ),
              ],
              selected: {_profileTab},
              onSelectionChanged: (sel) {
                HapticFeedback.selectionClick();
                setState(() => _profileTab = sel.first);
              },
            ),
            const SizedBox(height: 14),

            if (_profileTab == 0) ...[
              // Quick Card Actions Row
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _toggleFlip,
                      icon: const Icon(Icons.flip_rounded, size: 16),
                      label: Text(_showBack ? 'Front' : 'Back'),
                      style: OutlinedButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _exportCardPng(shareAfter: true),
                      icon: const Icon(Icons.share_rounded, size: 16),
                      label: const Text('Share'),
                      style: OutlinedButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: _backingUp ? null : _syncNow,
                      icon: _backingUp
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(
                              appState.googleAccount != null
                                  ? Icons.cloud_upload_outlined
                                  : Icons.cloud_outlined,
                              size: 16,
                            ),
                      label: Text(appState.googleAccount != null ? 'Sync' : 'Drive'),
                      style: FilledButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // 28-Day Writing Activity Heatmap Card
              Builder(
                builder: (_) {
                  final log = appState.globalDailyWordLog;
                  final streak = appState.globalStreakDays;
                  final now = DateTime.now();
                  final days = List.generate(28, (i) {
                    final d = now.subtract(Duration(days: 27 - i));
                    final key =
                        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
                    return log[key] ?? 0;
                  });
                  return Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest.withOpacity(0.24),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Theme.of(context).dividerColor),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '28-DAY WRITING ACTIVITY',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.1,
                                color: colorScheme.onSurface.withOpacity(0.6),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2.5),
                              decoration: BoxDecoration(
                                color: ringColor.withOpacity(0.16),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                '$streak-day streak · $todayWords/${prefs.dailyWordGoal}w today',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: ringColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 7,
                            crossAxisSpacing: 6,
                            mainAxisSpacing: 6,
                            childAspectRatio: 1.45,
                          ),
                          itemCount: days.length,
                          itemBuilder: (_, idx) {
                            final w = days[idx];
                            final intensity = w <= 0
                                ? 0.0
                                : (w / prefs.dailyWordGoal).clamp(0.22, 1.0);
                            return Tooltip(
                              message: '$w words',
                              child: Container(
                                decoration: BoxDecoration(
                                  color: intensity == 0
                                      ? colorScheme.onSurface.withOpacity(0.07)
                                      : ringColor.withOpacity(intensity),
                                  borderRadius: BorderRadius.circular(6),
                                  border: intensity > 0.7
                                      ? Border.all(
                                          color: Colors.white.withOpacity(0.35),
                                          width: 0.8,
                                        )
                                      : null,
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),

              // Library Breakdown by Writing Format
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest.withOpacity(0.24),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Theme.of(context).dividerColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'WORKS BY FORMAT',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.1,
                        color: colorScheme.onSurface.withOpacity(0.6),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: WritingProjectType.values.map((t) {
                        final cnt = appState.novels
                            .where((n) => n.projectType == t)
                            .length;
                        return Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: cnt > 0
                                ? ringColor.withOpacity(0.14)
                                : colorScheme.onSurface.withOpacity(0.05),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: cnt > 0
                                  ? ringColor.withOpacity(0.45)
                                  : Theme.of(context).dividerColor,
                            ),
                          ),
                          child: Text(
                            '${t.pluralLabel}: $cnt',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight:
                                  cnt > 0 ? FontWeight.w700 : FontWeight.w500,
                              color: cnt > 0
                                  ? colorScheme.onSurface
                                  : colorScheme.onSurface.withOpacity(0.48),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            ] else ...[
              // TAB 2: CUSTOMIZE PROFILE
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickAvatar,
                      icon: const Icon(Icons.photo_library_outlined, size: 16),
                      label: Text(hasAvatar ? 'Change PFP' : 'Upload PFP'),
                      style: OutlinedButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  if (hasAvatar) ...[
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () => _openAvatarCropper(avatarPath),
                      icon: const Icon(Icons.crop_free_rounded, size: 16),
                      label: const Text('Crop'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: ringColor,
                        side: BorderSide(color: ringColor.withOpacity(0.55)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.outlined(
                      tooltip: 'Remove PFP',
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        appState.updateAuthorProfile(clearAvatar: true);
                        setState(() {});
                      },
                      icon: const Icon(Icons.delete_outline_rounded,
                          size: 18, color: Colors.redAccent),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 14),

              // Card Finish Selector
              Text(
                'CARD FINISH',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.1,
                  color: colorScheme.onSurface.withOpacity(0.55),
                ),
              ),
              const SizedBox(height: 7),
              Row(
                children: _cardStyles.map((st) {
                  final active = prefs.authorCardStyle == st.$1;
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: ChoiceChip(
                        label: SizedBox(
                          width: double.infinity,
                          child: Text(
                            st.$2,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                        selected: active,
                        showCheckmark: false,
                        selectedColor: ringColor.withOpacity(0.22),
                        side: BorderSide(
                          color:
                              active ? ringColor : Theme.of(context).dividerColor,
                        ),
                        onSelected: (_) {
                          HapticFeedback.selectionClick();
                          appState.updateAuthorProfile(authorCardStyle: st.$1);
                          setState(() {});
                        },
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),

              // Writer Archetype Selector
              Text(
                'WRITER ARCHETYPE',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.1,
                  color: colorScheme.onSurface.withOpacity(0.55),
                ),
              ),
              const SizedBox(height: 7),
              SizedBox(
                height: 36,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: _archetypes.map((arch) {
                    final active = prefs.authorArchetype == arch;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(arch, style: const TextStyle(fontSize: 11.5)),
                        selected: active,
                        showCheckmark: false,
                        selectedColor: ringColor.withOpacity(0.2),
                        side: BorderSide(
                          color:
                              active ? ringColor : Theme.of(context).dividerColor,
                        ),
                        onSelected: (_) {
                          HapticFeedback.selectionClick();
                          appState.updateAuthorProfile(authorArchetype: arch);
                          setState(() {});
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 12),

              // Writing Status Mood Selector
              Text(
                'WRITING STATUS',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.1,
                  color: colorScheme.onSurface.withOpacity(0.55),
                ),
              ),
              const SizedBox(height: 7),
              SizedBox(
                height: 36,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: _statuses.map((st) {
                    final active = prefs.authorStatus == st;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(st, style: const TextStyle(fontSize: 11.5)),
                        selected: active,
                        showCheckmark: false,
                        selectedColor: ringColor.withOpacity(0.2),
                        side: BorderSide(
                          color:
                              active ? ringColor : Theme.of(context).dividerColor,
                        ),
                        onSelected: (_) {
                          HapticFeedback.selectionClick();
                          appState.updateAuthorProfile(authorStatus: st);
                          setState(() {});
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 14),

              // Holographic Aura Ring Color Picker + Match Theme
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'HOLOGRAPHIC AURA RING',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.1,
                      color: colorScheme.onSurface.withOpacity(0.55),
                    ),
                  ),
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      appState.updateAuthorProfile(
                        authorRingColorValue: prefs.accentColorValue,
                      );
                      setState(() {});
                    },
                    child: Padding(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      child: Text(
                        'Match Theme',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Color(prefs.accentColorValue),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: _auraSwatches.map((sw) {
                  final active = prefs.authorRingColorValue == sw.$2;
                  return Tooltip(
                    message: sw.$1,
                    child: GestureDetector(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        appState.updateAuthorProfile(authorRingColorValue: sw.$2);
                        setState(() {});
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: Color(sw.$2),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: active ? Colors.white : Colors.transparent,
                            width: 2.2,
                          ),
                          boxShadow: active
                              ? [
                                  BoxShadow(
                                    color: Color(sw.$2).withOpacity(0.6),
                                    blurRadius: 12,
                                  ),
                                ]
                              : null,
                        ),
                        child: active
                            ? const Icon(Icons.check_rounded,
                                size: 16, color: Colors.black)
                            : null,
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),

              // Daily Word Goal Slider
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'DAILY WORD GOAL',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.1,
                      color: colorScheme.onSurface.withOpacity(0.55),
                    ),
                  ),
                  Text(
                    '${prefs.dailyWordGoal} words / day',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: ringColor,
                    ),
                  ),
                ],
              ),
              Slider(
                value: prefs.dailyWordGoal.toDouble().clamp(250, 5000),
                min: 250,
                max: 5000,
                divisions: 19,
                activeColor: ringColor,
                onChanged: (v) {
                  appState.updateAuthorProfile(dailyWordGoal: v.round());
                  setState(() {});
                },
              ),
              const SizedBox(height: 8),

              TextField(
                controller: _nameCtrl,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Permanent Author Name',
                  helperText: 'Auto-fills new projects (still editable per work)',
                  prefixIcon: const Icon(Icons.edit_outlined, size: 18),
                  filled: true,
                  fillColor:
                      colorScheme.surfaceContainerHighest.withOpacity(0.24),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              TextField(
                controller: _bioCtrl,
                maxLines: 2,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Writer Bio / Tagline',
                  prefixIcon: const Icon(Icons.auto_awesome_outlined, size: 18),
                  filled: true,
                  fillColor:
                      colorScheme.surfaceContainerHighest.withOpacity(0.24),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              TextField(
                controller: _sigCtrl,
                decoration: InputDecoration(
                  labelText: 'Author Signature / Pen Mark',
                  helperText: 'Stamps on poems, quote cards & journals',
                  prefixIcon: const Icon(Icons.draw_outlined, size: 18),
                  filled: true,
                  fillColor:
                      colorScheme.surfaceContainerHighest.withOpacity(0.24),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              FilledButton.icon(
                onPressed: () {
                  appState.updateAuthorProfile(
                    authorName: _nameCtrl.text,
                    authorBio: _bioCtrl.text,
                    authorSignature: _sigCtrl.text,
                  );
                  HapticFeedback.mediumImpact();
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Saved author profile for ${appState.prefs.authorName}.',
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.check_rounded, size: 18),
                label: const Text('Save Author Profile'),
                style: FilledButton.styleFrom(
                  backgroundColor: ringColor,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _NeonStatTile extends StatelessWidget {
  final String label;
  final String value;
  final Color accent;

  const _NeonStatTile({
    required this.label,
    required this.value,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 6),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: accent.withOpacity(0.22)),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              label,
              style: TextStyle(
                fontSize: 8.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.9,
                color: Colors.white.withOpacity(0.55),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CropGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Colors.white.withOpacity(0.24)
      ..strokeWidth = 0.8;
    final thirdW = size.width / 3;
    final thirdH = size.height / 3;
    canvas.drawLine(Offset(thirdW, 0), Offset(thirdW, size.height), p);
    canvas.drawLine(Offset(thirdW * 2, 0), Offset(thirdW * 2, size.height), p);
    canvas.drawLine(Offset(0, thirdH), Offset(size.width, thirdH), p);
    canvas.drawLine(Offset(0, thirdH * 2), Offset(size.width, thirdH * 2), p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _BarcodePainter extends CustomPainter {
  final int seed;
  final Color color;

  const _BarcodePainter({required this.seed, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final rng = math.Random(seed);
    double x = 0;
    while (x < size.width - 2) {
      final w = rng.nextBool() ? 2.2 : 1.1;
      if (rng.nextDouble() > 0.28) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, 0, w, size.height),
            const Radius.circular(1),
          ),
          paint,
        );
      }
      x += w + 1.5;
    }
  }

  @override
  bool shouldRepaint(covariant _BarcodePainter oldDelegate) =>
      oldDelegate.seed != seed || oldDelegate.color != color;
}
