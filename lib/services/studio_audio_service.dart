import 'dart:async';
import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

class SoundtrackItem {
  final String id;
  final String title;
  final String filePath;
  final bool isBuiltIn;
  final String subtitle;

  const SoundtrackItem({
    required this.id,
    required this.title,
    required this.filePath,
    this.isBuiltIn = false,
    this.subtitle = 'Imported Track',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'filePath': filePath,
        'isBuiltIn': isBuiltIn,
        'subtitle': subtitle,
      };

  factory SoundtrackItem.fromJson(Map<String, dynamic> json) => SoundtrackItem(
        id: json['id'] as String? ?? '',
        title: json['title'] as String? ?? 'Track',
        filePath: json['filePath'] as String? ?? '',
        isBuiltIn: json['isBuiltIn'] == true,
        subtitle: json['subtitle'] as String? ?? 'Imported Track',
      );
}

/// Hardware-decoded offline music player for Writer's Craft with built-in Lo-Fi
/// focus loops, isolated ValueNotifier progress (zero UI rebuild spam!), loop toggle,
/// volume control, and sleep timer.
class StudioAudioService extends ChangeNotifier {
  static const List<SoundtrackItem> builtInTracks = [
    SoundtrackItem(
      id: 'builtin_midnight_rain',
      title: 'Midnight Rain Lo-Fi',
      filePath: 'audio/lofi_midnight_rain.mp3',
      isBuiltIn: true,
      subtitle: 'Built-in · Soft Rain & Jazz Chords',
    ),
    SoundtrackItem(
      id: 'builtin_warm_rhodes',
      title: 'Warm Vinyl Rhodes',
      filePath: 'audio/lofi_warm_rhodes.mp3',
      isBuiltIn: true,
      subtitle: 'Built-in · Analog Electric Keys',
    ),
    SoundtrackItem(
      id: 'builtin_starlight_drift',
      title: 'Starlight Drift',
      filePath: 'audio/lofi_starlight_drift.mp3',
      isBuiltIn: true,
      subtitle: 'Built-in · Deep Ambient Focus Pad',
    ),
  ];

  final AudioPlayer _player = AudioPlayer();
  final AudioPlayer _ambientPlayer = AudioPlayer();
  final AudioPlayer _typewriterPlayer = AudioPlayer();
  final ValueNotifier<Duration> positionNotifier = ValueNotifier<Duration>(Duration.zero);
  String _ambientMode = 'off'; // 'off', 'rain', 'vinyl'
  double _ambientVolume = 0.45;
  bool _typewriterEnabled = false;
  double _typewriterVolume = 0.45;
  DateTime _lastKeystrokeAt = DateTime.fromMillisecondsSinceEpoch(0);

  SoundtrackItem? _currentTrack;
  bool _isPlaying = false;
  bool _loop = true;
  double _volume = 0.65;
  Duration _duration = Duration.zero;
  Timer? _sleepTimer;
  DateTime? _sleepEndsAt;

  SoundtrackItem? get currentTrack => _currentTrack;
  bool get isPlaying => _isPlaying;
  bool get loop => _loop;
  double get volume => _volume;
  Duration get position => positionNotifier.value;
  Duration get duration => _duration;
  String get ambientMode => _ambientMode;
  double get ambientVolume => _ambientVolume;
  bool get typewriterEnabled => _typewriterEnabled;
  double get typewriterVolume => _typewriterVolume;

  int? get sleepMinutesRemaining {
    if (_sleepEndsAt == null) return null;
    final rem = _sleepEndsAt!.difference(DateTime.now()).inMinutes;
    return rem < 0 ? 0 : rem + 1;
  }

  double get progress {
    if (_duration.inMilliseconds <= 0) return 0.0;
    return (positionNotifier.value.inMilliseconds / _duration.inMilliseconds)
        .clamp(0.0, 1.0);
  }

  StudioAudioService() {
    _typewriterPlayer.setPlayerMode(PlayerMode.lowLatency);
    _typewriterPlayer.setReleaseMode(ReleaseMode.stop);
    _player.setReleaseMode(ReleaseMode.loop);
    _player.onDurationChanged.listen((d) {
      if (_duration != d) {
        _duration = d;
        notifyListeners();
      }
    });
    // Update isolated ValueNotifier only — prevents rebuilding the whole player/orb 5x per second!
    _player.onPositionChanged.listen((p) {
      positionNotifier.value = p;
    });
    _player.onPlayerComplete.listen((_) {
      if (!_loop) {
        _isPlaying = false;
        positionNotifier.value = Duration.zero;
        notifyListeners();
      }
    });
  }

  List<SoundtrackItem> combinedQueue(List<SoundtrackItem> userTracks) => [
        ...builtInTracks,
        ...userTracks,
      ];

