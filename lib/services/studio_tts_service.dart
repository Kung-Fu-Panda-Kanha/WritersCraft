import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:path_provider/path_provider.dart';
import '../models/novel_models.dart';
import 'craft_ai_service.dart';

/// Human-calibrated audiobook prosody presets (realistic pitch & breath pacing,
/// avoiding robotic or cartoonish swings).
enum TtsEmotion {
  // Core & Warmth
  neutral('Calm', 0.99, 0.47, 1.0, 240, 0xFF94A3B8),
  warm('Warm', 1.02, 0.45, 1.0, 260, 0xFFF59E0B),
  tender('Tender', 1.01, 0.42, 0.92, 310, 0xFFF472B6),
  affectionate('Affectionate', 1.03, 0.44, 0.96, 280, 0xFFFB7185),
  nostalgic('Nostalgic', 0.96, 0.42, 0.94, 330, 0xFFD97706),
  hopeful('Hopeful', 1.05, 0.47, 1.0, 240, 0xFF34D399),
  relieved('Relieved', 0.98, 0.44, 0.95, 300, 0xFF2DD4BF),

  // Joy & Energy
  joyful('Joyful', 1.07, 0.50, 1.0, 210, 0xFFFBBF24),
  excited('Excited', 1.10, 0.53, 1.0, 170, 0xFF10B981),
  amused('Amused', 1.06, 0.49, 1.0, 210, 0xFFA3E635),
  proud('Proud', 1.03, 0.46, 1.0, 260, 0xFFEAB308),
  awed('Awed', 1.01, 0.41, 0.93, 340, 0xFF38BDF8),

  // Suspense & Fear
  tense('Tense', 1.04, 0.51, 1.0, 155, 0xFFEF4444),
  anxious('Anxious', 1.06, 0.52, 0.96, 150, 0xFFF97316),
  fearful('Fearful', 1.07, 0.51, 0.90, 175, 0xFFFB923C),
  panicked('Panicked', 1.12, 0.56, 1.0, 120, 0xFFDC2626),
  mysterious('Mysterious', 0.94, 0.41, 0.92, 330, 0xFF38BDF8),
  whisper('Whispered', 0.95, 0.39, 0.78, 350, 0xFFA78BFA),

  // Sorrow & Vulnerability
  sad('Melancholic', 0.93, 0.41, 0.92, 360, 0xFF60A5FA),
  grieving('Grieving', 0.89, 0.37, 0.86, 420, 0xFF3B82F6),
  lonely('Lonely', 0.92, 0.40, 0.88, 370, 0xFF818CF8),
  vulnerable('Vulnerable', 0.97, 0.41, 0.85, 340, 0xFFC084FC),
  ashamed('Regretful', 0.91, 0.40, 0.86, 350, 0xFF94A3B8),

  // Conflict, Edge & Nuance
  angry('Fierce', 0.96, 0.52, 1.0, 165, 0xFFF43F5E),
  furious('Furious', 0.94, 0.55, 1.0, 135, 0xFFE11D48),
  sarcastic('Sarcastic', 0.97, 0.46, 0.98, 250, 0xFFE879F9),
  disgusted('Contemptuous', 0.91, 0.44, 0.96, 260, 0xFF84CC16),
  determined('Determined', 0.98, 0.49, 1.0, 210, 0xFFF59E0B),
  urgent('Urgent', 1.07, 0.55, 1.0, 130, 0xFFEF4444),
  confused('Hesitant', 1.03, 0.44, 0.94, 290, 0xFFCBD5E1);

  final String label;
  final double pitch;
  final double rate;
  final double volume;
  final int pauseMs;
  final int colorHex;

  const TtsEmotion(
    this.label,
    this.pitch,
    this.rate,
    this.volume,
    this.pauseMs,
    this.colorHex,
  );

  String get studioStyle {
    switch (this) {
      case TtsEmotion.neutral:
        return 'calm, natural, steady audiobook delivery';
      case TtsEmotion.warm:
        return 'warm, inviting, gentle storytelling voice';
      case TtsEmotion.tender:
        return 'soft, tender, deeply caring tone';
      case TtsEmotion.affectionate:
        return 'affectionate, fond, smiling warmth';
      case TtsEmotion.nostalgic:
        return 'wistful, reflective, bittersweet nostalgia';
      case TtsEmotion.hopeful:
        return 'bright, uplifting, quietly hopeful tone';
      case TtsEmotion.relieved:
        return 'exhaling with genuine relief, peaceful and relaxed';
      case TtsEmotion.joyful:
        return 'joyful, radiant, lightly smiling energy';
      case TtsEmotion.excited:
        return 'lively, enthusiastic, thrilled pacing';
      case TtsEmotion.amused:
        return 'playfully amused, warm subtle chuckle in the voice';
      case TtsEmotion.proud:
        return 'confident, dignified, quietly triumphant';
      case TtsEmotion.awed:
        return 'hushed wonder, breathless awe and reverence';
      case TtsEmotion.tense:
        return 'taut, suspenseful, guarded and alert';
      case TtsEmotion.anxious:
        return 'uneasy, nervous, slightly quickened breath';
      case TtsEmotion.fearful:
        return 'trembling, frightened, fragile apprehension';
      case TtsEmotion.panicked:
        return 'urgent, frantic, breathless panic';
      case TtsEmotion.mysterious:
        return 'low, atmospheric, shadowy and intriguing';
      case TtsEmotion.whisper:
        return 'soft, intimate, hushed whisper';
      case TtsEmotion.sad:
        return 'melancholic, quiet ache, gentle sorrow';
      case TtsEmotion.grieving:
        return 'deeply grieving, slow, heavy heartbreak';
      case TtsEmotion.lonely:
        return 'hollow, quiet, distant loneliness';
      case TtsEmotion.vulnerable:
        return 'exposed, fragile, hesitant sincerity';
      case TtsEmotion.ashamed:
        return 'quietly regretful, remorseful, lowered gaze';
      case TtsEmotion.angry:
        return 'sharp, fierce, controlled anger';
      case TtsEmotion.furious:
        return 'intense, blazing, high-stakes fury';
      case TtsEmotion.sarcastic:
        return 'dry, sharp, subtly ironic sarcasm';
      case TtsEmotion.disgusted:
        return 'cold, clipped, unmistakable contempt';
      case TtsEmotion.determined:
        return 'resolute, firm, unwavering determination';
      case TtsEmotion.urgent:
        return 'pressed for time, crisp, urgent momentum';
      case TtsEmotion.confused:
        return 'hesitant, questioning, genuinely puzzled';
    }
  }

