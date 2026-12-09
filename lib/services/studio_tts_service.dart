import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import '../models/novel_models.dart';
import 'craft_ai_service.dart';

enum TtsEmotion {
  neutral('Neutral', 1.0, 0.47, 0xFF94A3B8),
  warm('Warm', 1.04, 0.45, 0xFFF59E0B),
  tense('Tense', 1.08, 0.52, 0xFFEF4444),
  sad('Melancholic', 0.86, 0.39, 0xFF60A5FA),
  excited('Excited', 1.15, 0.54, 0xFF10B981),
  whisper('Whisper', 0.90, 0.37, 0xFFA78BFA),
  angry('Fierce', 0.95, 0.54, 0xFFF43F5E),
  mysterious('Mysterious', 0.92, 0.41, 0xFF38BDF8);

  final String label;
  final double pitch;
  final double rate;
  final int colorHex;

  const TtsEmotion(this.label, this.pitch, this.rate, this.colorHex);

  static TtsEmotion fromTag(String raw) {
    final t = raw.trim().toLowerCase();
    if (t.contains('warm') || t.contains('gentle') || t.contains('tender') || t.contains('love')) {
      return TtsEmotion.warm;
    }
    if (t.contains('tense') || t.contains('urgent') || t.contains('fear') || t.contains('anxious')) {
      return TtsEmotion.tense;
    }
    if (t.contains('sad') || t.contains('sorrow') || t.contains('melanchol') || t.contains('grief') || t.contains('cry')) {
      return TtsEmotion.sad;
    }
    if (t.contains('excit') || t.contains('joy') || t.contains('happy') || t.contains('triumph')) {
      return TtsEmotion.excited;
    }
    if (t.contains('whisper') || t.contains('soft') || t.contains('quiet') || t.contains('secret')) {
      return TtsEmotion.whisper;
    }
    if (t.contains('angry') || t.contains('fierce') || t.contains('shout') || t.contains('rage')) {
      return TtsEmotion.angry;
    }
    if (t.contains('myster') || t.contains('eerie') || t.contains('dark') || t.contains('ominous')) {
      return TtsEmotion.mysterious;
    }
    return TtsEmotion.neutral;
  }
}

class TtsVoiceSegment {
  final String speaker;
  final TtsEmotion emotion;
  final String text;

  const TtsVoiceSegment({
    required this.speaker,
    required this.emotion,
    required this.text,
  });
}

class DeviceVoiceOption {
  final String name;
  final String locale;
  final String label;

  const DeviceVoiceOption({
    required this.name,
    required this.locale,
    required this.label,
  });
}

class TtsPlaybackState {
  final bool isPlaying;
  final bool isPreparing;
  final bool aiMultiVoiceEnabled;
  final int currentIndex;
  final int totalSegments;
  final String currentSpeaker;
  final TtsEmotion currentEmotion;
  final String currentSnippet;
  final String? statusMessage;

  const TtsPlaybackState({
    this.isPlaying = false,
    this.isPreparing = false,
    this.aiMultiVoiceEnabled = true,
    this.currentIndex = 0,
    this.totalSegments = 0,
    this.currentSpeaker = 'Narrator',
    this.currentEmotion = TtsEmotion.neutral,
    this.currentSnippet = '',
    this.statusMessage,
  });
}

/// Expressive multi-voice & emotion TTS engine for Writer's Craft.
/// Uses Craft AI (when an API key is set) to cast characters and tag emotions,
/// and falls back seamlessly to an offline dialogue + punctuation prosody parser.
class StudioTtsService {
  final FlutterTts _tts = FlutterTts();
  final ValueNotifier<TtsPlaybackState> stateNotifier =
      ValueNotifier<TtsPlaybackState>(const TtsPlaybackState());

  List<DeviceVoiceOption> _voices = [];
  List<TtsVoiceSegment> _queue = [];
  final Map<String, int> _speakerVoiceIndex = {};
  int _sessionToken = 0;
  double _baseRateOffset = 0.0;
  String? _pinnedNarratorVoice;
  Completer<void>? _utteranceCompleter;

  List<DeviceVoiceOption> get availableVoices => _voices;
  String? get pinnedNarratorVoice => _pinnedNarratorVoice;
  double get baseRateOffset => _baseRateOffset;

  StudioTtsService() {
    _tts.setCompletionHandler(() {
      _utteranceCompleter?.complete();
      _utteranceCompleter = null;
    });
    _tts.setCancelHandler(() {
      _utteranceCompleter?.complete();
      _utteranceCompleter = null;
    });
    _tts.setErrorHandler((_) {
      _utteranceCompleter?.complete();
      _utteranceCompleter = null;
    });
  }

