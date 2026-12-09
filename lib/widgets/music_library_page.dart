import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import '../services/studio_audio_service.dart';
import '../state/app_state.dart';

/// Upgraded Offline Music Studio Page on the Writer's Craft Homepage:
/// - 3 Built-In Offline Lo-Fi Focus Tracks ready immediately
/// - Seekable Now Playing Deck with Prev/Play-Pause/Next, Loop, Volume & Sleep Timer
/// - User Imported Offline Tracks (MP3, M4A, WAV, OGG, AAC)
class MusicLibraryPage extends StatelessWidget {
  final AppState appState;

  const MusicLibraryPage({super.key, required this.appState});

  String _fmtDuration(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _importTrack(BuildContext context) async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['mp3', 'm4a', 'wav', 'ogg', 'aac'],
    );
    final file = res?.files.single;
    if (file?.path == null) return;
    if (file!.size > 20 * 1024 * 1024) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please choose an audio file under 20 MB for low battery load.'),
        ),
      );
      return;
    }

    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(
      '${docs.path}${Platform.pathSeparator}NovelCraft${Platform.pathSeparator}Audio',
    );
    if (!await dir.exists()) await dir.create(recursive: true);
    final ext = (file.extension?.isNotEmpty ?? false) ? file.extension! : 'mp3';
    final id = DateTime.now().millisecondsSinceEpoch.toString();
    final dest = '${dir.path}${Platform.pathSeparator}track_$id.$ext';
    await File(file.path!).copy(dest);

    final rawName = file.name.replaceAll(RegExp(r'\.[^.]+$'), '');
    final track = SoundtrackItem(
      id: id,
      title: rawName.isEmpty ? 'Ambient Track' : rawName,
      filePath: dest,
      subtitle: 'Imported · ${ext.toUpperCase()}',
    );
    HapticFeedback.selectionClick();
    appState.addSoundtrack(track);
    await appState.audio.playTrack(track);
  }

  @override
  Widget build(BuildContext context) {
    final audio = appState.audio;
    final userTracks = appState.prefs.soundtracks;
    final builtIns = StudioAudioService.builtInTracks;
    final cs = Theme.of(context).colorScheme;

    return AnimatedBuilder(
      animation: audio,
      builder: (context, _) {
        final current = audio.currentTrack;
        final sleepRem = audio.sleepMinutesRemaining;

        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 100),
          children: [
            // Header Row
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Writing Soundtrack',
                        style: TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${builtIns.length} built-in Lo-Fi · ${userTracks.length} imported',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: cs.onSurface.withOpacity(0.55),
                        ),
                      ),
                    ],
                  ),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => _importTrack(context),
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: const Text('Import'),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Active Now-Playing Deck with Seekbar + Sleep Timer
            if (current != null) ...[
              Container(
                padding: const EdgeInsets.fromLTRB(16, 14, 14, 10),
                decoration: BoxDecoration(
                  color: Theme.of(context).cardTheme.color,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: cs.primary.withOpacity(0.4)),
                  boxShadow: [
                    BoxShadow(
                      color: cs.primary.withOpacity(0.12),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: cs.primary.withOpacity(0.16),
                            shape: BoxShape.circle,
                            border: Border.all(color: cs.primary.withOpacity(0.45)),
                          ),
                          child: Icon(
                            audio.isPlaying
                                ? Icons.graphic_eq_rounded
                                : Icons.music_note_rounded,
                            size: 19,
                            color: cs.primary,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                current.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14.5,
                                ),
                              ),
                              Text(
                                current.subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: cs.onSurface.withOpacity(0.55),
                                ),
                              ),
                            ],
                          ),
                        ),
                        // Sleep Timer Menu
                        PopupMenuButton<int?>(
                          tooltip: 'Sleep Timer',
                          onSelected: (mins) {
                            HapticFeedback.selectionClick();
                            audio.setSleepTimer(mins);
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: null, child: Text('Sleep Timer: Off')),
                            PopupMenuItem(value: 15, child: Text('Stop in 15 min')),
                            PopupMenuItem(value: 30, child: Text('Stop in 30 min')),
                            PopupMenuItem(value: 60, child: Text('Stop in 60 min')),
                          ],
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: sleepRem != null
                                  ? cs.primary.withOpacity(0.18)
                                  : cs.onSurface.withOpacity(0.06),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.bedtime_outlined,
                                  size: 13,
                                  color: sleepRem != null
                                      ? cs.primary
                                      : cs.onSurface.withOpacity(0.6),
                                ),
                                if (sleepRem != null) ...[
                                  const SizedBox(width: 4),
                                  Text(
                                    '${sleepRem}m',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: cs.primary,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    // Isolated Seekable Progress Slider (zero full-page rebuilds while playing!)
                    ValueListenableBuilder<Duration>(
                      valueListenable: audio.positionNotifier,
                      builder: (_, pos, __) => Column(
                        children: [
                          SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              trackHeight: 3,
                              thumbShape: const RoundSliderThumbShape(
                                  enabledThumbRadius: 5.5),
                            ),
                            child: Slider(
                              value: audio.progress,
                              onChanged: audio.duration.inMilliseconds > 0
                                  ? (v) => audio.seek(
                                        Duration(
                                          milliseconds:
                                              (audio.duration.inMilliseconds * v)
                                                  .round(),
                                        ),
                                      )
                                  : null,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  _fmtDuration(pos),
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: cs.onSurface.withOpacity(0.5),
                                  ),
                                ),
                                Text(
                                  _fmtDuration(audio.duration),
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: cs.onSurface.withOpacity(0.5),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Transport Controls
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton(
                          tooltip: audio.loop ? 'Loop On' : 'Loop Off',
                          icon: Icon(
                            Icons.repeat_rounded,
                            size: 19,
                            color: audio.loop
                                ? cs.primary
                                : cs.onSurface.withOpacity(0.4),
                          ),
                          onPressed: audio.toggleLoop,
                        ),
                        IconButton(
                          icon: const Icon(Icons.skip_previous_rounded, size: 24),
                          onPressed: () => audio.playAdjacent(userTracks, -1),
                        ),
                        IconButton(
                          icon: Icon(
                            audio.isPlaying
                                ? Icons.pause_circle_filled_rounded
                                : Icons.play_circle_filled_rounded,
                            size: 38,
                            color: cs.primary,
                          ),
                          onPressed: audio.togglePlayPause,
                        ),
                        IconButton(
                          icon: const Icon(Icons.skip_next_rounded, size: 24),
                          onPressed: () => audio.playAdjacent(userTracks, 1),
                        ),
                        IconButton(
                          tooltip: 'Stop',
                          icon: const Icon(Icons.stop_circle_outlined, size: 20),
                          onPressed: audio.stop,
                        ),
                      ],
                    ),
                    // Volume Row
                    Row(
                      children: [
                        Icon(
                          Icons.volume_down_rounded,
                          size: 16,
                          color: cs.onSurface.withOpacity(0.5),
                        ),
                        Expanded(
                          child: Slider(
                            value: audio.volume,
                            onChanged: audio.setVolume,
                          ),
                        ),
                        Text(
                          '${(audio.volume * 100).round()}%',
                          style: TextStyle(
                            fontSize: 11,
                            color: cs.onSurface.withOpacity(0.55),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
            ],

            // Dual-Layer Ambient Sound Mixer (layers softly under any Lo-Fi or imported track)
            Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              decoration: BoxDecoration(
                color: Theme.of(context).cardTheme.color,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: audio.ambientMode != 'off'
                      ? cs.primary.withOpacity(0.4)
                      : Theme.of(context).dividerColor,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.waves_rounded, size: 16, color: cs.primary),
                      const SizedBox(width: 7),
                      const Text(
                        'Ambient Layer Mixer',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                      ),
                      const Spacer(),
                      for (final m in const [
                        ('off', 'Off'),
                        ('rain', 'Rain'),
                        ('vinyl', 'Vinyl'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(left: 5),
                          child: ChoiceChip(
                            visualDensity: VisualDensity.compact,
                            label: Text(m.$2, style: const TextStyle(fontSize: 10.5)),
                            selected: audio.ambientMode == m.$1,
                            showCheckmark: false,
                            onSelected: (_) {
                              HapticFeedback.selectionClick();
                              audio.setAmbientMode(m.$1);
                            },
                          ),
                        ),
                    ],
                  ),
                  if (audio.ambientMode != 'off')
                    Row(
                      children: [
                        Icon(Icons.volume_down_rounded,
                            size: 15, color: cs.onSurface.withOpacity(0.5)),
                        Expanded(
                          child: Slider(
                            value: audio.ambientVolume,
                            onChanged: audio.setAmbientVolume,
                          ),
                        ),
                        Text(
                          '${(audio.ambientVolume * 100).round()}%',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: cs.onSurface.withOpacity(0.55),
                          ),
                        ),
                      ],
                    ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(Icons.keyboard_alt_outlined, size: 16),
                      const SizedBox(width: 8),
                      const Text(
                        'Typewriter Clicks',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                      ),
                      const Spacer(),
                      Switch.adaptive(
                        value: audio.typewriterEnabled,
                        onChanged: (v) {
                          HapticFeedback.selectionClick();
                          audio.setTypewriterEnabled(v);
                        },
                      ),
                    ],
                  ),
                  if (audio.typewriterEnabled)
                    Row(
                      children: [
                        Icon(Icons.volume_down_rounded,
                            size: 15, color: cs.onSurface.withOpacity(0.5)),
                        Expanded(
                          child: Slider(
                            value: audio.typewriterVolume,
                            onChanged: audio.setTypewriterVolume,
                          ),
                        ),
                        Text(
                          '${(audio.typewriterVolume * 100).round()}%',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: cs.onSurface.withOpacity(0.55),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Built-In Offline Lo-Fi Focus Section
            Text(
              'BUILT-IN LO-FI FOCUS',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
                color: cs.primary,
              ),
            ),
            const SizedBox(height: 8),
            ...builtIns.map((t) => _TrackTile(
                  track: t,
                  active: current?.id == t.id,
                  isPlaying: audio.isPlaying,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    if (current?.id == t.id) {
                      audio.togglePlayPause();
                    } else {
                      audio.playTrack(t);
                    }
                  },
                )),
            const SizedBox(height: 16),

            // User Imported Tracks Section
            Text(
              'YOUR IMPORTED TRACKS',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
                color: cs.onSurface.withOpacity(0.55),
              ),
            ),
            const SizedBox(height: 8),
            if (userTracks.isEmpty)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Theme.of(context).cardTheme.color,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Theme.of(context).dividerColor),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.library_music_outlined,
                      size: 32,
                      color: cs.primary.withOpacity(0.45),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Import Your Own Music',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Tap Import above to add local MP3, M4A, WAV, or OGG files (up to 20 MB).',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurface.withOpacity(0.55),
                      ),
                    ),
                  ],
                ),
              )
            else
              ...userTracks.map((t) => _TrackTile(
                    track: t,
                    active: current?.id == t.id,
                    isPlaying: audio.isPlaying,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      if (current?.id == t.id) {
                        audio.togglePlayPause();
                      } else {
                        audio.playTrack(t);
                      }
                    },
                    onDelete: () {
                      if (current?.id == t.id) audio.stop();
                      appState.removeSoundtrack(t.id);
                    },
                  )),
          ],
        );
      },
    );
  }
}