  static TtsEmotion fromTag(String raw) {
    final t = raw.trim().toLowerCase();
    if (t.contains('grief') || t.contains('griev') || t.contains('heartbrok') || t.contains('devastat') || t.contains('mourning')) return TtsEmotion.grieving;
    if (t.contains('lonely') || t.contains('isolat') || t.contains('hollow')) return TtsEmotion.lonely;
    if (t.contains('vulnerab') || t.contains('fragil') || t.contains('plead')) return TtsEmotion.vulnerable;
    if (t.contains('asham') || t.contains('guilt') || t.contains('regret') || t.contains('remors')) return TtsEmotion.ashamed;
    if (t.contains('sad') || t.contains('sorrow') || t.contains('melanchol') || t.contains('cry') || t.contains('tear')) return TtsEmotion.sad;
    if (t.contains('panic') || t.contains('frantic') || t.contains('terror')) return TtsEmotion.panicked;
    if (t.contains('fear') || t.contains('scared') || t.contains('afraid') || t.contains('dread') || t.contains('horrif')) return TtsEmotion.fearful;
    if (t.contains('anxi') || t.contains('nerv') || t.contains('worri') || t.contains('uneas')) return TtsEmotion.anxious;
    if (t.contains('urgent') || t.contains('hurry') || t.contains('breathless')) return TtsEmotion.urgent;
    if (t.contains('tense') || t.contains('suspens') || t.contains('edge')) return TtsEmotion.tense;
    if (t.contains('furious') || t.contains('rage') || t.contains('wrath') || t.contains('livid')) return TtsEmotion.furious;
    if (t.contains('angry') || t.contains('fierce') || t.contains('shout') || t.contains('bitter') || t.contains('hostil')) return TtsEmotion.angry;
    if (t.contains('sarcas') || t.contains('ironic') || t.contains('dry') || t.contains('smug') || t.contains('mock')) return TtsEmotion.sarcastic;
    if (t.contains('disgust') || t.contains('contempt') || t.contains('scorn') || t.contains('cold')) return TtsEmotion.disgusted;
    if (t.contains('determin') || t.contains('resolut') || t.contains('defian') || t.contains('command') || t.contains('firm')) return TtsEmotion.determined;
    if (t.contains('confus') || t.contains('hesit') || t.contains('uncertain') || t.contains('bewilder')) return TtsEmotion.confused;
    if (t.contains('whisper') || t.contains('soft') || t.contains('quiet') || t.contains('hush') || t.contains('secret')) return TtsEmotion.whisper;
    if (t.contains('myster') || t.contains('eerie') || t.contains('ominous') || t.contains('dark') || t.contains('haunt')) return TtsEmotion.mysterious;
    if (t.contains('awe') || t.contains('wonder') || t.contains('reveren') || t.contains('amaze')) return TtsEmotion.awed;
    if (t.contains('proud') || t.contains('triumph') || t.contains('victor')) return TtsEmotion.proud;
    if (t.contains('amus') || t.contains('playful') || t.contains('teas') || t.contains('chuckle') || t.contains('witty')) return TtsEmotion.amused;
    if (t.contains('excit') || t.contains('thrill') || t.contains('ecstat')) return TtsEmotion.excited;
    if (t.contains('joy') || t.contains('happy') || t.contains('cheer') || t.contains('delight')) return TtsEmotion.joyful;
    if (t.contains('hopeful') || t.contains('optimis') || t.contains('bright')) return TtsEmotion.hopeful;
    if (t.contains('reliev') || t.contains('exhal') || t.contains('peace')) return TtsEmotion.relieved;
    if (t.contains('nostalg') || t.contains('wistful') || t.contains('yearn') || t.contains('bittersweet')) return TtsEmotion.nostalgic;
    if (t.contains('affect') || t.contains('love') || t.contains('ador') || t.contains('fond')) return TtsEmotion.affectionate;
    if (t.contains('tender') || t.contains('gentle') || t.contains('comfort') || t.contains('sooth')) return TtsEmotion.tender;
    if (t.contains('warm') || t.contains('kind') || t.contains('cozy')) return TtsEmotion.warm;
    return TtsEmotion.neutral;
  }
}

enum CharacterGender {
  female('Female'),
  male('Male'),
  neutral('Neutral');

  final String label;
  const CharacterGender(this.label);

  static CharacterGender fromTag(String raw) {
    final t = raw.trim().toLowerCase();
    if (t.contains('fem') || t == 'f' || t.contains('woman') || t.contains('girl')) {
      return CharacterGender.female;
    }
    if (t.contains('male') || t == 'm' || t.contains('man') || t.contains('boy')) {
      return CharacterGender.male;
    }
    return CharacterGender.neutral;
  }
}

enum CharacterAgeGroup {
  child('Child'),
  young('Young'),
  adult('Adult'),
  elder('Elder');

  final String label;
  const CharacterAgeGroup(this.label);

  static CharacterAgeGroup fromTag(String raw) {
    final t = raw.trim().toLowerCase();
    if (t.contains('child') || t.contains('kid') || t.contains('boy') || t.contains('girl')) {
      return CharacterAgeGroup.child;
    }
    if (t.contains('young') || t.contains('teen') || t.contains('youth')) {
      return CharacterAgeGroup.young;
    }
    if (t.contains('elder') || t.contains('old') || t.contains('senior') || t.contains('aged')) {
      return CharacterAgeGroup.elder;
    }
    return CharacterAgeGroup.adult;
  }
}

class CharacterVoiceProfile {
  final String speaker;
  final CharacterGender gender;
  final CharacterAgeGroup ageGroup;
  final DeviceVoiceOption? voice;
  final String studioVoiceName;
  final double basePitch;
  final double rateDelta;

  const CharacterVoiceProfile({
    required this.speaker,
    required this.gender,
    required this.ageGroup,
    required this.voice,
    this.studioVoiceName = 'Charon',
    required this.basePitch,
    required this.rateDelta,
  });

  String get badgeLabel =>
      speaker.toLowerCase() == 'narrator'
          ? 'Constant Narrator'
          : '${ageGroup.label} ${gender == CharacterGender.neutral ? "Voice" : gender.label}';
}

class TtsVoiceSegment {
  final String speaker;
  final TtsEmotion emotion;
  final String text;
  final CharacterGender gender;
  final CharacterAgeGroup ageGroup;

  const TtsVoiceSegment({
    required this.speaker,
    required this.emotion,
    required this.text,
    this.gender = CharacterGender.neutral,
    this.ageGroup = CharacterAgeGroup.adult,
  });
}

class DeviceVoiceOption {
  final String name;
  final String locale;
  final String label;
  final bool isNeuralHd;
  final bool isFemaleLike;

  const DeviceVoiceOption({
    required this.name,
    required this.locale,
    required this.label,
    this.isNeuralHd = false,
    this.isFemaleLike = false,
  });
}

class TtsPlaybackState {
  final bool isPlaying;
  final bool isPreparing;
  final bool aiMultiVoiceEnabled;
  final bool isLiveContextMode;
  final bool isAnalyzingNext;
  final bool isStudioNeuralVoice;
  final int currentIndex;
  final int totalSegments;
  final String currentSpeaker;
  final String currentVoiceBadge;
  final TtsEmotion currentEmotion;
  final String currentSnippet;
  final String? statusMessage;

  const TtsPlaybackState({
    this.isPlaying = false,
    this.isPreparing = false,
    this.aiMultiVoiceEnabled = true,
    this.isLiveContextMode = false,
    this.isAnalyzingNext = false,
    this.isStudioNeuralVoice = false,
    this.currentIndex = 0,
    this.totalSegments = 0,
    this.currentSpeaker = 'Narrator',
    this.currentVoiceBadge = 'Constant Narrator',
    this.currentEmotion = TtsEmotion.neutral,
    this.currentSnippet = '',
    this.statusMessage,
  });
}

/// Expressive Studio Neural Voice Engine & Offline Book Narrator for Writer's Craft.
/// Uses Google's Gemini 3.8 Studio Neural TTS voices (Charon, Leda, Aoede, Puck, Orus,
/// Kore, Zephyr, Fenrir) with lookahead audio prefetching whenever a Gemini API key is
/// configured, and automatically falls back to HD on-device flutter_tts when offline.
class StudioTtsService {
  static const String _studioTtsModel = 'gemini-3.8-flash-lite-tts';
  static const String _fallbackTtsModel = 'gemini-2.5-flash-preview-tts';
  static const String _shioriStudioVoice = 'Leda';
  static const String _narratorStudioVoice = 'Charon';

  final FlutterTts _tts = FlutterTts();
  final AudioPlayer _studioPlayer = AudioPlayer();
  final ValueNotifier<TtsPlaybackState> stateNotifier =
      ValueNotifier<TtsPlaybackState>(const TtsPlaybackState());
  final ValueNotifier<bool> shioriSpeakingNotifier = ValueNotifier<bool>(false);

  List<DeviceVoiceOption> _voices = [];
  List<TtsVoiceSegment> _queue = [];
  final Map<String, int> _speakerVoiceIndex = {};
  final Map<String, CharacterVoiceProfile> _characterProfiles = {};
  final List<String> _tempAudioFiles = [];
  Map<String, CharacterVoiceProfile> get activeCast =>
      Map.unmodifiable(_characterProfiles);
  int _sessionToken = 0;
  int _tempFileCounter = 0;
  double _baseRateOffset = 0.0;
  String? _pinnedNarratorVoice;
  String? _preferredLanguage;
  String? _activeBookId;
  Completer<void>? _utteranceCompleter;
  Completer<void>? _studioCompleter;
  StreamSubscription<void>? _studioCompleteSub;

  List<DeviceVoiceOption> get availableVoices => _voices;
  String? get pinnedNarratorVoice => _pinnedNarratorVoice;
  double get baseRateOffset => _baseRateOffset;

  void _completeUtterance() {
    final c = _utteranceCompleter;
    _utteranceCompleter = null;
    if (c != null && !c.isCompleted) {
      c.complete();
    }
  }

  void _completeStudioPlayback() {
    final c = _studioCompleter;
    _studioCompleter = null;
    if (c != null && !c.isCompleted) {
      c.complete();
    }
  }

