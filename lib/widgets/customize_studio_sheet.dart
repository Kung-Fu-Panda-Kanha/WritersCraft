import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../state/app_state.dart';
import 'package:flutter/services.dart';
import '../services/app_icon_service.dart';
import '../theme/app_theme.dart';
import 'about_creator_sheet.dart';

/// Interactive Studio Customization sheet with:
/// - Themes + Accent Color Studio
/// - Live Tab: Custom Video Live Wallpaper (25 MB limit, Speed 0.5x/0.75x/1x, Fit, Tint, Battery Saver) + Built-in Live Wallpapers
/// - Photo Tab: Custom Photo Wallpaper (10 MB limit, Blur, Dimmer, Fit, Tint)
/// - Style Tab: Glass Opacity, Font Size, Line Spacing
class CustomizeStudioSheet extends StatefulWidget {
  final AppState appState;

  const CustomizeStudioSheet({super.key, required this.appState});

  static Future<void> show(BuildContext context, AppState appState) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CustomizeStudioSheet(appState: appState),
    );
  }

  @override
  State<CustomizeStudioSheet> createState() => _CustomizeStudioSheetState();
}

class _CustomizeStudioSheetState extends State<CustomizeStudioSheet> {
  static const int _maxVideoBytes = 25 * 1024 * 1024; // 25 MB limit
  static const int _maxPhotoBytes = 10 * 1024 * 1024; // 10 MB limit

  static const _tintSwatches = <int?>[
    null,
    0xFF090D16, // Midnight
    0xFF312E81, // Indigo
    0xFF064E3B, // Forest
    0xFF701A75, // Plum
    0xFF78350F, // Amber
  ];

  int _tabIndex = 0;
  bool _copyingMedia = false;

  Future<String?> _persistPickedFile(String sourcePath, String prefix) async {
    try {
      final docs = await getApplicationDocumentsDirectory();
      final wpDir = Directory(
        '${docs.path}${Platform.pathSeparator}NovelCraft${Platform.pathSeparator}Wallpapers',
      );
      if (!await wpDir.exists()) {
        await wpDir.create(recursive: true);
      }
      final ext = sourcePath.contains('.')
          ? sourcePath.substring(sourcePath.lastIndexOf('.'))
          : '';
      final destPath =
          '${wpDir.path}${Platform.pathSeparator}${prefix}_${DateTime.now().millisecondsSinceEpoch}$ext';
      await File(sourcePath).copy(destPath);
      return destPath;
    } catch (_) {
      return sourcePath;
    }
  }