class _TrackTile extends StatelessWidget {
  final SoundtrackItem track;
  final bool active;
  final bool isPlaying;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  const _TrackTile({
    required this.track,
    required this.active,
    required this.isPlaying,
    required this.onTap,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Theme.of(context).cardTheme.color,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: active
                ? cs.primary.withOpacity(0.55)
                : Theme.of(context).dividerColor,
          ),
        ),
        child: ListTile(
          onTap: onTap,
          leading: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: active
                  ? cs.primary.withOpacity(0.2)
                  : cs.onSurface.withOpacity(0.06),
              shape: BoxShape.circle,
            ),
            child: Icon(
              active && isPlaying
                  ? Icons.pause_rounded
                  : Icons.play_arrow_rounded,
              color: cs.primary,
              size: 20,
            ),
          ),
          title: Text(
            track.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              fontSize: 13.5,
            ),
          ),
          subtitle: Text(
            track.subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              color: cs.onSurface.withOpacity(0.5),
            ),
          ),
          trailing: onDelete != null
              ? IconButton(
                  tooltip: 'Remove Track',
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 18,
                    color: cs.onSurface.withOpacity(0.45),
                  ),
                  onPressed: onDelete,
                )
              : Icon(
                  Icons.headphones_rounded,
                  size: 16,
                  color: active ? cs.primary : cs.onSurface.withOpacity(0.32),
                ),
        ),
      ),
    );
  }
}