  StudioTtsService() {
    _tts.setCompletionHandler(_completeUtterance);
    _tts.setCancelHandler(_completeUtterance);
    _tts.setErrorHandler((_) => _completeUtterance());
    _studioCompleteSub = _studioPlayer.onPlayerComplete.listen((_) {
      _completeStudioPlayback();
    });
  }

  // ---------------------------------------------------------------------------
  // Gemini 3.8 Studio Neural Voice Engine (matches preview voices 1:1)
  // ---------------------------------------------------------------------------

  static String _pickStudioVoiceForCharacter({
    required CharacterGender gender,
    required CharacterAgeGroup ageGroup,
    required int castIndex,
  }) {
    if (ageGroup == CharacterAgeGroup.child) {
      const pool = ['Leda', 'Zephyr'];
      return pool[castIndex % pool.length];
    }
    if (gender == CharacterGender.female) {
      if (ageGroup == CharacterAgeGroup.young) {
        const pool = ['Aoede', 'Zephyr', 'Leda'];
        return pool[castIndex % pool.length];
      }
      const pool = ['Kore', 'Aoede'];
      return pool[castIndex % pool.length];
    }
    if (gender == CharacterGender.male) {
      if (ageGroup == CharacterAgeGroup.elder) {
        const pool = ['Orus', 'Charon'];
        return pool[castIndex % pool.length];
      }
      if (ageGroup == CharacterAgeGroup.young) {
        const pool = ['Puck', 'Fenrir'];
        return pool[castIndex % pool.length];
      }
      const pool = ['Fenrir', 'Puck', 'Orus'];
      return pool[castIndex % pool.length];
    }
    const neutralPool = ['Zephyr', 'Puck', 'Aoede', 'Kore'];
    return neutralPool[castIndex % neutralPool.length];
  }

  static String _shioriStyleForMood(String moodTag) {
    final m = moodTag.toLowerCase();
    if (m.contains('excited') || m.contains('surprised') || m.contains('inspired')) {
      return 'bright, lively, sparkling young anime companion voice, genuinely excited';
    }
    if (m.contains('happy') || m.contains('playful') || m.contains('amused') || m.contains('joy')) {
      return 'warm, cheerful, lightly playful young anime girl voice';
    }
    if (m.contains('teas') || m.contains('sarcas') || m.contains('witty')) {
      return 'witty, gently teasing, smiling young female companion voice';
    }
    if (m.contains('candid') || m.contains('honest') || m.contains('skeptic') || m.contains('analy')) {
      return 'clear, candid, thoughtful literary editor voice—warm yet direct and honest';
    }
    if (m.contains('proud') || m.contains('determin') || m.contains('fierce')) {
      return 'encouraging, confident, spirited young female voice';
    }
    if (m.contains('shy') || m.contains('fluster') || m.contains('bashful')) {
      return 'soft, gently flustered, shy anime girl tone';
    }
    if (m.contains('empath') || m.contains('comfort') || m.contains('tender') || m.contains('warm') || m.contains('reliev')) {
      return 'gentle, soothing, heartfelt young female voice';
    }
    if (m.contains('melanchol') || m.contains('sad') || m.contains('nostalg') || m.contains('concern')) {
      return 'soft, reflective, quietly empathetic young female voice';
    }
    if (m.contains('awe') || m.contains('wonder') || m.contains('whisper')) {
      return 'hushed, enchanted, softly amazed young female voice';
    }
    return 'warm, expressive, natural young anime companion voice';
  }

  static Uint8List _wrapPcm24kMonoToWav(Uint8List pcmBytes) {
    // If the bytes already contain a valid RIFF/WAVE header, return as-is.
    if (pcmBytes.length >= 12 &&
        pcmBytes[0] == 0x52 && // R
        pcmBytes[1] == 0x49 && // I
        pcmBytes[2] == 0x46 && // F
        pcmBytes[3] == 0x46) {
      return pcmBytes;
    }
    const sampleRate = 24000;
    const channels = 1;
    const bitsPerSample = 16;
    final byteRate = sampleRate * channels * (bitsPerSample ~/ 8);
    final blockAlign = channels * (bitsPerSample ~/ 8);
    final dataSize = pcmBytes.length;
    final fileSize = 36 + dataSize;

    final header = ByteData(44);
    // 'RIFF'
    header.setUint8(0, 0x52);
    header.setUint8(1, 0x49);
    header.setUint8(2, 0x46);
    header.setUint8(3, 0x46);
    header.setUint32(4, fileSize, Endian.little);
    // 'WAVE'
    header.setUint8(8, 0x57);
    header.setUint8(9, 0x41);
    header.setUint8(10, 0x56);
    header.setUint8(11, 0x45);
    // 'fmt '
    header.setUint8(12, 0x66);
    header.setUint8(13, 0x6D);
    header.setUint8(14, 0x74);
    header.setUint8(15, 0x20);
    header.setUint32(16, 16, Endian.little);
    header.setUint16(20, 1, Endian.little); // PCM
    header.setUint16(22, channels, Endian.little);
    header.setUint32(24, sampleRate, Endian.little);
    header.setUint32(28, byteRate, Endian.little);
    header.setUint16(32, blockAlign, Endian.little);
    header.setUint16(34, bitsPerSample, Endian.little);
    // 'data'
    header.setUint8(36, 0x64);
    header.setUint8(37, 0x61);
    header.setUint8(38, 0x74);
    header.setUint8(39, 0x61);
    header.setUint32(40, dataSize, Endian.little);

    final out = Uint8List(44 + dataSize);
    out.setRange(0, 44, header.buffer.asUint8List());
    out.setRange(44, 44 + dataSize, pcmBytes);
    return out;
  }

  static String? _extractBase64AudioFromInteractions(dynamic decoded) {
    if (decoded is! Map) return null;
    final outAudio = decoded['output_audio'];
    if (outAudio is Map && outAudio['data'] is String && (outAudio['data'] as String).isNotEmpty) {
      return outAudio['data'] as String;
    }
    final outputs = decoded['outputs'];
    if (outputs is List) {
      for (final item in outputs) {
        if (item is Map &&
            item['type'] == 'audio' &&
            item['data'] is String &&
            (item['data'] as String).isNotEmpty) {
          return item['data'] as String;
        }
      }
    }
    final steps = decoded['steps'];
    if (steps is List) {
      for (final step in steps) {
        if (step is! Map) continue;
        final content = step['content'];
        if (content is List) {
          for (final item in content) {
            if (item is Map &&
                item['type'] == 'audio' &&
                item['data'] is String &&
                (item['data'] as String).isNotEmpty) {
              return item['data'] as String;
            }
          }
        }
      }
    }
    return null;
  }

  Future<String?> _writeTempWav(Uint8List rawAudioBytes) async {
    try {
      final wavBytes = _wrapPcm24kMonoToWav(rawAudioBytes);
      final dir = await getTemporaryDirectory();
      final path =
          '${dir.path}/wc_studio_tts_${DateTime.now().millisecondsSinceEpoch}_${++_tempFileCounter}.wav';
      final file = File(path);
      await file.writeAsBytes(wavBytes, flush: true);
      _tempAudioFiles.add(path);
      return path;
    } catch (_) {
      return null;
    }
  }

  Future<void> _deleteTempFile(String? path) async {
    if (path == null) return;
    _tempAudioFiles.remove(path);
    try {
      final f = File(path);
      if (await f.exists()) {
        await f.delete();
      }
    } catch (_) {}
  }

  Future<void> _cleanupAllTempFiles() async {
    final paths = List<String>.from(_tempAudioFiles);
    _tempAudioFiles.clear();
    for (final p in paths) {
      try {
        final f = File(p);
        if (await f.exists()) {
          await f.delete();
        }
      } catch (_) {}
    }
  }