  Future<void> loadVoices() async {
    if (_voices.isNotEmpty) return;
    try {
      final raw = await _tts.getVoices;
      if (raw is! List) return;
      final parsed = <DeviceVoiceOption>[];
      final seen = <String>{};
      for (final item in raw) {
        if (item is! Map) continue;
        final name = (item['name'] ?? '').toString().trim();
        final locale = (item['locale'] ?? '').toString().trim();
        if (name.isEmpty || seen.contains(name)) continue;
        // Prefer local/network English & regional voices without bloat
        if (locale.toLowerCase().startsWith('en') ||
            locale.toLowerCase().startsWith('hi') ||
            parsed.length < 12) {
          seen.add(name);
          final shortName = name
              .replaceAll(RegExp(r'^en-[a-z]{2}-x-', caseSensitive: false), '')
              .replaceAll('-local', '')
              .replaceAll('-network', ' ★');
          parsed.add(DeviceVoiceOption(
            name: name,
            locale: locale,
            label: '$shortName ($locale)',
          ));
        }
        if (parsed.length >= 24) break;
      }
      _voices = parsed;
    } catch (_) {}
  }

  void setPinnedNarratorVoice(String? voiceName) {
    _pinnedNarratorVoice = voiceName;
  }

  void setBaseRateOffset(double offset) {
    _baseRateOffset = offset.clamp(-0.15, 0.15);
  }

  Future<void> stop() async {
    _sessionToken++;
    _utteranceCompleter?.complete();
    _utteranceCompleter = null;
    try {
      await _tts.stop();
    } catch (_) {}
    stateNotifier.value = TtsPlaybackState(
      isPlaying: false,
      isPreparing: false,
      aiMultiVoiceEnabled: stateNotifier.value.aiMultiVoiceEnabled,
    );
  }

  Future<void> skipToNext() async {
    if (!stateNotifier.value.isPlaying) return;
    _utteranceCompleter?.complete();
    _utteranceCompleter = null;
    try {
      await _tts.stop();
    } catch (_) {}
  }

  Future<void> playPassage({
    required String text,
    required String apiKey,
    required NovelProject novel,
    required StoryNode node,
    String preferredModel = '',
    bool expressiveMultiVoice = true,
  }) async {
    final cleaned = text.replaceAll(inlineImageTokenRegex, '').trim();
    if (cleaned.isEmpty) return;

    await stop();
    final token = ++_sessionToken;
    await loadVoices();

    if (!expressiveMultiVoice) {
      _queue = [
        TtsVoiceSegment(
          speaker: 'Narrator',
          emotion: TtsEmotion.neutral,
          text: cleaned,
        ),
      ];
      _assignVoices(_queue);
      await _runQueue(token, aiMultiVoice: false);
      return;
    }

    stateNotifier.value = TtsPlaybackState(
      isPlaying: false,
      isPreparing: true,
      aiMultiVoiceEnabled: true,
      currentSpeaker: 'Craft AI Director',
      currentEmotion: TtsEmotion.warm,
      statusMessage: apiKey.trim().isNotEmpty
          ? 'Craft AI is casting character voices & emotions...'
          : 'Analyzing dialogue & emotional pacing...',
    );

    List<TtsVoiceSegment> segments = [];
    if (apiKey.trim().isNotEmpty) {
      try {
        segments = await CraftAiService.directVoiceDrama(
          apiKey: apiKey,
          novel: novel,
          node: node,
          passage: cleaned,
          preferredModel: preferredModel,
        );
      } catch (_) {}
    }

    if (token != _sessionToken) return;
    if (segments.isEmpty) {
      segments = parseOfflineExpressive(cleaned);
    }

    _queue = segments;
    _assignVoices(_queue);
    await _runQueue(token, aiMultiVoice: true);
  }

  void _assignVoices(List<TtsVoiceSegment> segments) {
    _speakerVoiceIndex.clear();
    int nextIdx = 0;
    for (final seg in segments) {
      final key = seg.speaker.trim().toLowerCase();
      if (!_speakerVoiceIndex.containsKey(key)) {
        _speakerVoiceIndex[key] = nextIdx++;
      }
    }
  }