  Future<void> _pickCustomWallpaper() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.image);
    final picked = result?.files.single;
    if (picked?.path == null || picked!.path!.isEmpty) return;

    final fileSize = await File(picked.path!).length();
    if (fileSize > _maxPhotoBytes) {
      if (!mounted) return;
      final mb = (fileSize / (1024 * 1024)).toStringAsFixed(1);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Photo is $mb MB — please choose an image under 10 MB to keep Writer\'s Craft smooth.',
          ),
        ),
      );
      return;
    }

    setState(() => _copyingMedia = true);
    final savedPath = await _persistPickedFile(picked.path!, 'photo');
    if (savedPath != null) {
      widget.appState.updatePreferences(
        customWallpaperPath: savedPath,
        liveWallpaper: LiveWallpaperType.none,
      );
    }
    if (mounted) setState(() => _copyingMedia = false);
  }

  Future<void> _pickCustomVideo() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.video);
    final picked = result?.files.single;
    if (picked?.path == null || picked!.path!.isEmpty) return;

    final fileSize = await File(picked.path!).length();
    if (fileSize > _maxVideoBytes) {
      if (!mounted) return;
      final mb = (fileSize / (1024 * 1024)).toStringAsFixed(1);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Video is $mb MB — please choose a clip under 25 MB to prevent phone heating & lag.',
          ),
        ),
      );
      return;
    }

    setState(() => _copyingMedia = true);
    final savedPath = await _persistPickedFile(picked.path!, 'video');
    if (savedPath != null) {
      widget.appState.updatePreferences(
        customVideoPath: savedPath,
        liveWallpaper: LiveWallpaperType.none,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Custom live video wallpaper applied!')),
        );
      }
    }
    if (mounted) setState(() => _copyingMedia = false);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.appState,
      builder: (context, _) {
        final prefs = widget.appState.prefs;
        final colorScheme = Theme.of(context).colorScheme;

        return Container(
          height: MediaQuery.of(context).size.height * 0.82,
          decoration: BoxDecoration(
            color: Color(prefs.themePreset.cardHex).withOpacity(0.97),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
            border: Border.all(color: Theme.of(context).dividerColor),
          ),
          child: Column(
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(top: 10),
                decoration: BoxDecoration(
                  color: colorScheme.onSurface.withOpacity(0.22),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 12, 8),
                child: Row(
                  children: [
                    Icon(Icons.palette_outlined, color: colorScheme.primary),
                    const SizedBox(width: 10),
                    const Text(
                      'Studio Customization',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 0, label: Text('Themes')),
                    ButtonSegment(value: 1, label: Text('Live')),
                    ButtonSegment(value: 2, label: Text('Photo')),
                    ButtonSegment(value: 3, label: Text('Icon+')),
                  ],
                  selected: {_tabIndex},
                  onSelectionChanged: (s) => setState(() => _tabIndex = s.first),
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
                  children: [
                    if (_tabIndex == 0) _buildThemesTab(prefs),
                    if (_tabIndex == 1) _buildLiveTab(prefs),
                    if (_tabIndex == 2) _buildPhotoTab(prefs),
                    if (_tabIndex == 3) _buildStyleTab(prefs),
                    const SizedBox(height: 18),
                    Divider(color: Theme.of(context).dividerColor),
                    const SizedBox(height: 6),
                    Center(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () {
                          Navigator.pop(context);
                          AboutCreatorSheet.show(context, widget.appState);
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          child: Text(
                            'Writer\'s Craft™ · Created by Panda',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: colorScheme.onSurface.withOpacity(0.5),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildThemesTab(StudioPreferences prefs) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          margin: const EdgeInsets.only(bottom: 14),
          child: SwitchListTile(
            title: const Text(
              'Quiet Editorial Mode',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
            ),
            subtitle: const Text(
              'Calm literary desk — quiet surfaces, clean typography.',
              style: TextStyle(fontSize: 11.5),
            ),
            value: prefs.quietEditorialMode,
            onChanged: (v) {
              HapticFeedback.selectionClick();
              widget.appState.updatePreferences(
                quietEditorialMode: v,
                liveWallpaper: v ? LiveWallpaperType.none : null,
              );
            },
          ),
        ),
        const Text('Curated Themes',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: AppThemePreset.values.map((preset) {
            final selected = prefs.themePreset == preset;
            return InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => widget.appState.updatePreferences(
                themePreset: preset,
                accentColorValue: preset.defaultAccentHex,
                resetCustomColors: true,
              ),
              child: Container(
                width: 150,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Color(preset.bgHex),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: selected
                        ? Color(preset.defaultAccentHex)
                        : Colors.grey.withOpacity(0.3),
                    width: selected ? 2 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 8,
                      backgroundColor: Color(preset.defaultAccentHex),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        preset.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: preset.isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 20),
        const Text('Custom Accent Color',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        const SizedBox(height: 10),
        Wrap(
          spacing: 12,
          runSpacing: 10,
          children: AppTheme.accentSwatches.map((hex) {
            final active = prefs.accentColorValue == hex;
            return GestureDetector(
              onTap: () => widget.appState.updatePreferences(accentColorValue: hex),
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: Color(hex),
                  shape: BoxShape.circle,
                  border: active
                      ? Border.all(color: Colors.white, width: 2.5)
                      : null,
                ),
                child: active
                    ? const Icon(Icons.check, size: 17, color: Colors.white)
                    : null,
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildWallpaperControls(StudioPreferences prefs, {required bool isVideo}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (isVideo) ...[
          const SizedBox(height: 12),
          const Text('Playback Speed',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
          const SizedBox(height: 6),
          SegmentedButton<double>(
            segments: const [
              ButtonSegment(value: 0.5, label: Text('0.5x')),
              ButtonSegment(value: 0.75, label: Text('0.75x')),
              ButtonSegment(value: 1.0, label: Text('1.0x')),
            ],
            selected: {prefs.videoPlaybackSpeed},
            onSelectionChanged: (s) =>
                widget.appState.updatePreferences(videoPlaybackSpeed: s.first),
          ),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            const Text('Scale Fit',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
            const Spacer(),
            ChoiceChip(
              label: const Text('Fill Screen', style: TextStyle(fontSize: 11.5)),
              selected: prefs.wallpaperFitCover,
              onSelected: (_) =>
                  widget.appState.updatePreferences(wallpaperFitCover: true),
            ),
            const SizedBox(width: 6),
            ChoiceChip(
              label: const Text('Fit Inside', style: TextStyle(fontSize: 11.5)),
              selected: !prefs.wallpaperFitCover,
              onSelected: (_) =>
                  widget.appState.updatePreferences(wallpaperFitCover: false),
            ),
          ],
        ),
        const SizedBox(height: 10),
        const Text('Color Tint Overlay',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          children: _tintSwatches.map((hex) {
            final active = prefs.wallpaperTintValue == hex;
            return GestureDetector(
              onTap: () => widget.appState.updatePreferences(
                wallpaperTintValue: hex,
                clearWallpaperTint: hex == null,
              ),
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: hex != null ? Color(hex) : Colors.transparent,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: active ? Colors.white : Colors.grey.withOpacity(0.5),
                    width: active ? 2.5 : 1,
                  ),
                ),
                child: hex == null
                    ? const Icon(Icons.block, size: 14)
                    : (active
                        ? const Icon(Icons.check, size: 14, color: Colors.white)
                        : null),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 10),
        Text('Wallpaper Blur: ${prefs.wallpaperBlur.round()} px',
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
        Slider(
          value: prefs.wallpaperBlur,
          min: 0,
          max: 18,
          divisions: 18,
          onChanged: (v) => widget.appState.updatePreferences(wallpaperBlur: v),
        ),
        Text('Readability Dimmer: ${(prefs.wallpaperDim * 100).round()}%',
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
        Slider(
          value: prefs.wallpaperDim,
          min: 0,
          max: 0.85,
          divisions: 17,
          onChanged: (v) => widget.appState.updatePreferences(wallpaperDim: v),
        ),
      ],
    );
  }

  Widget _buildLiveTab(StudioPreferences prefs) {
    final hasVideo =
        prefs.customVideoPath != null && prefs.customVideoPath!.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Battery Saver (Auto-pause while typing)',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          subtitle: const Text('Prevents phone heating during long writing sessions',
              style: TextStyle(fontSize: 11.5)),
          value: prefs.batterySaverPause,
          onChanged: (v) => widget.appState.updatePreferences(batterySaverPause: v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Pure Matte Canvas in Write Mode', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
          subtitle: const Text('Hides live/video wallpaper while writing for zero distraction & cooler battery', style: TextStyle(fontSize: 11.5)),
          value: prefs.pureMatteInWriteMode,
          onChanged: (v) => widget.appState.updatePreferences(pureMatteInWriteMode: v),
        ),
        const SizedBox(height: 8),
        const Text(
          'Custom Video Live Wallpaper (Max 25 MB)',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: _copyingMedia ? null : _pickCustomVideo,
          icon: _copyingMedia
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.video_library_rounded),
          label: Text(hasVideo
              ? 'Change Custom Video Wallpaper'
              : 'Upload Custom Video (.mp4)'),
        ),
        if (hasVideo) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () =>
                widget.appState.updatePreferences(clearCustomWallpaper: true),
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
            label: const Text('Remove Custom Video'),
          ),
          _buildWallpaperControls(prefs, isVideo: true),
        ],
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Animation Speed',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
            ),
            Text(
              '${prefs.wallpaperSpeed.toStringAsFixed(1)}×',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Color(prefs.accentColorValue),
              ),
            ),
          ],
        ),
        Slider(
          value: prefs.wallpaperSpeed.clamp(0.4, 2.0),
          min: 0.4,
          max: 2.0,
          divisions: 16,
          onChanged: (v) => widget.appState.updatePreferences(wallpaperSpeed: v),
        ),
        const SizedBox(height: 8),
        const Text(
          'Built-In Animated Live Wallpapers',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        ),
        const SizedBox(height: 8),
        ...LiveWallpaperType.values.map((lw) {
          final selected = !hasVideo && prefs.liveWallpaper == lw;
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              dense: true,
              title: Text(lw.label, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(lw.description, style: const TextStyle(fontSize: 12)),
              trailing: selected
                  ? Icon(Icons.check_circle_rounded,
                      color: Color(prefs.accentColorValue))
                  : const Icon(Icons.circle_outlined, size: 20),
              onTap: () => widget.appState.updatePreferences(
                clearCustomWallpaper: true,
                liveWallpaper: lw,
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildPhotoTab(StudioPreferences prefs) {
    final hasPhoto = prefs.customWallpaperPath != null &&
        prefs.customWallpaperPath!.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Custom Static Photo Wallpaper (Max 10 MB)',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: _copyingMedia ? null : _pickCustomWallpaper,
          icon: _copyingMedia
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.add_photo_alternate_rounded),
          label: Text(hasPhoto
              ? 'Change Photo Wallpaper'
              : 'Choose Photo From Gallery'),
        ),
        if (hasPhoto) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () =>
                widget.appState.updatePreferences(clearCustomWallpaper: true),
            icon: const Icon(Icons.delete_outline_rounded),
            label: const Text('Remove Photo Wallpaper'),
          ),
        ],
        _buildWallpaperControls(prefs, isVideo: false),
      ],
    );
  }

  Future<void> _pickCustomAppIcon() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.image);
    final picked = res?.files.single;
    if (picked?.path == null || picked!.path!.isEmpty) return;
    final saved = await _persistPickedFile(picked.path!, 'custom_icon');
    if (saved != null) {
      widget.appState.updatePreferences(customAppIconPath: saved);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Custom studio emblem set! Tap "Pin Home Shortcut" to add it to your Android home screen.'),
        ),
      );
    }
  }

  Widget _buildStyleTab(StudioPreferences prefs) {
    final accent = Color(prefs.accentColorValue);
    final hasCustomIcon = prefs.customAppIconPath != null &&
        File(prefs.customAppIconPath!).existsSync();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'App Icon Studio',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
        ),
        const SizedBox(height: 4),
        Text(
          'Switch your Android launcher icon between 6 built-in styles, or upload a custom emblem & pin it to your home screen.',
          style: TextStyle(
            fontSize: 11.5,
            color: Theme.of(context).colorScheme.onSurface.withOpacity(0.58),
          ),
        ),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 0.92,
          children: AppIconService.builtInIcons.map((opt) {
            final active = !hasCustomIcon && prefs.appIconPreset == opt.id;
            return InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () async {
                HapticFeedback.selectionClick();
                widget.appState.updatePreferences(
                  appIconPreset: opt.id,
                  clearCustomAppIcon: true,
                );
                final switched = await AppIconService.setNativeLauncherIcon(opt.id);
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      switched
                          ? 'Switched launcher icon to ${opt.label}! (Android may take a few seconds to refresh.)'
                          : 'Applied ${opt.label} studio icon.',
                    ),
                  ),
                );
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: active
                      ? accent.withOpacity(0.16)
                      : Theme.of(context)
                          .colorScheme
                          .surfaceContainerHighest
                          .withOpacity(0.24),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: active ? accent : Theme.of(context).dividerColor,
                    width: active ? 1.5 : 1,
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.asset(
                        opt.assetPath,
                        width: 48,
                        height: 48,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      opt.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _pickCustomAppIcon,
                icon: const Icon(Icons.upload_rounded, size: 16),
                label: Text(hasCustomIcon ? 'Change Image' : 'Upload Icon'),
              ),
            ),
            if (hasCustomIcon) ...[
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: () async {
                    final ok = await AppIconService.pinCustomHomeShortcut(
                      imagePath: prefs.customAppIconPath!,
                    );
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          ok
                              ? 'Confirm the Android popup to pin your custom Writer\'s Craft icon!'
                              : 'Custom shortcut pinning is supported on Android 8+ launchers.',
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.add_to_home_screen_rounded, size: 16),
                  label: const Text('Pin Shortcut'),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 18),
        const Divider(),
        const SizedBox(height: 12),
        Text('Glass Panel Opacity: ${(prefs.panelOpacity * 100).round()}%',
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
        Slider(
          value: prefs.panelOpacity,
          min: 0.35,
          max: 0.98,
          divisions: 21,
          onChanged: (v) => widget.appState.updatePreferences(panelOpacity: v),
        ),
        const SizedBox(height: 10),
        Text('Editor Font Size: ${prefs.editorFontSize.toStringAsFixed(1)} pt',
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
        Slider(
          value: prefs.editorFontSize,
          min: 14,
          max: 24,
          divisions: 20,
          onChanged: (v) => widget.appState.updatePreferences(editorFontSize: v),
        ),
        const SizedBox(height: 10),
        Text('Line Spacing: ${prefs.editorLineHeight.toStringAsFixed(2)}x',
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
        Slider(
          value: prefs.editorLineHeight,
          min: 1.4,
          max: 2.2,
          divisions: 16,
          onChanged: (v) => widget.appState.updatePreferences(editorLineHeight: v),
        ),
      ],
    );
  }
}