  Future<void> playTrack(SoundtrackItem track) async {
    if (!track.isBuiltIn && !File(track.filePath).existsSync()) return;
    try {
      await _player.stop();
      await _player.setReleaseMode(_loop ? ReleaseMode.loop : ReleaseMode.stop);
      await _player.setVolume(_volume);
      if (track.isBuiltIn) {
        await _player.play(AssetSource(track.filePath));
      } else {
        await _player.play(DeviceFileSource(track.filePath));
      }
      _currentTrack = track;
      positionNotifier.value = Duration.zero;
      _isPlaying = true;
      notifyListeners();
    } catch (_) {
      _isPlaying = false;
      notifyListeners();
    }
  }

  Future<void> playAdjacent(List<SoundtrackItem> userTracks, int delta) async {
    final queue = combinedQueue(userTracks);
    if (queue.isEmpty) return;
    final idx = _currentTrack == null
        ? 0
        : queue.indexWhere((t) => t.id == _currentTrack!.id);
    final nextIdx = ((idx < 0 ? 0 : idx) + delta) % queue.length;
    final resolved = nextIdx < 0 ? nextIdx + queue.length : nextIdx;
    await playTrack(queue[resolved]);
  }

  Future<void> seek(Duration pos) async {
    try {
      await _player.seek(pos);
      positionNotifier.value = pos;
    } catch (_) {}
  }

  void setSleepTimer(int? minutes) {
    _sleepTimer?.cancel();
    if (minutes == null || minutes <= 0) {
      _sleepEndsAt = null;
      notifyListeners();
      return;
    }
    _sleepEndsAt = DateTime.now().add(Duration(minutes: minutes));
    _sleepTimer = Timer(Duration(minutes: minutes), () {
      _sleepEndsAt = null;
      if (_isPlaying) {
        togglePlayPause();
      } else {
        notifyListeners();
      }
    });
    notifyListeners();
  }

  Future<void> togglePlayPause() async {
    if (_currentTrack == null) return;
    try {
      if (_isPlaying) {
        await _player.pause();
        _isPlaying = false;
      } else {
        await _player.resume();
        _isPlaying = true;
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<void> stop() async {
    _sleepTimer?.cancel();
    _sleepEndsAt = null;
    try {
      await _player.stop();
    } catch (_) {}
    _isPlaying = false;
    _currentTrack = null;
    positionNotifier.value = Duration.zero;
    _duration = Duration.zero;
    notifyListeners();
  }

  Future<void> setVolume(double v) async {
    _volume = v.clamp(0.0, 1.0);
    try {
      await _player.setVolume(_volume);
    } catch (_) {}
    notifyListeners();
  }

  Future<void> toggleLoop() async {
    _loop = !_loop;
    try {
      await _player.setReleaseMode(_loop ? ReleaseMode.loop : ReleaseMode.stop);
    } catch (_) {}
    notifyListeners();
  }

  Future<void> setAmbientMode(String mode) async {
    _ambientMode = mode;
    try {
      await _ambientPlayer.stop();
      if (mode == 'rain' || mode == 'vinyl') {
        await _ambientPlayer.setReleaseMode(ReleaseMode.loop);
        await _ambientPlayer.setVolume(_ambientVolume);
        await _ambientPlayer.play(
          AssetSource(mode == 'rain' ? 'audio/ambient_rain.mp3' : 'audio/ambient_vinyl.mp3'),
        );
      }
    } catch (_) {}
    notifyListeners();
  }

  void setTypewriterEnabled(bool enabled) {
    _typewriterEnabled = enabled;
    notifyListeners();
  }

  void setTypewriterVolume(double v) {
    _typewriterVolume = v.clamp(0.0, 1.0);
    notifyListeners();
  }

  Future<void> playTypewriterClick() async {
    if (!_typewriterEnabled) return;
    final now = DateTime.now();
    if (now.difference(_lastKeystrokeAt).inMilliseconds < 42) return;
    _lastKeystrokeAt = now;
    try {
      await _typewriterPlayer.stop();
      await _typewriterPlayer.setVolume(_typewriterVolume);
      await _typewriterPlayer.play(AssetSource('audio/typewriter_click.wav'));
    } catch (_) {}
  }

  Future<void> setAmbientVolume(double v) async {
    _ambientVolume = v.clamp(0.0, 1.0);
    try {
      await _ambientPlayer.setVolume(_ambientVolume);
    } catch (_) {}
    notifyListeners();
  }

  @override
  void dispose() {
    _sleepTimer?.cancel();
    positionNotifier.dispose();
    _player.dispose();
    _ambientPlayer.dispose();
    _typewriterPlayer.dispose();
    super.dispose();
  }
}