  /// Synthesizes studio-grade neural speech via Gemini 3.8 Flash-Lite TTS
  /// (with automatic generateContent fallback) and returns the local WAV path.
  Future<String?> _synthesizeStudioWav({
    required String apiKey,
    required String text,
    required String voiceName,
    required String styleDirection,
  }) async {
    final key = apiKey.trim();
    final cleanText = _sanitizeForSpeech(text);
    if (key.isEmpty || cleanText.isEmpty) return null;

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    try {
      // 1. Primary: Gemini 3.8 Flash-Lite TTS via Interactions API
      final interactionsUri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/interactions',
      );
      final req = await client.postUrl(interactionsUri);
      req.headers.set('Content-Type', 'application/json; charset=utf-8');
      req.headers.set('x-goog-api-key', key);
      req.add(utf8.encode(jsonEncode({
        'model': _studioTtsModel,
        'input': [
          {
            'type': 'user_input',
            'content': [
              {
                'type': 'text',
                'text': cleanText,
                'annotations': [
                  {
                    'type': 'speech_metadata',
                    'style': styleDirection,
                  }
                ],
              }
            ],
          }
        ],
        'response_format': {'type': 'audio'},
        'generation_config': {
          'speech_config': [
            {'voice': voiceName}
          ],
        },
      })));

      final resp = await req.close().timeout(const Duration(seconds: 22));
      final body = await utf8.decoder.bind(resp).join();
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final decoded = jsonDecode(body);
        final b64 = _extractBase64AudioFromInteractions(decoded);
        if (b64 != null && b64.isNotEmpty) {
          final bytes = base64Decode(b64);
          return await _writeTempWav(bytes);
        }
      }