  Future<void> _runQueue(int token, {required bool aiMultiVoice}) async {
    for (int i = 0; i < _queue.length; i++) {
      if (token != _sessionToken) return;
      final seg = _queue[i];
      if (seg.text.trim().isEmpty) continue;

      final speakerIdx = _speakerVoiceIndex[seg.speaker.trim().toLowerCase()] ?? 0;
      // Distinct pitch offset per character even if device only has 1 voice
      final speakerPitchDelta = speakerIdx == 0
          ? 0.0
          : (speakerIdx.isOdd ? 0.08 : -0.09);
      final targetPitch = (seg.emotion.pitch + speakerPitchDelta).clamp(0.65, 1.45);
      final targetRate = (seg.emotion.rate + _baseRateOffset).clamp(0.28, 0.72);
      final targetVolume = seg.emotion == TtsEmotion.whisper ? 0.72 : 1.0;

      // Pick distinct device voice if available
      if (_voices.isNotEmpty) {
        DeviceVoiceOption? chosen;
        if (speakerIdx == 0 && _pinnedNarratorVoice != null) {
          chosen = _voices.cast<DeviceVoiceOption?>().firstWhere(
                (v) => v?.name == _pinnedNarratorVoice,
                orElse: () => _voices.first,
              );
        } else {
          chosen = _voices[speakerIdx % _voices.length];
        }
        if (chosen != null) {
          try {
            await _tts.setVoice({'name': chosen.name, 'locale': chosen.locale});
          } catch (_) {}
        }
      }

      try {
        await _tts.setPitch(targetPitch);
        await _tts.setSpeechRate(targetRate);
        await _tts.setVolume(targetVolume);
      } catch (_) {}

      stateNotifier.value = TtsPlaybackState(
        isPlaying: true,
        isPreparing: false,
        aiMultiVoiceEnabled: aiMultiVoice,
        currentIndex: i + 1,
        totalSegments: _queue.length,
        currentSpeaker: seg.speaker,
        currentEmotion: seg.emotion,
        currentSnippet: seg.text,
      );

      final completer = Completer<void>();
      _utteranceCompleter = completer;
      try {
        await _tts.speak(seg.text);
        await completer.future.timeout(
          Duration(seconds: (seg.text.length ~/ 6).clamp(8, 90)),
          onTimeout: () {},
        );
      } catch (_) {}

      if (token != _sessionToken) return;
      // Natural dramatic pause between emotional beats
      final pauseMs = seg.emotion == TtsEmotion.sad || seg.emotion == TtsEmotion.whisper
          ? 340
          : seg.emotion == TtsEmotion.tense
              ? 140
              : 220;
      await Future.delayed(Duration(milliseconds: pauseMs));
    }

    if (token == _sessionToken) {
      stateNotifier.value = TtsPlaybackState(
        isPlaying: false,
        isPreparing: false,
        aiMultiVoiceEnabled: aiMultiVoice,
      );
    }
  }

  /// Smart offline parser that separates narration from quoted dialogue and
  /// infers emotional prosody from punctuation & narrative cues.
  static List<TtsVoiceSegment> parseOfflineExpressive(String text) {
    final segments = <TtsVoiceSegment>[];
    final paragraphs = text
        .split(RegExp(r'\n+'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty);

    final quoteRegex = RegExp(r'("[^"\n]+"|“[^”\n]+”)');
    int dialogueSpeakerCounter = 0;

    for (final para in paragraphs) {
      int lastEnd = 0;
      final matches = quoteRegex.allMatches(para).toList();
      if (matches.isEmpty) {
        segments.add(TtsVoiceSegment(
          speaker: 'Narrator',
          emotion: _inferEmotion(para, isDialogue: false),
          text: para,
        ));
        continue;
      }

      for (final m in matches) {
        if (m.start > lastEnd) {
          final narr = para.substring(lastEnd, m.start).trim();
          if (narr.isNotEmpty) {
            segments.add(TtsVoiceSegment(
              speaker: 'Narrator',
              emotion: _inferEmotion(narr, isDialogue: false),
              text: narr,
            ));
          }
        }
        final spoken = m.group(0)!.replaceAll(RegExp(r'^["“]|["”]$'), '').trim();
        if (spoken.isNotEmpty) {
          dialogueSpeakerCounter++;
          final speaker = dialogueSpeakerCounter.isOdd ? 'Voice A' : 'Voice B';
          segments.add(TtsVoiceSegment(
            speaker: speaker,
            emotion: _inferEmotion(spoken, isDialogue: true),
            text: spoken,
          ));
        }
        lastEnd = m.end;
      }

      if (lastEnd < para.length) {
        final tail = para.substring(lastEnd).trim();
        if (tail.isNotEmpty) {
          segments.add(TtsVoiceSegment(
            speaker: 'Narrator',
            emotion: _inferEmotion(tail, isDialogue: false),
            text: tail,
          ));
        }
      }
    }
    return segments;
  }

  static TtsEmotion _inferEmotion(String s, {required bool isDialogue}) {
    final low = s.toLowerCase();
    if (low.contains('whisper') || low.contains('murmur') || s.contains('...')) {
      return TtsEmotion.whisper;
    }
    if (low.contains('shout') || low.contains('scream') || low.contains('yell') || low.contains('roar')) {
      return TtsEmotion.angry;
    }
    if (low.contains('cry') || low.contains('tear') || low.contains('sob') || low.contains('grief') || low.contains('alone')) {
      return TtsEmotion.sad;
    }
    if (low.contains('heart') || low.contains('blood') || low.contains('blade') || low.contains('run') || low.contains('sudden')) {
      return TtsEmotion.tense;
    }
    if (s.contains('!')) {
      return isDialogue ? TtsEmotion.excited : TtsEmotion.tense;
    }
    if (low.contains('smile') || low.contains('laugh') || low.contains('warm') || low.contains('gentle')) {
      return TtsEmotion.warm;
    }
    if (low.contains('shadow') || low.contains('dark') || low.contains('secret') || low.contains('night')) {
      return TtsEmotion.mysterious;
    }
    return isDialogue ? TtsEmotion.warm : TtsEmotion.neutral;
  }

  void dispose() {
    _sessionToken++;
    _utteranceCompleter?.complete();
    _tts.stop();
    stateNotifier.dispose();
  }
}