      // 2. Fallback: generateContent TTS endpoint
      final fallbackUri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/$_fallbackTtsModel:generateContent?key=${Uri.encodeQueryComponent(key)}',
      );
      final fbReq = await client.postUrl(fallbackUri);
      fbReq.headers.set('Content-Type', 'application/json; charset=utf-8');
      fbReq.add(utf8.encode(jsonEncode({
        'contents': [
          {
            'parts': [
              {'text': 'Speak in a $styleDirection style: $cleanText'}
            ]
          }
        ],
        'generationConfig': {
          'responseModalities': ['AUDIO'],
          'speechConfig': {
            'voiceConfig': {
              'prebuiltVoiceConfig': {'voiceName': voiceName}
            }
          }
        }
      })));

      final fbResp = await fbReq.close().timeout(const Duration(seconds: 22));
      final fbBody = await utf8.decoder.bind(fbResp).join();
      if (fbResp.statusCode >= 200 && fbResp.statusCode < 300) {
        final decoded = jsonDecode(fbBody);
        final candidates = decoded['candidates'];
        if (candidates is List && candidates.isNotEmpty) {
          final parts = candidates[0]['content']?['parts'];
          if (parts is List) {
            for (final part in parts) {
              final inline = part is Map ? part['inlineData'] : null;
              if (inline is Map &&
                  inline['data'] is String &&
                  (inline['data'] as String).isNotEmpty) {
                final bytes = base64Decode(inline['data'] as String);
                return await _writeTempWav(bytes);
              }
            }
          }
        }
      }
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
    return null;
  }

  Future<bool> _playStudioWavFile({
    required String wavPath,
    required int token,
    double volume = 1.0,
    double playbackRate = 1.0,
  }) async {
    if (token != _sessionToken) {
      await _deleteTempFile(wavPath);
      return false;
    }
    final completer = Completer<void>();
    _studioCompleter = completer;
    try {
      await _studioPlayer.setVolume(volume.clamp(0.5, 1.0));
      try {
        await _studioPlayer.setPlaybackRate(playbackRate.clamp(0.75, 1.35));
      } catch (_) {}
      await _studioPlayer.play(DeviceFileSource(wavPath));
      await completer.future.timeout(
        const Duration(seconds: 95),
        onTimeout: () => _completeStudioPlayback(),
      );
      return true;
    } catch (_) {
      _completeStudioPlayback();
      return false;
    } finally {
      await _deleteTempFile(wavPath);
    }
  }

  // ---------------------------------------------------------------------------
  // Device Offline Voice Discovery (Fallback when offline or no API key)
  // ---------------------------------------------------------------------------

  static bool _looksNeuralHd(String name) {
    final low = name.toLowerCase();
    return low.contains('network') ||
        low.contains('neural') ||
        low.contains('natural') ||
        low.contains('wavenet') ||
        low.contains('studio') ||
        low.contains('journey') ||
        low.contains('online') ||
        low.contains('enhanced');
  }

  static bool _looksFemaleVoice(String name) {
    final low = name.toLowerCase();
    return low.contains('tpf') ||
        low.contains('sfg') ||
        low.contains('iob') ||
        low.contains('sfb') ||
        low.contains('tpc') ||
        low.contains('rjs') ||
        low.contains('gba') ||
        low.contains('aria') ||
        low.contains('jenny') ||
        low.contains('sara') ||
        low.contains('zira') ||
        low.contains('samantha') ||
        low.contains('karen') ||
        low.contains('female') ||
        low.contains('woman') ||
        low.contains('girl') ||
        low.contains('nanami') ||
        low.contains('mei');
  }

  static bool _looksMaleVoice(String name) {
    final low = name.toLowerCase();
    return low.contains('tpd') ||
        low.contains('iom') ||
        low.contains('iol') ||
        low.contains('sfd') ||
        low.contains('gbb') ||
        low.contains('gbd') ||
        low.contains('guy') ||
        low.contains('david') ||
        low.contains('mark') ||
        low.contains('daniel') ||
        low.contains('alex') ||
        low.contains('james') ||
        low.contains('male') ||
        low.contains('man');
  }

  static int _voiceQualityScore(DeviceVoiceOption v) {
    int score = 0;
    final loc = v.locale.toLowerCase();
    if (v.isNeuralHd) score += 100;
    if (loc.startsWith('en-us') || loc.startsWith('en_us')) score += 40;
    if (loc.startsWith('en-gb') || loc.startsWith('en_gb')) score += 35;
    if (loc.startsWith('en-in') || loc.startsWith('en_in')) score += 32;
    if (loc.startsWith('en')) score += 20;
    if (loc.startsWith('hi')) score += 15;
    if (v.isFemaleLike) score += 8;
    return score;
  }

  Future<void> loadVoices() async {
    if (_voices.isNotEmpty) return;
    if (Platform.isLinux) return;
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
        final lowLoc = locale.toLowerCase();
        if (lowLoc.startsWith('en') ||
            lowLoc.startsWith('hi') ||
            lowLoc.startsWith('ja') ||
            parsed.length < 16) {
          seen.add(name);
          final isHd = _looksNeuralHd(name);
          final isFem = _looksFemaleVoice(name);
          final shortName = name
              .replaceAll(RegExp(r'^en-[a-z]{2}-x-', caseSensitive: false), '')
              .replaceAll('-local', '')
              .replaceAll('-network', ' ★ HD');
          parsed.add(DeviceVoiceOption(
            name: name,
            locale: locale,
            label: '$shortName ($locale)',
            isNeuralHd: isHd,
            isFemaleLike: isFem,
          ));
        }
      }
      parsed.sort((a, b) => _voiceQualityScore(b).compareTo(_voiceQualityScore(a)));
      _voices = parsed.take(28).toList();
    } catch (_) {}
  }

  DeviceVoiceOption? _pickBestShioriVoice() {
    if (_voices.isEmpty) return null;
    for (final v in _voices) {
      if (v.isNeuralHd &&
          v.isFemaleLike &&
          v.locale.toLowerCase().startsWith('en')) {
        return v;
      }
    }
    for (final v in _voices) {
      if (v.isFemaleLike && v.locale.toLowerCase().startsWith('en')) {
        return v;
      }
    }
    for (final v in _voices) {
      if (v.isNeuralHd && v.locale.toLowerCase().startsWith('en')) {
        return v;
      }
    }
    return _voices.first;
  }

  /// Strips emojis, markdown symbols, and hidden tags so speech sounds clean & human.
  static String _sanitizeForSpeech(String raw) {
    final t = raw
        .replaceAll(inlineImageTokenRegex, '')
        .replaceAll(RegExp(r'\[MOOD:[^\]]+\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[LEARN:[^\]]+\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'[*_`#~>|]'), '')
        .replaceAll(
          RegExp(
            r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}\u{FE0F}\u{200D}]',
            unicode: true,
          ),
          '',
        )
        .replaceAll('—', ', ')
        .replaceAll('–', ', ')
        .replaceAll('…', '...')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return t;
  }

  /// Splits long text into natural sentence-length breaths.
  static List<String> _splitIntoBreathChunks(String text, {int maxChars = 175}) {
    final cleaned = _sanitizeForSpeech(text);
    if (cleaned.isEmpty) return const [];
    final rawSentences = cleaned.split(RegExp(r'(?<=[.!?])\s+'));
    final chunks = <String>[];
    final buf = StringBuffer();

    void flush() {
      final s = buf.toString().trim();
      if (s.isNotEmpty) chunks.add(s);
      buf.clear();
    }

    for (final sent in rawSentences) {
      final s = sent.trim();
      if (s.isEmpty) continue;
      if (buf.isNotEmpty && buf.length + s.length + 1 > maxChars) {
        flush();
      }
      if (s.length <= maxChars) {
        if (buf.isNotEmpty) buf.write(' ');
        buf.write(s);
      } else {
        final clauses = s.split(RegExp(r'(?<=[,;:])\s+'));
        for (final c in clauses) {
          if (buf.isNotEmpty && buf.length + c.length + 1 > maxChars) {
            flush();
          }
          if (buf.isNotEmpty) buf.write(' ');
          buf.write(c);
        }
      }
    }
    flush();
    return chunks;
  }

  /// Speaks a reply in Shiori's expressive Studio Neural anime girl voice (Leda)
  /// when a Gemini API key is configured, falling back seamlessly to on-device TTS.
  Future<void> speakAsShiori({
    required String text,
    String moodTag = 'idle',
    String apiKey = '',
  }) async {
    final cleaned = _sanitizeForSpeech(text);
    if (cleaned.isEmpty) return;

    await stop();
    final token = ++_sessionToken;
    shioriSpeakingNotifier.value = true;

    try {
      // 1. Studio Neural Voice (Leda) when API key is configured
      if (apiKey.trim().isNotEmpty) {
        final studioChunks = _splitIntoBreathChunks(cleaned, maxChars: 340);
        if (studioChunks.isNotEmpty) {
          final style = _shioriStyleForMood(moodTag);
          Future<String?>? pendingWav = _synthesizeStudioWav(
            apiKey: apiKey,
            text: studioChunks[0],
            voiceName: _shioriStudioVoice,
            styleDirection: style,
          );
          bool playedAnyStudio = false;
          for (int i = 0; i < studioChunks.length; i++) {
            if (token != _sessionToken) return;
            final wavPath = await pendingWav;
            if (token != _sessionToken) {
              await _deleteTempFile(wavPath);
              return;
            }
            if (i + 1 < studioChunks.length && wavPath != null) {
              pendingWav = _synthesizeStudioWav(
                apiKey: apiKey,
                text: studioChunks[i + 1],
                voiceName: _shioriStudioVoice,
                styleDirection: style,
              );
            } else {
              pendingWav = null;
            }

            if (wavPath != null) {
              playedAnyStudio = true;
              await _playStudioWavFile(wavPath: wavPath, token: token);
              if (token != _sessionToken) return;
              if (i + 1 < studioChunks.length) {
                await Future.delayed(const Duration(milliseconds: 90));
              }
            } else {
              // If studio synthesis fails on first chunk, fall back to offline TTS below
              if (!playedAnyStudio) break;
            }
          }
          if (playedAnyStudio) return;
        }
      }

      // 2. Offline on-device fallback
      if (Platform.isLinux) return;
      final chunks = _splitIntoBreathChunks(cleaned, maxChars: 145);
      if (chunks.isEmpty) return;
      await loadVoices();

      final voice = _pickBestShioriVoice();
      if (voice != null) {
        try {
          await _tts.setVoice({'name': voice.name, 'locale': voice.locale});
        } catch (_) {}
      }

      final m = moodTag.toLowerCase();
      double pitch = 1.20;
      double rate = 0.50;
      double volume = 1.0;
      if (m.contains('excited') || m.contains('surprised') || m.contains('inspired')) {
        pitch = 1.27; rate = 0.54;
      } else if (m.contains('happy') || m.contains('playful') || m.contains('amused') || m.contains('joy')) {
        pitch = 1.24; rate = 0.52;
      } else if (m.contains('teas') || m.contains('sarcas') || m.contains('witty')) {
        pitch = 1.22; rate = 0.49;
      } else if (m.contains('proud') || m.contains('determin') || m.contains('fierce') || m.contains('candid')) {
        pitch = 1.19; rate = 0.51;
      } else if (m.contains('shy') || m.contains('fluster') || m.contains('bashful')) {
        pitch = 1.17; rate = 0.46; volume = 0.90;
      } else if (m.contains('empath') || m.contains('comfort') || m.contains('tender') || m.contains('warm') || m.contains('reliev')) {
        pitch = 1.18; rate = 0.46; volume = 0.94;
      } else if (m.contains('melanchol') || m.contains('sad') || m.contains('nostalg') || m.contains('concern')) {
        pitch = 1.13; rate = 0.44; volume = 0.90;
      } else if (m.contains('awe') || m.contains('wonder') || m.contains('whisper')) {
        pitch = 1.18; rate = 0.44; volume = 0.86;
      } else if (m.contains('skeptic') || m.contains('analy') || m.contains('think') || m.contains('curious') || m.contains('reading')) {
        pitch = 1.17; rate = 0.48;
      }

      for (int i = 0; i < chunks.length; i++) {
        if (token != _sessionToken) return;
        final chunk = chunks[i];
        final chunkPitch = chunk.endsWith('?')
            ? (pitch + 0.04).clamp(1.05, 1.38)
            : chunk.endsWith('!')
                ? (pitch + 0.03).clamp(1.05, 1.38)
                : pitch;
        try {
          await _tts.setPitch(chunkPitch);
          await _tts.setSpeechRate(rate);
          await _tts.setVolume(volume);
        } catch (_) {}

        final completer = Completer<void>();
        _utteranceCompleter = completer;
        try {
          await _tts.speak(chunk);
          await completer.future.timeout(
            Duration(seconds: (chunk.length ~/ 5).clamp(6, 45)),
            onTimeout: () => _completeUtterance(),
          );
        } catch (_) {}

        if (token != _sessionToken) return;
        if (i + 1 < chunks.length) {
          await Future.delayed(const Duration(milliseconds: 130));
        }
      }
    } finally {
      if (token == _sessionToken) {
        shioriSpeakingNotifier.value = false;
      }
    }
  }

  Future<void> stopShioriVoice() async {
    if (!shioriSpeakingNotifier.value) return;
    await stop();
  }

  void setPinnedNarratorVoice(String? voiceName) {
    _pinnedNarratorVoice = voiceName;
  }

  void setBaseRateOffset(double offset) {
    _baseRateOffset = offset.clamp(-0.15, 0.15);
  }

  void setPreferredLanguage(String? langCode) {
    _preferredLanguage =
        (langCode == null || langCode == 'auto' || langCode.trim().isEmpty)
            ? null
            : langCode.trim();
  }

  Future<void> stop() async {
    _sessionToken++;
    _completeUtterance();
    _completeStudioPlayback();
    shioriSpeakingNotifier.value = false;
    try {
      await _studioPlayer.stop();
    } catch (_) {}
    if (!Platform.isLinux) {
      try {
        await _tts.stop();
      } catch (_) {}
    }
    unawaited(_cleanupAllTempFiles());
    stateNotifier.value = TtsPlaybackState(
      isPlaying: false,
      isPreparing: false,
      aiMultiVoiceEnabled: stateNotifier.value.aiMultiVoiceEnabled,
    );
  }

  Future<void> skipToNext() async {
    if (!stateNotifier.value.isPlaying) return;
    _completeUtterance();
    _completeStudioPlayback();
    try {
      await _studioPlayer.stop();
    } catch (_) {}
    if (!Platform.isLinux) {
      try {
        await _tts.stop();
      } catch (_) {}
    }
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
      await _runQueue(token, aiMultiVoice: false, apiKey: apiKey);
      return;
    }

    stateNotifier.value = TtsPlaybackState(
      isPlaying: false,
      isPreparing: true,
      aiMultiVoiceEnabled: true,
      isStudioNeuralVoice: apiKey.trim().isNotEmpty,
      currentSpeaker: 'Studio Voice Director',
      currentEmotion: TtsEmotion.warm,
      statusMessage: apiKey.trim().isNotEmpty
          ? 'Casting Studio Neural voices & emotions...'
          : 'Analyzing dialogue & human breath pacing...',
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
    await _runQueue(token, aiMultiVoice: true, apiKey: apiKey);
  }

  /// Splits a book page into rolling context windows (~750 chars each) aligned on
  /// paragraph/sentence boundaries so the Live Voice AI starts quickly and continuously
  /// analyzes upcoming text while the current window is being read aloud.
  static List<String> _splitIntoLiveWindows(String text, {int maxChars = 750}) {
    final paragraphs = text
        .split(RegExp(r'\n+'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
    if (paragraphs.isEmpty) return const [];
    final windows = <String>[];
    final buf = StringBuffer();

    void flush() {
      final s = buf.toString().trim();
      if (s.isNotEmpty) windows.add(s);
      buf.clear();
    }

    for (final para in paragraphs) {
      if (buf.isNotEmpty && buf.length + para.length + 2 > maxChars) {
        flush();
      }
      if (para.length <= maxChars) {
        if (buf.isNotEmpty) buf.write('\n\n');
        buf.write(para);
      } else {
        final sents = para.split(RegExp(r'(?<=[.!?])\s+'));
        for (final sent in sents) {
          if (buf.isNotEmpty && buf.length + sent.length + 1 > maxChars) {
            flush();
          }
          if (buf.isNotEmpty) buf.write(' ');
          buf.write(sent);
        }
      }
    }
    flush();
    return windows;
  }

  Future<void> _speakSegmentDeviceFallback({
    required int token,
    required TtsVoiceSegment seg,
    required CharacterVoiceProfile? profile,
    required bool isNarrator,
    required int currentIndex,
    required int totalCount,
    required bool aiMultiVoice,
    required bool isLiveContextMode,
    required bool isAnalyzingNext,
  }) async {
    if (Platform.isLinux) return;
    final breathChunks = _splitIntoBreathChunks(seg.text, maxChars: 175);
    if (breathChunks.isEmpty) return;

    final emotionPitchShift = isNarrator
        ? (seg.emotion.pitch - 0.99) * 0.45
        : (seg.emotion.pitch - 0.99) * 0.65;
    final basePitch = ((profile?.basePitch ?? 0.98) + emotionPitchShift)
        .clamp(0.78, 1.26);
    final targetRate =
        (seg.emotion.rate + (profile?.rateDelta ?? 0.0) + _baseRateOffset)
            .clamp(0.32, 0.66);
    final targetVolume = seg.emotion.volume;

    if (_preferredLanguage == null) {
      final chosen = profile?.voice ?? _resolveConstantNarratorVoice();
      if (chosen != null) {
        try {
          await _tts.setVoice({'name': chosen.name, 'locale': chosen.locale});
        } catch (_) {}
      }
    }

    for (int cIdx = 0; cIdx < breathChunks.length; cIdx++) {
      if (token != _sessionToken) return;
      final chunk = breathChunks[cIdx];
      final chunkPitch = chunk.endsWith('?')
          ? (basePitch + 0.03).clamp(0.78, 1.28)
          : chunk.endsWith('!')
              ? (basePitch + 0.02).clamp(0.78, 1.28)
              : basePitch;
      try {
        await _tts.setPitch(chunkPitch);
        await _tts.setSpeechRate(targetRate);
        await _tts.setVolume(targetVolume);
      } catch (_) {}

      stateNotifier.value = TtsPlaybackState(
        isPlaying: true,
        isPreparing: false,
        aiMultiVoiceEnabled: aiMultiVoice,
        isLiveContextMode: isLiveContextMode,
        isAnalyzingNext: isAnalyzingNext,
        isStudioNeuralVoice: false,
        currentIndex: currentIndex,
        totalSegments: totalCount,
        currentSpeaker: seg.speaker,
        currentVoiceBadge: profile?.badgeLabel ?? 'Constant Narrator',
        currentEmotion: seg.emotion,
        currentSnippet: chunk,
      );

      final completer = Completer<void>();
      _utteranceCompleter = completer;
      try {
        await _tts.speak(chunk);
        await completer.future.timeout(
          Duration(seconds: (chunk.length ~/ 5).clamp(8, 60)),
          onTimeout: () => _completeUtterance(),
        );
      } catch (_) {}

      if (token != _sessionToken) return;
      if (cIdx + 1 < breathChunks.length) {
        await Future.delayed(const Duration(milliseconds: 165));
      }
    }
  }

  /// Live Contextual Voice AI for the EPUB Viewer:
  /// Continuously analyzes the page's words, emotional arcs, and speaking characters
  /// in rolling windows with lookahead prefetching — zero user voice instructions needed.
  /// Uses Gemini 3.8 Studio Neural voices when an API key is set, with offline fallback.
  Future<void> playLivePageStream({
    required String text,
    required String apiKey,
    required NovelProject novel,
    required StoryNode? node,
    String preferredModel = '',
    String? languageCode,
    VoidCallback? onPageFinished,
  }) async {
    final cleaned = text.replaceAll(inlineImageTokenRegex, '').trim();
    if (cleaned.isEmpty) return;

    await stop();
    final token = ++_sessionToken;
    await loadVoices();

    final sameBook = _activeBookId == novel.id;
    _activeBookId = novel.id;
    if (!sameBook) {
      _speakerVoiceIndex.clear();
      _characterProfiles.clear();
    }

    setPreferredLanguage(languageCode);
    if (_preferredLanguage != null && !Platform.isLinux) {
      try {
        await _tts.setLanguage(_preferredLanguage!);
      } catch (_) {}
    }

    final windows = _splitIntoLiveWindows(cleaned, maxChars: 750);
    if (windows.isEmpty) return;

    final effectiveNode = node ??
        StoryNode(
          id: 'cover_${novel.id}',
          title: novel.title,
          type: NodeType.unit,
          plainText: cleaned,
        );

    final useStudioNeural = apiKey.trim().isNotEmpty;

    Future<List<TtsVoiceSegment>> analyzeWindow(
      String windowText,
      String prevCtx,
    ) async {
      if (useStudioNeural) {
        try {
          final existingCastMap = <String, String>{
            for (final e in _characterProfiles.entries)
              e.value.speaker: '${e.value.gender.label}, ${e.value.ageGroup.label}',
          };
          final directed = await CraftAiService.directVoiceDrama(
            apiKey: apiKey,
            novel: novel,
            node: effectiveNode,
            passage: windowText,
            preferredModel: preferredModel,
            previousContext: prevCtx,
            existingCast: existingCastMap,
          );
          if (directed.isNotEmpty) return directed;
        } catch (_) {}
      }
      return parseOfflineExpressive(windowText);
    }

    stateNotifier.value = TtsPlaybackState(
      isPlaying: false,
      isPreparing: true,
      aiMultiVoiceEnabled: true,
      isLiveContextMode: true,
      isAnalyzingNext: true,
      isStudioNeuralVoice: useStudioNeural,
      currentSpeaker: useStudioNeural ? 'Studio Voice AI' : 'Live Voice AI',
      currentVoiceBadge: useStudioNeural ? 'Studio Neural Cast' : 'Reading Page Context',
      currentEmotion: TtsEmotion.warm,
      statusMessage: useStudioNeural
          ? 'Casting Studio Neural voices & scene emotions...'
          : 'Live local engine reading scene emotions...',
    );

    String rollingContext = '';
    Future<List<TtsVoiceSegment>>? pendingNext =
        analyzeWindow(windows[0], rollingContext);

    for (int w = 0; w < windows.length; w++) {
      if (token != _sessionToken) return;
      final segments = await pendingNext!;
      if (token != _sessionToken) return;

      _assignVoices(segments, preserveExistingCast: true);

      final currentWinText = windows[w];
      rollingContext = currentWinText.length > 260
          ? currentWinText.substring(currentWinText.length - 260)
          : currentWinText;

      final hasNext = w + 1 < windows.length;
      if (hasNext) {
        pendingNext = analyzeWindow(windows[w + 1], rollingContext);
      } else {
        pendingNext = null;
      }

      // Lookahead Studio Neural WAV prefetch across segments in this window
      Future<String?>? prefetchedWav;
      if (useStudioNeural && segments.isNotEmpty) {
        final firstSeg = segments[0];
        final firstProfile = _characterProfiles[firstSeg.speaker.trim().toLowerCase()] ??
            _characterProfiles['narrator'];
        prefetchedWav = _synthesizeStudioWav(
          apiKey: apiKey,
          text: firstSeg.text,
          voiceName: firstProfile?.studioVoiceName ?? _narratorStudioVoice,
          styleDirection: firstSeg.emotion.studioStyle,
        );
      }

      for (int sIdx = 0; sIdx < segments.length; sIdx++) {
        if (token != _sessionToken) return;
        final seg = segments[sIdx];
        final spkKey = seg.speaker.trim().toLowerCase();
        final profile =
            _characterProfiles[spkKey] ?? _characterProfiles['narrator'];
        final isNarrator = spkKey == 'narrator' || profile == null;

        bool playedWithStudio = false;
        if (useStudioNeural && prefetchedWav != null) {
          final wavPath = await prefetchedWav;
          if (token != _sessionToken) {
            await _deleteTempFile(wavPath);
            return;
          }
          // Kick off prefetch for next segment while current segment plays
          if (sIdx + 1 < segments.length) {
            final nextSeg = segments[sIdx + 1];
            final nextProfile =
                _characterProfiles[nextSeg.speaker.trim().toLowerCase()] ??
                    _characterProfiles['narrator'];
            prefetchedWav = _synthesizeStudioWav(
              apiKey: apiKey,
              text: nextSeg.text,
              voiceName: nextProfile?.studioVoiceName ?? _narratorStudioVoice,
              styleDirection: nextSeg.emotion.studioStyle,
            );
          } else {
            prefetchedWav = null;
          }

          if (wavPath != null) {
            final voiceTag = profile?.studioVoiceName ?? _narratorStudioVoice;
            stateNotifier.value = TtsPlaybackState(
              isPlaying: true,
              isPreparing: false,
              aiMultiVoiceEnabled: true,
              isLiveContextMode: true,
              isAnalyzingNext: hasNext,
              isStudioNeuralVoice: true,
              currentIndex: w + 1,
              totalSegments: windows.length,
              currentSpeaker: seg.speaker,
              currentVoiceBadge: '${profile?.badgeLabel ?? "Constant Narrator"} · $voiceTag',
              currentEmotion: seg.emotion,
              currentSnippet: _sanitizeForSpeech(seg.text),
            );
            playedWithStudio = await _playStudioWavFile(
              wavPath: wavPath,
              token: token,
              volume: seg.emotion.volume,
              playbackRate: 1.0 + (_baseRateOffset * 1.4),
            );
          }
        }

        if (!playedWithStudio) {
          if (token != _sessionToken) return;
          await _speakSegmentDeviceFallback(
            token: token,
            seg: seg,
            profile: profile,
            isNarrator: isNarrator,
            currentIndex: w + 1,
            totalCount: windows.length,
            aiMultiVoice: true,
            isLiveContextMode: true,
            isAnalyzingNext: hasNext,
          );
        }

        if (token != _sessionToken) return;
        final pauseMs = playedWithStudio
            ? (seg.emotion.pauseMs * 0.55).round().clamp(80, 260)
            : seg.emotion.pauseMs;
        await Future.delayed(Duration(milliseconds: pauseMs));
      }
    }

    if (token == _sessionToken) {
      stateNotifier.value = const TtsPlaybackState(
        isPlaying: false,
        isPreparing: false,
        aiMultiVoiceEnabled: true,
        isLiveContextMode: false,
      );
      onPageFinished?.call();
    }
  }

  DeviceVoiceOption? _resolveConstantNarratorVoice() {
    if (_voices.isEmpty) return null;
    if (_pinnedNarratorVoice != null) {
      return _voices.cast<DeviceVoiceOption?>().firstWhere(
            (v) => v?.name == _pinnedNarratorVoice,
            orElse: () => _voices.first,
          );
    }
    return _voices.first;
  }

  void _assignVoices(List<TtsVoiceSegment> segments, {bool preserveExistingCast = false}) {
    if (!preserveExistingCast) {
      _speakerVoiceIndex.clear();
      _characterProfiles.clear();
    }
    final narratorVoice = _resolveConstantNarratorVoice();
    final femalePool = _voices
        .where((v) => v.isFemaleLike && v.name != narratorVoice?.name)
        .toList();
    final malePool = _voices
        .where((v) =>
            (_looksMaleVoice(v.name) || !v.isFemaleLike) &&
            v.name != narratorVoice?.name)
        .toList();
    final fallbackPool = _voices
        .where((v) => v.name != narratorVoice?.name)
        .toList();

    int femIdx = _characterProfiles.values
        .where((p) => p.gender == CharacterGender.female)
        .length;
    int maleIdx = _characterProfiles.values
        .where((p) => p.gender == CharacterGender.male)
        .length;
    int otherIdx = 0;
    int nextIdx = _speakerVoiceIndex.length;

    // Always lock Narrator to index 0 and its constant Studio voice (Charon)
    _speakerVoiceIndex.putIfAbsent('narrator', () => 0);
    _characterProfiles.putIfAbsent('narrator', () => CharacterVoiceProfile(
      speaker: 'Narrator',
      gender: CharacterGender.neutral,
      ageGroup: CharacterAgeGroup.adult,
      voice: narratorVoice,
      studioVoiceName: _narratorStudioVoice,
      basePitch: 0.98,
      rateDelta: 0.0,
    ));

    for (final seg in segments) {
      final key = seg.speaker.trim().toLowerCase();
      if (key.isEmpty || key == 'narrator' || _characterProfiles.containsKey(key)) {
        continue;
      }
      final castSlot = nextIdx++;
      _speakerVoiceIndex[key] = castSlot;
      DeviceVoiceOption? chosen;
      if (seg.gender == CharacterGender.female && femalePool.isNotEmpty) {
        chosen = femalePool[femIdx++ % femalePool.length];
      } else if (seg.gender == CharacterGender.male && malePool.isNotEmpty) {
        chosen = malePool[maleIdx++ % malePool.length];
      } else if (fallbackPool.isNotEmpty) {
        chosen = fallbackPool[otherIdx++ % fallbackPool.length];
      } else {
        chosen = narratorVoice;
      }

      final studioVoice = _pickStudioVoiceForCharacter(
        gender: seg.gender,
        ageGroup: seg.ageGroup,
        castIndex: castSlot,
      );

      double pitch;
      double rateDelta;
      switch (seg.ageGroup) {
        case CharacterAgeGroup.child:
          pitch = seg.gender == CharacterGender.male ? 1.16 : 1.20;
          rateDelta = 0.03;
          break;
        case CharacterAgeGroup.young:
          pitch = seg.gender == CharacterGender.female
              ? 1.10
              : (seg.gender == CharacterGender.male ? 0.97 : 1.04);
          rateDelta = 0.01;
          break;
        case CharacterAgeGroup.elder:
          pitch = seg.gender == CharacterGender.female ? 0.94 : 0.83;
          rateDelta = -0.04;
          break;
        case CharacterAgeGroup.adult:
          pitch = seg.gender == CharacterGender.female
              ? 1.02
              : (seg.gender == CharacterGender.male ? 0.91 : 0.98);
          rateDelta = 0.0;
          break;
      }

      _characterProfiles[key] = CharacterVoiceProfile(
        speaker: seg.speaker.trim(),
        gender: seg.gender,
        ageGroup: seg.ageGroup,
        voice: chosen,
        studioVoiceName: studioVoice,
        basePitch: pitch,
        rateDelta: rateDelta,
      );
    }
  }

  Future<void> _runQueue(
    int token, {
    required bool aiMultiVoice,
    String apiKey = '',
  }) async {
    final useStudioNeural = apiKey.trim().isNotEmpty;

    Future<String?>? prefetchedWav;
    if (useStudioNeural && _queue.isNotEmpty) {
      final firstSeg = _queue[0];
      final firstProfile =
          _characterProfiles[firstSeg.speaker.trim().toLowerCase()] ??
              _characterProfiles['narrator'];
      prefetchedWav = _synthesizeStudioWav(
        apiKey: apiKey,
        text: firstSeg.text,
        voiceName: firstProfile?.studioVoiceName ?? _narratorStudioVoice,
        styleDirection: firstSeg.emotion.studioStyle,
      );
    }

    for (int i = 0; i < _queue.length; i++) {
      if (token != _sessionToken) return;
      final seg = _queue[i];
      final spkKey = seg.speaker.trim().toLowerCase();
      final profile = _characterProfiles[spkKey] ?? _characterProfiles['narrator'];
      final isNarrator = spkKey == 'narrator' || profile == null;

      bool playedWithStudio = false;
      if (useStudioNeural && prefetchedWav != null) {
        final wavPath = await prefetchedWav;
        if (token != _sessionToken) {
          await _deleteTempFile(wavPath);
          return;
        }
        if (i + 1 < _queue.length) {
          final nextSeg = _queue[i + 1];
          final nextProfile =
              _characterProfiles[nextSeg.speaker.trim().toLowerCase()] ??
                  _characterProfiles['narrator'];
          prefetchedWav = _synthesizeStudioWav(
            apiKey: apiKey,
            text: nextSeg.text,
            voiceName: nextProfile?.studioVoiceName ?? _narratorStudioVoice,
            styleDirection: nextSeg.emotion.studioStyle,
          );
        } else {
          prefetchedWav = null;
        }

        if (wavPath != null) {
          final voiceTag = profile?.studioVoiceName ?? _narratorStudioVoice;
          stateNotifier.value = TtsPlaybackState(
            isPlaying: true,
            isPreparing: false,
            aiMultiVoiceEnabled: aiMultiVoice,
            isLiveContextMode: stateNotifier.value.isLiveContextMode,
            isAnalyzingNext: stateNotifier.value.isAnalyzingNext,
            isStudioNeuralVoice: true,
            currentIndex: i + 1,
            totalSegments: _queue.length,
            currentSpeaker: seg.speaker,
            currentVoiceBadge: '${profile?.badgeLabel ?? "Constant Narrator"} · $voiceTag',
            currentEmotion: seg.emotion,
            currentSnippet: _sanitizeForSpeech(seg.text),
          );
          playedWithStudio = await _playStudioWavFile(
            wavPath: wavPath,
            token: token,
            volume: seg.emotion.volume,
            playbackRate: 1.0 + (_baseRateOffset * 1.4),
          );
        }
      }

      if (!playedWithStudio) {
        if (token != _sessionToken) return;
        await _speakSegmentDeviceFallback(
          token: token,
          seg: seg,
          profile: profile,
          isNarrator: isNarrator,
          currentIndex: i + 1,
          totalCount: _queue.length,
          aiMultiVoice: aiMultiVoice,
          isLiveContextMode: stateNotifier.value.isLiveContextMode,
          isAnalyzingNext: stateNotifier.value.isAnalyzingNext,
        );
      }

      if (token != _sessionToken) return;
      final pauseMs = playedWithStudio
          ? (seg.emotion.pauseMs * 0.55).round().clamp(80, 260)
          : seg.emotion.pauseMs;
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
        final spoken =
            m.group(0)!.replaceAll(RegExp(r'^["“]|["”]$'), '').trim();
        if (spoken.isNotEmpty) {
          dialogueSpeakerCounter++;
          final ctxWindow = para.substring(
            (m.start - 50).clamp(0, para.length),
            (m.end + 55).clamp(0, para.length),
          );
          final inferred = _inferOfflineCharacter(ctxWindow, dialogueSpeakerCounter);
          segments.add(TtsVoiceSegment(
            speaker: inferred.$1,
            gender: inferred.$2,
            ageGroup: inferred.$3,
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

  static (String, CharacterGender, CharacterAgeGroup) _inferOfflineCharacter(
      String context, int idx) {
    final low = context.toLowerCase();
    CharacterGender gender = idx.isOdd ? CharacterGender.female : CharacterGender.male;
    CharacterAgeGroup age = CharacterAgeGroup.young;

    if (RegExp(r'\b(she|her|lady|queen|mother|mom|sister|girl|woman|miss|mrs)\b').hasMatch(low)) {
      gender = CharacterGender.female;
    } else if (RegExp(r'\b(he|his|lord|king|father|dad|brother|boy|man|sir|mr|elder)\b').hasMatch(low)) {
      gender = CharacterGender.male;
    }

    if (RegExp(r'\b(child|kid|boy|girl|little|youngest|pip)\b').hasMatch(low)) {
      age = CharacterAgeGroup.child;
    } else if (RegExp(r'\b(elder|old|grandfather|grandmother|master|gray-haired|weathered|ancient)\b').hasMatch(low)) {
      age = CharacterAgeGroup.elder;
    } else if (RegExp(r'\b(lady|lord|captain|magistrate|mother|father|queen|king)\b').hasMatch(low)) {
      age = CharacterAgeGroup.adult;
    }

    final nameMatch = RegExp(
      r'\b((?:Elder|Lady|Lord|Captain|Master)\s+[A-Z][a-z]+|[A-Z][a-z]{2,})\s+(?:said|whispered|asked|replied|shouted|cried|murmured|snapped|laughed|called)\b',
    ).firstMatch(context);
    final label = nameMatch != null
        ? nameMatch.group(1)!
        : '${age.label} ${gender.label} ${((idx - 1) % 3) + 1}';
    return (label, gender, age);
  }

  static TtsEmotion _inferEmotion(String s, {required bool isDialogue}) {
    final low = s.toLowerCase();
    if (low.contains('whisper') || low.contains('murmur') || low.contains('hushed') || s.contains('...')) return TtsEmotion.whisper;
    if (low.contains('furious') || low.contains('enraged') || low.contains('snarled') || low.contains('roared')) return TtsEmotion.furious;
    if (low.contains('shout') || low.contains('scream') || low.contains('yell') || low.contains('snapped')) return TtsEmotion.angry;
    if (low.contains('sob') || low.contains('grief') || low.contains('funeral') || low.contains('shattered')) return TtsEmotion.grieving;
    if (low.contains('lonely') || low.contains('empty room') || low.contains('abandoned')) return TtsEmotion.lonely;
    if (low.contains('sorry') || low.contains('ashamed') || low.contains('guilt') || low.contains('regret')) return TtsEmotion.ashamed;
    if (low.contains('cry') || low.contains('tear') || low.contains('ache') || low.contains('alone')) return TtsEmotion.sad;
    if (low.contains('panic') || low.contains('frantic') || low.contains('help!')) return TtsEmotion.panicked;
    if (low.contains('trembl') || low.contains('shiver') || low.contains('terrifi') || low.contains('afraid') || low.contains('dread')) return TtsEmotion.fearful;
    if (low.contains('nervous') || low.contains('anxious') || low.contains('worried') || low.contains('hesitat')) return TtsEmotion.anxious;
    if (low.contains('quick') || low.contains('hurry') || low.contains('run!') || low.contains('now!')) return TtsEmotion.urgent;
    if (low.contains('heart') || low.contains('blood') || low.contains('blade') || low.contains('sudden')) return TtsEmotion.tense;
    if (low.contains('scoff') || low.contains('sneer') || low.contains('mock') || low.contains('really?')) return TtsEmotion.sarcastic;
    if (low.contains('disgust') || low.contains('filth') || low.contains('coldly') || low.contains('order of')) return TtsEmotion.disgusted;
    if (low.contains('swear') || low.contains('promise') || low.contains('on my watch') || low.contains('will not')) return TtsEmotion.determined;
    if (low.contains('remember when') || low.contains('years ago') || low.contains('winters') || low.contains('used to')) return TtsEmotion.nostalgic;
    if (low.contains('wonder') || low.contains('breathtaking') || low.contains('glowed') || low.contains('roared to life')) return TtsEmotion.awed;
    if (low.contains('chuckle') || low.contains('grin') || low.contains('teas') || low.contains('smirk')) return TtsEmotion.amused;
    if (low.contains('laugh') || low.contains('joy') || low.contains('celebrat')) return TtsEmotion.joyful;
    if (low.contains('sigh of relief') || low.contains('finally safe') || low.contains('exhaled')) return TtsEmotion.relieved;
    if (low.contains('hope') || low.contains('dawn') || low.contains('tomorrow')) return TtsEmotion.hopeful;
    if (low.contains('gentle') || low.contains('softly') || low.contains('embrac') || low.contains('tender')) return TtsEmotion.tender;
    if (low.contains('smile') || low.contains('warm') || low.contains('kind')) return TtsEmotion.warm;
    if (low.contains('shadow') || low.contains('fog') || low.contains('mist') || low.contains('secret') || low.contains('ghost')) return TtsEmotion.mysterious;
    if (s.endsWith('?')) return isDialogue ? TtsEmotion.confused : TtsEmotion.mysterious;
    if (s.contains('!')) return isDialogue ? TtsEmotion.excited : TtsEmotion.tense;
    return isDialogue ? TtsEmotion.warm : TtsEmotion.neutral;
  }

  void dispose() {
    _sessionToken++;
    _completeUtterance();
    _completeStudioPlayback();
    _studioCompleteSub?.cancel();
    _studioPlayer.dispose();
    if (!Platform.isLinux) {
      _tts.stop();
    }
    unawaited(_cleanupAllTempFiles());
    shioriSpeakingNotifier.dispose();
    stateNotifier.dispose();
  }
}
