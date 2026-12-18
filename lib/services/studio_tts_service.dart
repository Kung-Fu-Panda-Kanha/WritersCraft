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
import 'kokoro_voice_service.dart';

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

  /// Subtle Kokoro speed multiplier derived from emotion pacing.
  double get kokoroSpeedFactor {
    // neutral rate is 0.47 -> 1.00x; urgent 0.55 -> 1.11x; grieving 0.37 -> 0.88x
    return (1.0 + (rate - 0.47) * 1.25).clamp(0.84, 1.16);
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
  final int kokoroSid;
  final double basePitch;
  final double rateDelta;

  const CharacterVoiceProfile({
    required this.speaker,
    required this.gender,
    required this.ageGroup,
    required this.voice,
    this.kokoroSid = 26,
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
  final bool isKokoroVoice;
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
    this.isKokoroVoice = false,
    this.currentIndex = 0,
    this.totalSegments = 0,
    this.currentSpeaker = 'Narrator',
    this.currentVoiceBadge = 'Constant Narrator',
    this.currentEmotion = TtsEmotion.neutral,
    this.currentSnippet = '',
    this.statusMessage,
  });
}

/// Hybrid Studio Voice Engine for Writer's Craft:
/// - **Shiori**: Google Studio Neural TTS (`Leda`, Japanese-teen anime style) by default,
///   switchable by the user to Kokoro Offline (`jf_nezumi` / `jf_alpha` / etc.) or Device TTS.
/// - **Book Reader & Passages**: Offline Kokoro-82M neural cast (downloaded internally on
///   demand, 53 voices, zero API limits) with automatic on-device `flutter_tts` fallback.
class StudioTtsService {
  static const String _shioriGoogleVoice = 'Leda';

  final FlutterTts _tts = FlutterTts();
  final AudioPlayer _studioPlayer = AudioPlayer();
  final KokoroVoiceService kokoro = KokoroVoiceService();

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
  int _narratorKokoroSid = 26; // bm_george
  String? _pinnedNarratorVoice;
  String? _preferredLanguage;
  String? _activeBookId;
  final Map<int, List<TtsVoiceSegment>> _pageAnalysisCache = {};

  // Google Cloud Text-to-Speech Chirp 3: HD (en-US-Chirp3-HD-Leda)
  // Hard app-side safety stop at 900,000 chars/month (100k below Google's 1M free tier).
  static const int maxCloudTtsCharsPerMonth = 900000;
  String _cloudTtsApiKey = '';
  int _cloudTtsCharsUsedMonth = 0;
  String _cloudTtsUsageMonthKey = '';
  void Function(int newTotal, String monthKey)? _onCloudCharsConsumed;

  static String _currentMonthKey() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}';
  }

  void setCloudTtsConfig({
    required String apiKey,
    required int charsUsed,
    required String monthKey,
    void Function(int newTotal, String monthKey)? onCharsConsumed,
  }) {
    _cloudTtsApiKey = apiKey.trim();
    final cur = _currentMonthKey();
    if (monthKey == cur) {
      _cloudTtsUsageMonthKey = cur;
      _cloudTtsCharsUsedMonth = charsUsed;
    } else {
      _cloudTtsUsageMonthKey = cur;
      _cloudTtsCharsUsedMonth = 0;
    }
    if (onCharsConsumed != null) _onCloudCharsConsumed = onCharsConsumed;
  }

  int get cloudTtsCharsUsedThisMonth {
    if (_cloudTtsUsageMonthKey != _currentMonthKey()) return 0;
    return _cloudTtsCharsUsedMonth;
  }

  bool get hasCloudTtsKey => _cloudTtsApiKey.isNotEmpty;

  bool get isCloudTtsUnderSafeCap =>
      cloudTtsCharsUsedThisMonth < maxCloudTtsCharsPerMonth;

  Future<String?> _tryCloudChirp3LedaWav({
    required String cleanText,
    required String styleDirection,
    String voiceName = 'en-US-Chirp3-HD-Leda',
  }) async {
    final key = _cloudTtsApiKey.trim();
    if (key.isEmpty || cleanText.isEmpty) return null;
    final cur = _currentMonthKey();
    if (_cloudTtsUsageMonthKey != cur) {
      _cloudTtsUsageMonthKey = cur;
      _cloudTtsCharsUsedMonth = 0;
    }
    if (_cloudTtsCharsUsedMonth + cleanText.length > maxCloudTtsCharsPerMonth) {
      lastStudioDiagnostic =
          'Monthly free safety cap reached (900k chars) — switched to Kokoro Offline';
      return null;
    }

    // Check shared 30 MB persistent Leda cache first (0 chars billed!)
    final cacheTag = 'chirp3_$voiceName|$styleDirection';
    final cached = await _lookupCachedLedaWav(cleanText, cacheTag);
    if (cached != null) return cached;

    final low = styleDirection.toLowerCase();
    double rate = 1.03;
    if (low.contains('excited') || low.contains('happy') || low.contains('cheering')) {
      rate = 1.08;
    } else if (low.contains('whisper') || low.contains('shy') || low.contains('sad') || low.contains('tender')) {
      rate = 0.96;
    }

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final uri = Uri.parse(
        'https://texttospeech.googleapis.com/v1/text:synthesize?key=${Uri.encodeQueryComponent(key)}',
      );
      final req = await client.postUrl(uri);
      req.headers.set('Content-Type', 'application/json; charset=utf-8');
      req.add(utf8.encode(jsonEncode({
        'input': {'text': cleanText},
        'voice': {
          'languageCode': 'en-US',
          'name': voiceName,
        },
        'audioConfig': {
          'audioEncoding': 'LINEAR16',
          'sampleRateHertz': 24000,
          'speakingRate': rate,
        },
      })));
      final resp = await req.close().timeout(const Duration(seconds: 12));
      final body = await utf8.decoder.bind(resp).join();
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final decoded = jsonDecode(body);
        final audioB64 = decoded is Map ? decoded['audioContent'] : null;
        if (audioB64 is String && audioB64.isNotEmpty) {
          final bytes = base64Decode(audioB64);
          final wav = await _writeTempWav(bytes);
          if (wav != null) {
            _cloudTtsCharsUsedMonth += cleanText.length;
            _onCloudCharsConsumed?.call(_cloudTtsCharsUsedMonth, cur);
            lastStudioDiagnostic = null;
            return await _storeCachedLedaWav(wav, cleanText, cacheTag);
          }
        }
      } else {
        lastStudioDiagnostic = 'Cloud Chirp3 HTTP ${resp.statusCode}';
      }
      return null;
    } catch (e) {
      lastStudioDiagnostic = 'Cloud Chirp3 error: $e';
      return null;
    } finally {
      client.close(force: true);
    }
  }
  int _preferredGoogleRoute = 0;
  DateTime? _googleCooldownUntil;
  String? lastStudioDiagnostic;

  Completer<void>? _utteranceCompleter;
  Completer<void>? _studioCompleter;
  StreamSubscription<void>? _studioCompleteSub;
  StreamSubscription<PlayerState>? _studioStateSub;
  bool _studioEverStartedPlaying = false;
  VoidCallback? _pendingPlaybackStart;
  final Map<String, int> _loreVoiceOverrides = {};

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
    _pendingPlaybackStart = null;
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

    _studioPlayer.setReleaseMode(ReleaseMode.stop);
    try {
      unawaited(_studioPlayer.setAudioContext(AudioContext(
        android: const AudioContextAndroid(
          isSpeakerphoneOn: false,
          stayAwake: true,
          contentType: AndroidContentType.speech,
          usageType: AndroidUsageType.media,
          audioFocus: AndroidAudioFocus.gain,
        ),
      )));
    } catch (_) {}
    _studioCompleteSub = _studioPlayer.onPlayerComplete.listen((_) {
      _completeStudioPlayback();
    });
    _studioStateSub = _studioPlayer.onPlayerStateChanged.listen((st) {
      if (st == PlayerState.playing) {
        _studioEverStartedPlaying = true;
        final cb = _pendingPlaybackStart;
        _pendingPlaybackStart = null;
        cb?.call();
      } else if (_studioEverStartedPlaying &&
          (st == PlayerState.stopped || st == PlayerState.completed)) {
        _completeStudioPlayback();
      }
    });
    unawaited(kokoro.refreshStatus());
  }

  /// Maps every Character Sketch Kokoro voice SID to a distinct Google Cloud
  /// Chirp 3: HD voice so character assignments work across both engines.
  static String cloudVoiceForKokoroSid(int sid) {
    switch (sid) {
      case 26:
        return 'en-US-Chirp3-HD-Orus';
      case 16:
        return 'en-US-Chirp3-HD-Charon';
      case 18:
        return 'en-US-Chirp3-HD-Puck';
      case 17:
        return 'en-US-Chirp3-HD-Fenrir';
      case 21:
        return 'en-US-Chirp3-HD-Aoede';
      case 10:
        return 'en-US-Chirp3-HD-Kore';
      case 39:
        return 'en-US-Chirp3-HD-Leda';
      default:
        return 'en-US-Chirp3-HD-Orus';
    }
  }

  /// 1-tap voice audition for Character Sketch / Lore Bible entries.
  Future<String> previewCharacterVoice({
    required int? kokoroSid,
    required String characterName,
    String appVoiceEngine = 'kokoro',
  }) async {
    await stop();
    final token = ++_sessionToken;
    final sid = kokoroSid ?? _narratorKokoroSid;
    final name = characterName.trim().isEmpty ? 'this character' : characterName.trim();
    final sample = 'Hello, I am $name. Ready for the next chapter.';

    final useCloud = appVoiceEngine == 'google' &&
        hasCloudTtsKey &&
        _cloudTtsCharsUsedMonth < maxCloudTtsCharsPerMonth;
    if (useCloud) {
      final vName = cloudVoiceForKokoroSid(sid);
      final wav = await _tryCloudChirp3LedaWav(
        cleanText: sample,
        styleDirection: 'neutral',
        voiceName: vName,
      );
      if (wav != null && token == _sessionToken) {
        final ok = await _playWavFile(wavPath: wav, token: token, volume: 1.0);
        if (ok) return 'Previewed $vName (Google Cloud)';
      }
    }

    if (!kokoro.isInstalled) await kokoro.refreshStatus();
    if (kokoro.isInstalled) {
      final wav = await _synthesizeKokoroWav(text: sample, sid: sid, speed: 1.0);
      if (wav != null && token == _sessionToken) {
        final ok = await _playWavFile(wavPath: wav, token: token, volume: 1.0);
        if (ok) {
          return 'Previewed ${KokoroVoiceService.speakerLabelForSid(sid)} (Kokoro)';
        }
      }
    }

    return 'Download Kokoro pack or add a Cloud TTS key in Settings to preview.';
  }

  /// Synthesizes a chapter/page with full narrator + character voices and
  /// stitches all WAV chunks into a single playable audiobook `.wav` file.
  Future<String?> exportChapterAudiobook({
    required String text,
    required NovelProject novel,
    required StoryNode? node,
    required String apiKey,
    String preferredModel = '',
    int narratorKokoroSid = 26,
    String appVoiceEngine = 'kokoro',
    bool aiSpeakerDetectionEnabled = true,
    void Function(int done, int total, String status)? onProgress,
  }) async {
    final cleaned = text.replaceAll(inlineImageTokenRegex, '').trim();
    if (cleaned.isEmpty) return null;

    setNarratorKokoroSid(narratorKokoroSid);
    if (!kokoro.isInstalled) await kokoro.refreshStatus();

    final useCloudGoogle = appVoiceEngine == 'google' &&
        hasCloudTtsKey &&
        _cloudTtsCharsUsedMonth < maxCloudTtsCharsPerMonth;
    final useKokoro = !useCloudGoogle && kokoro.isInstalled;
    if (!useCloudGoogle && !useKokoro) return null;

    _loreVoiceOverrides.clear();
    for (final entry in novel.loreEntries) {
      if (entry.category == 'Character' && entry.kokoroVoiceSid != null) {
        final key = entry.name.trim().toLowerCase();
        if (key.isNotEmpty) {
          _loreVoiceOverrides[key] = entry.kokoroVoiceSid!;
          final firstWord = key.split(RegExp(r'\s+')).first;
          if (firstWord.length >= 3) {
            _loreVoiceOverrides.putIfAbsent(firstWord, () => entry.kokoroVoiceSid!);
          }
        }
      }
    }

    onProgress?.call(0, 1, 'Analyzing speakers...');
    List<TtsVoiceSegment> rawSegs = [];
    if (aiSpeakerDetectionEnabled && apiKey.trim().isNotEmpty) {
      try {
        final effectiveNode = node ??
            StoryNode(
              id: 'export_${novel.id}',
              title: novel.title,
              type: NodeType.unit,
              plainText: cleaned,
            );
        rawSegs = await CraftAiService.directVoiceDrama(
          apiKey: apiKey,
          novel: novel,
          node: effectiveNode,
          passage: cleaned,
          preferredModel: preferredModel,
          speakerOnly: useKokoro,
          timeout: const Duration(seconds: 8),
        );
      } catch (_) {}
    }
    if (rawSegs.isEmpty) {
      rawSegs = parseOfflineExpressive(cleaned);
    }
    _assignVoices(rawSegs, preserveExistingCast: true);
    final segments = useKokoro ? _expandForFastKokoro(rawSegs) : rawSegs;
    if (segments.isEmpty) return null;

    final pcmChunks = <Uint8List>[];
    int sampleRate = 24000;
    int numChannels = 1;
    int bitsPerSample = 16;
    bool gotFmt = false;

    for (int i = 0; i < segments.length; i++) {
      final seg = segments[i];
      onProgress?.call(i, segments.length, 'Rendering ${i + 1}/${segments.length} (${seg.speaker})...');
      final prof = _characterProfiles[seg.speaker.trim().toLowerCase()] ??
          _characterProfiles['narrator'];
      final sid = prof?.kokoroSid ?? _narratorKokoroSid;

      String? wavPath;
      if (useCloudGoogle) {
        final vName = cloudVoiceForKokoroSid(sid);
        wavPath = await _tryCloudChirp3LedaWav(
          cleanText: _sanitizeForSpeech(seg.text),
          styleDirection: seg.emotion.name,
          voiceName: vName,
        );
      } else {
        final spd = (1.0 + _baseRateOffset * 1.3).clamp(0.84, 1.36);
        wavPath = await _synthesizeKokoroWav(
          text: seg.text,
          sid: sid,
          speed: spd,
        );
      }
      if (wavPath == null) continue;

      try {
        final bytes = await File(wavPath).readAsBytes();
        if (bytes.length > 44 &&
            bytes[0] == 0x52 &&
            bytes[1] == 0x49 &&
            bytes[2] == 0x46 &&
            bytes[3] == 0x46) {
          final bd = ByteData.sublistView(bytes);
          int offset = 12;
          while (offset + 8 <= bytes.length) {
            final id = String.fromCharCodes(bytes.sublist(offset, offset + 4));
            final size = bd.getUint32(offset + 4, Endian.little);
            final dataStart = offset + 8;
            final dataEnd = (dataStart + size).clamp(dataStart, bytes.length);
            if (id == 'fmt ' && size >= 16 && !gotFmt) {
              numChannels = bd.getUint16(dataStart + 2, Endian.little);
              sampleRate = bd.getUint32(dataStart + 4, Endian.little);
              bitsPerSample = bd.getUint16(dataStart + 14, Endian.little);
              gotFmt = true;
            } else if (id == 'data' && dataEnd > dataStart) {
              pcmChunks.add(bytes.sublist(dataStart, dataEnd));
              // Add ~100ms silence between segments
              final bytesPerSample = (bitsPerSample ~/ 8).clamp(1, 4);
              final silenceLen =
                  ((sampleRate * numChannels * bytesPerSample) * 0.10).round();
              pcmChunks.add(Uint8List(silenceLen));
            }
            offset = dataStart + size + (size.isOdd ? 1 : 0);
          }
        }
      } catch (_) {} finally {
        await _deleteTempFile(wavPath);
      }
    }

    if (pcmChunks.isEmpty) return null;

    int totalDataBytes = 0;
    for (final c in pcmChunks) {
      totalDataBytes += c.length;
    }

    final header = ByteData(44);
    final out = BytesBuilder(copy: false);
    // RIFF header
    out.add(ascii.encode('RIFF'));
    header.setUint32(4, 36 + totalDataBytes, Endian.little);
    out.add(header.buffer.asUint8List(4, 4));
    out.add(ascii.encode('WAVE'));
    // fmt chunk
    out.add(ascii.encode('fmt '));
    final fmt = ByteData(20);
    fmt.setUint32(0, 16, Endian.little);
    fmt.setUint16(4, 1, Endian.little); // PCM
    fmt.setUint16(6, numChannels, Endian.little);
    fmt.setUint32(8, sampleRate, Endian.little);
    final byteRate = sampleRate * numChannels * (bitsPerSample ~/ 8);
    fmt.setUint32(12, byteRate, Endian.little);
    fmt.setUint16(16, numChannels * (bitsPerSample ~/ 8), Endian.little);
    fmt.setUint16(18, bitsPerSample, Endian.little);
    out.add(fmt.buffer.asUint8List());
    // data chunk
    out.add(ascii.encode('data'));
    final dataSz = ByteData(4)..setUint32(0, totalDataBytes, Endian.little);
    out.add(dataSz.buffer.asUint8List());
    for (final c in pcmChunks) {
      out.add(c);
    }

    final baseDir = await getApplicationDocumentsDirectory();
    final exportDir = Directory('${baseDir.path}/WritersCraft_Audiobooks');
    if (!exportDir.existsSync()) exportDir.createSync(recursive: true);
    final rawTitle = (node?.title.trim().isNotEmpty == true ? node!.title : novel.title)
        .replaceAll(RegExp(r'[^a-zA-Z0-9_\- ]'), '')
        .trim()
        .replaceAll(RegExp(r'\s+'), '_');
    final safeName = rawTitle.isEmpty ? 'chapter_audio' : rawTitle;
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final outFile = File('${exportDir.path}/${safeName}_$stamp.wav');
    await outFile.writeAsBytes(out.toBytes(), flush: true);
    onProgress?.call(segments.length, segments.length, 'Saved audiobook!');
    return outFile.path;
  }

  void setNarratorKokoroSid(int sid) {
    _narratorKokoroSid = sid;
    if (_characterProfiles.containsKey('narrator')) {
      final old = _characterProfiles['narrator']!;
      _characterProfiles['narrator'] = CharacterVoiceProfile(
        speaker: old.speaker,
        gender: old.gender,
        ageGroup: old.ageGroup,
        voice: old.voice,
        kokoroSid: sid,
        basePitch: old.basePitch,
        rateDelta: old.rateDelta,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Kokoro-82M Offline Neural Synthesis (Used for Book Reader, Cast & optional Shiori)
  // ---------------------------------------------------------------------------

  static int _pickKokoroSidForCharacter({
    required CharacterGender gender,
    required CharacterAgeGroup ageGroup,
    required int castIndex,
  }) {
    // Curated minimal cast: 4 distinct dialogue voices (Emma, Sky, Puck, Onyx)
    // + constant Narrator (George UK / Michael US) — clean & consistent.
    if (gender == CharacterGender.female) {
      return (ageGroup == CharacterAgeGroup.child || ageGroup == CharacterAgeGroup.young)
          ? 10 // af_sky (Youthful Female)
          : 21; // bf_emma (Warm Adult/Elder Female)
    }
    if (gender == CharacterGender.male) {
      return (ageGroup == CharacterAgeGroup.child || ageGroup == CharacterAgeGroup.young)
          ? 18 // am_puck (Youthful Male)
          : 17; // am_onyx (Deep Adult/Elder Male)
    }
    const neutralPool = [21, 18, 10, 17];
    return neutralPool[castIndex % neutralPool.length];
  }

  Future<String?> _synthesizeKokoroWav({
    required String text,
    required int sid,
    double speed = 1.0,
  }) async {
    if (!kokoro.isInstalled) return null;
    final cleanText = _sanitizeForSpeech(text);
    if (cleanText.isEmpty) return null;
    try {
      final dir = await getTemporaryDirectory();
      final wavPath =
          '${dir.path}/wc_kokoro_${DateTime.now().millisecondsSinceEpoch}_${++_tempFileCounter}.wav';
      final ok = await kokoro.synthesizeToWav(
        text: cleanText,
        sid: sid,
        wavPath: wavPath,
        speed: speed,
      );
      if (ok && await File(wavPath).exists()) {
        _tempAudioFiles.add(wavPath);
        return wavPath;
      }
    } catch (_) {}
    return null;
  }

  // ---------------------------------------------------------------------------
  // Google Studio Neural TTS (Used exclusively for Shiori by default)
  // ---------------------------------------------------------------------------

  bool _canUseGoogleTts(String apiKey) {
    if (apiKey.trim().isEmpty) return false;
    final cd = _googleCooldownUntil;
    if (cd != null && DateTime.now().isBefore(cd)) return false;
    return true;
  }

  static String _shioriStyleForMood(String moodTag) {
    const persona =
        'youthful Japanese teenage anime girl speaking English with a light, charming Japanese accent';
    final m = moodTag.toLowerCase();
    if (m.contains('excited') || m.contains('surprised') || m.contains('inspired')) {
      return '$persona, bright, lively, sparkling and genuinely excited';
    }
    if (m.contains('happy') || m.contains('playful') || m.contains('amused') || m.contains('joy')) {
      return '$persona, warm, cheerful, and lightly playful';
    }
    if (m.contains('teas') || m.contains('sarcas') || m.contains('witty')) {
      return '$persona, witty, gently teasing, smiling tone';
    }
    if (m.contains('candid') || m.contains('honest') || m.contains('skeptic') || m.contains('analy')) {
      return '$persona, clear, candid, thoughtful literary editor—warm yet direct and honest';
    }
    if (m.contains('proud') || m.contains('determin') || m.contains('fierce')) {
      return '$persona, encouraging, confident, and spirited';
    }
    if (m.contains('shy') || m.contains('fluster') || m.contains('bashful')) {
      return '$persona, soft, gently flustered, and shy';
    }
    if (m.contains('empath') || m.contains('comfort') || m.contains('tender') || m.contains('warm') || m.contains('reliev')) {
      return '$persona, gentle, soothing, and heartfelt';
    }
    if (m.contains('melanchol') || m.contains('sad') || m.contains('nostalg') || m.contains('concern')) {
      return '$persona, soft, reflective, and quietly empathetic';
    }
    if (m.contains('awe') || m.contains('wonder') || m.contains('whisper')) {
      return '$persona, hushed, enchanted, softly amazed whisper';
    }
    return '$persona, warm, expressive, and natural';
  }

  static Uint8List _wrapPcm24kMonoToWav(Uint8List pcmBytes) {
    if (pcmBytes.length >= 12 &&
        pcmBytes[0] == 0x52 &&
        pcmBytes[1] == 0x49 &&
        pcmBytes[2] == 0x46 &&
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
    header.setUint8(0, 0x52);
    header.setUint8(1, 0x49);
    header.setUint8(2, 0x46);
    header.setUint8(3, 0x46);
    header.setUint32(4, fileSize, Endian.little);
    header.setUint8(8, 0x57);
    header.setUint8(9, 0x41);
    header.setUint8(10, 0x56);
    header.setUint8(11, 0x45);
    header.setUint8(12, 0x66);
    header.setUint8(13, 0x6D);
    header.setUint8(14, 0x74);
    header.setUint8(15, 0x20);
    header.setUint32(16, 16, Endian.little);
    header.setUint16(20, 1, Endian.little);
    header.setUint16(22, channels, Endian.little);
    header.setUint32(24, sampleRate, Endian.little);
    header.setUint32(28, byteRate, Endian.little);
    header.setUint16(32, blockAlign, Endian.little);
    header.setUint16(34, bitsPerSample, Endian.little);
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
    if (outAudio is Map &&
        outAudio['data'] is String &&
        (outAudio['data'] as String).isNotEmpty) {
      return outAudio['data'] as String;
    }
    String? lastFound;
    final outputs = decoded['outputs'];
    if (outputs is List) {
      for (final item in outputs) {
        if (item is Map &&
            item['type'] == 'audio' &&
            item['data'] is String &&
            (item['data'] as String).isNotEmpty) {
          lastFound = item['data'] as String;
        }
      }
    }
    if (lastFound != null) return lastFound;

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
              lastFound = item['data'] as String;
            }
          }
        }
      }
    }
    return lastFound;
  }

  Future<String?> _writeTempWav(Uint8List rawAudioBytes) async {
    if (rawAudioBytes.length < 100) return null;
    try {
      final wavBytes = _wrapPcm24kMonoToWav(rawAudioBytes);
      final dir = await getTemporaryDirectory();
      final path =
          '${dir.path}/wc_google_tts_${DateTime.now().millisecondsSinceEpoch}_${++_tempFileCounter}.wav';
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
    // Never delete persistent cached Shiori Leda WAV clips
    if (path.contains('shiori_leda_cache')) return;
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

  Future<String?> _tryInteractionsTts({
    required HttpClient client,
    required String key,
    required String model,
    required String cleanText,
    required String voiceName,
    required String styleDirection,
  }) async {
    final uri = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/interactions',
    );
    final req = await client.postUrl(uri);
    req.headers.set('Content-Type', 'application/json; charset=utf-8');
    req.headers.set('x-goog-api-key', key);
    req.add(utf8.encode(jsonEncode({
      'model': model,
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
    final resp = await req.close().timeout(const Duration(seconds: 12));
    final body = await utf8.decoder.bind(resp).join();
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      final decoded = jsonDecode(body);
      final b64 = _extractBase64AudioFromInteractions(decoded);
      if (b64 != null && b64.isNotEmpty) {
        final bytes = base64Decode(b64);
        return await _writeTempWav(bytes);
      }
    } else {
      lastStudioDiagnostic = '$model HTTP ${resp.statusCode}';
    }
    return null;
  }

  Future<String?> _tryGenerateContentTts({
    required HttpClient client,
    required String key,
    required String model,
    required String cleanText,
    required String voiceName,
    required String styleDirection,
  }) async {
    final uri = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=${Uri.encodeQueryComponent(key)}',
    );
    final req = await client.postUrl(uri);
    req.headers.set('Content-Type', 'application/json; charset=utf-8');
    req.add(utf8.encode(jsonEncode({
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
    final resp = await req.close().timeout(const Duration(seconds: 12));
    final body = await utf8.decoder.bind(resp).join();
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      final decoded = jsonDecode(body);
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
    } else {
      lastStudioDiagnostic = '$model HTTP ${resp.statusCode}';
    }
    return null;
  }

  static const int _maxLedaCacheBytes = 30 * 1024 * 1024; // 30 MB hard cap

  String _ledaCacheKey(String cleanText, String styleDirection) {
    final norm = '${cleanText.toLowerCase().trim()}|${styleDirection.toLowerCase().trim()}';
    // Deterministic 64-bit FNV-1a hash (hex)
    int h = 0xcbf29ce484222325;
    for (final b in utf8.encode(norm)) {
      h ^= b;
      h = (h * 0x100000001b3) & 0x7fffffffffffffff;
    }
    return 'leda_${h.toRadixString(16).padLeft(16, '0')}.wav';
  }

  Future<Directory?> _ledaCacheDir() async {
    try {
      final base = await getApplicationSupportDirectory();
      final dir = Directory('${base.path}/shiori_leda_cache');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return dir;
    } catch (_) {
      return null;
    }
  }

  Future<String?> _lookupCachedLedaWav(String cleanText, String styleDirection) async {
    try {
      final dir = await _ledaCacheDir();
      if (dir == null) return null;
      final file = File('${dir.path}/${_ledaCacheKey(cleanText, styleDirection)}');
      if (await file.exists() && await file.length() > 44) {
        return file.path;
      }
    } catch (_) {}
    return null;
  }

  Future<String?> _storeCachedLedaWav(
    String tempWavPath,
    String cleanText,
    String styleDirection,
  ) async {
    try {
      final dir = await _ledaCacheDir();
      if (dir == null) return tempWavPath;
      final dest = File('${dir.path}/${_ledaCacheKey(cleanText, styleDirection)}');
      await File(tempWavPath).copy(dest.path);
      unawaited(_deleteTempFile(tempWavPath));
      unawaited(_pruneLedaCache(dir));
      return dest.path;
    } catch (_) {
      return tempWavPath;
    }
  }

  Future<void> _pruneLedaCache(Directory dir) async {
    try {
      final entries = <({File file, int size, DateTime modified})>[];
      int totalBytes = 0;
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        final stat = await entity.stat();
        totalBytes += stat.size;
        entries.add((file: entity, size: stat.size, modified: stat.modified));
      }
      if (totalBytes <= _maxLedaCacheBytes) return;
      entries.sort((a, b) => a.modified.compareTo(b.modified)); // oldest first
      for (final e in entries) {
        if (totalBytes <= _maxLedaCacheBytes) break;
        try {
          await e.file.delete();
          totalBytes -= e.size;
        } catch (_) {}
      }
    } catch (_) {}
  }

  Future<String?> _synthesizeGoogleShioriWav({
    required String apiKey,
    required String text,
    required String styleDirection,
  }) async {
    final cleanText = _sanitizeForSpeech(text);
    if (cleanText.isEmpty) return null;
    // 1. Prefer Google Cloud Chirp 3: HD (1M chars/mo free, hard-stopped at 900k)
    if (_cloudTtsApiKey.isNotEmpty) {
      final chirpWav = await _tryCloudChirp3LedaWav(
        cleanText: cleanText,
        styleDirection: styleDirection,
      );
      if (chirpWav != null) return chirpWav;
      if (!isCloudTtsUnderSafeCap) return null;
    }
    // 2. Serve locally cached Gemini Leda clip immediately (0 API calls, works offline & during 429 cooldown)
    final cached = await _lookupCachedLedaWav(cleanText, styleDirection);
    if (cached != null) return cached;
    if (!_canUseGoogleTts(apiKey)) return null;
    final key = apiKey.trim();
    if (key.isEmpty) return null;

    final routes = <int>[
      _preferredGoogleRoute,
      for (final r in [0, 1, 2])
        if (r != _preferredGoogleRoute) r,
    ];

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      for (final route in routes) {
        try {
          String? wav;
          if (route == 0) {
            wav = await _tryInteractionsTts(
              client: client,
              key: key,
              model: 'gemini-3.8-flash-lite-tts',
              cleanText: cleanText,
              voiceName: _shioriGoogleVoice,
              styleDirection: styleDirection,
            );
          } else if (route == 1) {
            wav = await _tryInteractionsTts(
              client: client,
              key: key,
              model: 'gemini-3.8-flash-tts',
              cleanText: cleanText,
              voiceName: _shioriGoogleVoice,
              styleDirection: styleDirection,
            );
          } else {
            wav = await _tryGenerateContentTts(
              client: client,
              key: key,
              model: 'gemini-2.5-flash-preview-tts',
              cleanText: cleanText,
              voiceName: _shioriGoogleVoice,
              styleDirection: styleDirection,
            );
          }
          if (wav != null) {
            _preferredGoogleRoute = route;
            _googleCooldownUntil = null;
            lastStudioDiagnostic = null;
            return await _storeCachedLedaWav(wav, cleanText, styleDirection);
          }
        } catch (e) {
          lastStudioDiagnostic = e.toString();
        }
      }
      _googleCooldownUntil = DateTime.now().add(const Duration(minutes: 5));
      return null;
    } finally {
      client.close(force: true);
    }
  }

  Future<bool> _playWavFile({
    required String wavPath,
    required int token,
    double volume = 1.0,
    double playbackRate = 1.0,
    VoidCallback? onPlaybackStart,
  }) async {
    if (token != _sessionToken) {
      await _deleteTempFile(wavPath);
      return false;
    }

    int wavSize = 0;
    try {
      wavSize = await File(wavPath).length();
    } catch (_) {}
    if (wavSize <= 44) {
      await _deleteTempFile(wavPath);
      return false;
    }
    final estSeconds = ((wavSize - 44) / 48000.0).ceil();
    final safeTimeoutSec = (estSeconds + 5).clamp(6, 75);

    final completer = Completer<void>();
    _studioCompleter = completer;
    _studioEverStartedPlaying = false;
    try {
      await _studioPlayer.stop();
      await _studioPlayer.setReleaseMode(ReleaseMode.stop);
      await _studioPlayer.setVolume(volume.clamp(0.5, 1.0));
      _pendingPlaybackStart = onPlaybackStart;
      await _studioPlayer.play(DeviceFileSource(wavPath, mimeType: 'audio/wav'));

      final clampedRate = playbackRate.clamp(0.75, 1.35);
      if ((clampedRate - 1.0).abs() > 0.04) {
        try {
          await _studioPlayer.setPlaybackRate(clampedRate);
        } catch (_) {}
      }

      await Future.delayed(const Duration(milliseconds: 350));
      if (token != _sessionToken) return false;
      if (!completer.isCompleted &&
          !_studioEverStartedPlaying &&
          _studioPlayer.state != PlayerState.playing) {
        await Future.delayed(const Duration(milliseconds: 450));
        if (!completer.isCompleted &&
            !_studioEverStartedPlaying &&
            _studioPlayer.state != PlayerState.playing) {
          _completeStudioPlayback();
          return false;
        }
      }

      await completer.future.timeout(
        Duration(seconds: safeTimeoutSec),
        onTimeout: () => _completeStudioPlayback(),
      );
      return true;
    } catch (e) {
      lastStudioDiagnostic = 'AudioPlayer: $e';
      _completeStudioPlayback();
      return false;
    } finally {
      await _deleteTempFile(wavPath);
    }
  }

  /// Live diagnostic test for Shiori's active voice engine (Google Leda, Kokoro, or Device).
  Future<String> testShioriVoice({
    required String apiKey,
    required String shioriEngine,
    required int shioriKokoroSid,
  }) async {
    const sample =
        'Hey! Welcome back to the studio. Let us make today\'s chapter unforgettable!';
    if (shioriEngine == 'kokoro') {
      if (!kokoro.isInstalled) {
        return 'Download the Kokoro Offline Voice Pack below first to use Kokoro for Shiori.';
      }
      await speakAsShiori(
        text: sample,
        moodTag: 'happy',
        shioriEngine: 'kokoro',
        shioriKokoroSid: shioriKokoroSid,
      );
      return 'Played Shiori with Kokoro Offline (${KokoroVoiceService.speakerLabelForSid(shioriKokoroSid)})!';
    }
    if (shioriEngine == 'device') {
      await speakAsShiori(
        text: sample,
        moodTag: 'happy',
        shioriEngine: 'device',
      );
      return 'Played Shiori using your device\'s built-in TTS.';
    }

    // Default: Google Studio TTS (Leda)
    final key = apiKey.trim();
    if (hasCloudTtsKey) {
      if (!isCloudTtsUnderSafeCap) {
        return 'Monthly free safety cap reached (900k chars). Using Kokoro Offline until next month.';
      }
      await stop();
      final token = ++_sessionToken;
      shioriSpeakingNotifier.value = true;
      try {
        final wavPath = await _tryCloudChirp3LedaWav(
          cleanText: sample,
          styleDirection: _shioriStyleForMood('happy'),
        );
        if (wavPath != null) {
          final ok = await _playWavFile(wavPath: wavPath, token: token);
          if (ok) {
            final usedK = (cloudTtsCharsUsedThisMonth / 1000).toStringAsFixed(1);
            return 'Google Cloud Chirp 3: HD (Leda) active! ($usedK / 900k chars this month)';
          }
          return 'Chirp 3 audio downloaded, but playback failed.';
        }
        return lastStudioDiagnostic ?? 'Cloud Chirp 3 TTS failed — check your API key.';
      } finally {
        if (token == _sessionToken) shioriSpeakingNotifier.value = false;
      }
    }
    if (key.isEmpty) {
      await speakAsShiori(
        text: sample,
        moodTag: 'happy',
        shioriEngine: kokoro.isInstalled ? 'kokoro' : 'device',
        shioriKokoroSid: shioriKokoroSid,
      );
      return 'No Gemini API key set — played fallback voice. Add a free key in Craft AI Settings for Google Leda.';
    }
    _googleCooldownUntil = null;
    lastStudioDiagnostic = null;
    await stop();
    final token = ++_sessionToken;
    shioriSpeakingNotifier.value = true;
    try {
      final wavPath = await _synthesizeGoogleShioriWav(
        apiKey: key,
        text: sample,
        styleDirection: _shioriStyleForMood('happy'),
      );
      if (wavPath != null) {
        final ok = await _playWavFile(wavPath: wavPath, token: token);
        if (ok) {
          const routeNames = [
            'gemini-3.8-flash-lite-tts',
            'gemini-3.8-flash-tts',
            'gemini-2.5-flash-preview-tts',
          ];
          final used = routeNames[_preferredGoogleRoute.clamp(0, 2)];
          return 'Google Studio Voice (Leda) active via $used!';
        }
        final err = lastStudioDiagnostic ?? 'AudioPlayer did not start';
        return 'Google audio downloaded, but playback failed ($err).';
      }
      final err = lastStudioDiagnostic ?? 'Unknown API error';
      if (err.contains('429')) {
        _googleCooldownUntil = DateTime.now().add(const Duration(minutes: 5));
        return 'Google TTS quota limit reached (HTTP 429). Tap "Kokoro Offline" above for unlimited consistent Shiori voice!';
      }
      return 'Google TTS unavailable ($err). Tap "Kokoro Offline" above for reliable offline voice.';
    } finally {
      if (token == _sessionToken) {
        shioriSpeakingNotifier.value = false;
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Device Offline Voice Discovery (Fallback when Kokoro isn't downloaded)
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

  /// Speaks Shiori's reply using the user's selected Shiori voice engine:
  /// - `'google'` (default): Google Studio Neural TTS (`Leda`, Japanese-teen anime style)
  ///   with fallback to Kokoro (if installed) or on-device TTS.
  /// - `'kokoro'`: Offline Kokoro-82M (`shioriKokoroSid`, default `39` = `jf_nezumi`).
  /// - `'device'`: Built-in device TTS.
  Future<void> speakAsShiori({
    required String text,
    String moodTag = 'idle',
    String apiKey = '',
    String shioriEngine = 'google',
    int shioriKokoroSid = 39,
    VoidCallback? onPlaybackStart,
  }) async {
    bool notifiedStart = false;
    void fireStartOnce() {
      if (notifiedStart) return;
      notifiedStart = true;
      onPlaybackStart?.call();
    }
    final cleaned = _sanitizeForSpeech(text);
    if (cleaned.isEmpty) return;

    await stop();
    final token = ++_sessionToken;
    shioriSpeakingNotifier.value = true;

    try {
      // 1. Google Studio TTS (Leda) when selected and API key available
      if (shioriEngine == 'google' && ((hasCloudTtsKey && isCloudTtsUnderSafeCap) || _canUseGoogleTts(apiKey))) {
        final googleChunks = _splitIntoBreathChunks(cleaned, maxChars: 340);
        if (googleChunks.isNotEmpty) {
          final style = _shioriStyleForMood(moodTag);
          Future<String?>? pendingWav = _synthesizeGoogleShioriWav(
            apiKey: apiKey,
            text: googleChunks[0],
            styleDirection: style,
          );
          bool playedAny = false;
          for (int i = 0; i < googleChunks.length; i++) {
            if (token != _sessionToken) return;
            final wavPath = await pendingWav;
            if (token != _sessionToken) {
              await _deleteTempFile(wavPath);
              return;
            }
            if (i + 1 < googleChunks.length && wavPath != null) {
              pendingWav = _synthesizeGoogleShioriWav(
                apiKey: apiKey,
                text: googleChunks[i + 1],
                styleDirection: style,
              );
            } else {
              pendingWav = null;
            }
            if (wavPath != null) {
              final ok = await _playWavFile(wavPath: wavPath, token: token, onPlaybackStart: fireStartOnce);
              if (ok) {
                playedAny = true;
                if (token != _sessionToken) return;
                if (i + 1 < googleChunks.length) {
                  await Future.delayed(const Duration(milliseconds: 90));
                }
                continue;
              }
            }
            if (!playedAny) break;
          }
          if (playedAny) return;
        }
      }

      // 2. Kokoro Offline Neural Voice (when chosen OR as offline fallback for Google)
      if (shioriEngine != 'device' && kokoro.isInstalled) {
        final kChunks = _splitIntoBreathChunks(cleaned, maxChars: 115);
        if (kChunks.isNotEmpty) {
          Future<String?>? pendingWav = _synthesizeKokoroWav(
            text: kChunks[0],
            sid: shioriKokoroSid,
            speed: 1.05,
          );
          bool playedAny = false;
          for (int i = 0; i < kChunks.length; i++) {
            if (token != _sessionToken) return;
            final wavPath = await pendingWav;
            if (token != _sessionToken) {
              await _deleteTempFile(wavPath);
              return;
            }
            if (i + 1 < kChunks.length && wavPath != null) {
              pendingWav = _synthesizeKokoroWav(
                text: kChunks[i + 1],
                sid: shioriKokoroSid,
                speed: 1.05,
              );
            } else {
              pendingWav = null;
            }
            if (wavPath != null) {
              final ok = await _playWavFile(wavPath: wavPath, token: token, onPlaybackStart: fireStartOnce);
              if (ok) {
                playedAny = true;
                if (token != _sessionToken) return;
                if (i + 1 < kChunks.length) {
                  await Future.delayed(const Duration(milliseconds: 80));
                }
                continue;
              }
            }
            if (!playedAny) break;
          }
          if (playedAny) return;
        }
      }

      // 3. Built-in device TTS fallback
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
          fireStartOnce();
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
    int? narratorKokoroSid,
  }) async {
    final cleaned = text.replaceAll(inlineImageTokenRegex, '').trim();
    if (cleaned.isEmpty) return;

    await stop();
    final token = ++_sessionToken;
    if (narratorKokoroSid != null) setNarratorKokoroSid(narratorKokoroSid);
    await kokoro.refreshStatus();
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
      isKokoroVoice: kokoro.isInstalled,
      currentSpeaker: kokoro.isInstalled ? 'Kokoro Voice Director' : 'Voice Director',
      currentEmotion: TtsEmotion.warm,
      statusMessage: kokoro.isInstalled
          ? 'Casting Kokoro offline neural voices...'
          : 'Analyzing dialogue & breath pacing...',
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
        isKokoroVoice: false,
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

  /// Splits long narration/dialogue segments into ~170-char sentence chunks
  /// for Kokoro-82M so chunk 0 synthesizes in ~250-450ms and chunk i+1
  /// synthesizes in the background while chunk i plays (zero dead air).
  List<TtsVoiceSegment> _expandForFastKokoro(List<TtsVoiceSegment> raw) {
    final out = <TtsVoiceSegment>[];
    for (final seg in raw) {
      final clean = _sanitizeForSpeech(seg.text);
      if (clean.isEmpty) continue;
      if (clean.length <= 105) {
        out.add(seg);
        continue;
      }
      final chunks = _splitIntoBreathChunks(clean, maxChars: 95);
      for (final c in chunks) {
        final t = c.trim();
        if (t.isEmpty) continue;
        out.add(TtsVoiceSegment(
          speaker: seg.speaker,
          gender: seg.gender,
          ageGroup: seg.ageGroup,
          emotion: seg.emotion,
          text: t,
        ));
      }
    }
    return out;
  }

  /// Live Contextual Voice AI for the EPUB Viewer:
  /// Uses offline Kokoro-82M neural voices (when downloaded) with sub-second
  /// startup, sentence-level lookahead synthesis, compact index-only AI emotion
  /// direction, and per-page analysis caching — falling back seamlessly to
  /// on-device `flutter_tts` when Kokoro is not downloaded.
  Future<void> playLivePageStream({
    required String text,
    required String apiKey,
    required NovelProject novel,
    required StoryNode? node,
    String preferredModel = '',
    String? languageCode,
    int? narratorKokoroSid,
    String appVoiceEngine = 'kokoro',
    bool aiSpeakerDetectionEnabled = true,
    VoidCallback? onPageFinished,
  }) async {
    final cleaned = text.replaceAll(inlineImageTokenRegex, '').trim();
    if (cleaned.isEmpty) return;

    await stop();
    final token = ++_sessionToken;
    if (narratorKokoroSid != null) setNarratorKokoroSid(narratorKokoroSid);

    // Parallelize status check, Kokoro warm-up, and device voice loading
    final initTasks = <Future<void>>[];
    if (!kokoro.isInstalled) {
      initTasks.add(kokoro.refreshStatus());
    }
    if (_voices.isEmpty) {
      initTasks.add(loadVoices());
    }
    if (initTasks.isNotEmpty) {
      await Future.wait(initTasks);
    }
    if (token != _sessionToken) return;

    final useCloudGoogle = appVoiceEngine == 'google' &&
        hasCloudTtsKey &&
        _cloudTtsCharsUsedMonth < maxCloudTtsCharsPerMonth;
    final useKokoro = !useCloudGoogle && kokoro.isInstalled;
    if (useKokoro && !kokoro.isWorkerReady) {
      // Boot ONNX worker concurrently while Window 0 speaker tagging runs!
      unawaited(kokoro.warmUp());
    }

    _loreVoiceOverrides.clear();
    for (final entry in novel.loreEntries) {
      if (entry.category == 'Character' && entry.kokoroVoiceSid != null) {
        final key = entry.name.trim().toLowerCase();
        if (key.isNotEmpty) {
          _loreVoiceOverrides[key] = entry.kokoroVoiceSid!;
          // Also map first name for short dialogue tags (e.g. "Aarav" -> "Aarav Sen")
          final firstWord = key.split(RegExp(r'\s+')).first;
          if (firstWord.length >= 3) {
            _loreVoiceOverrides.putIfAbsent(firstWord, () => entry.kokoroVoiceSid!);
          }
        }
      }
    }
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

    final hasApiKey = aiSpeakerDetectionEnabled && apiKey.trim().isNotEmpty;
    final pageCacheKey = Object.hash(novel.id, cleaned);
    final cachedPageSegments = _pageAnalysisCache[pageCacheKey];

    Future<List<TtsVoiceSegment>> analyzeWindow(
      String windowText,
      String prevCtx, {
      Duration timeout = const Duration(milliseconds: 4500),
    }) async {
      if (hasApiKey) {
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
            timeout: timeout,
            speakerOnly: useKokoro,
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
      isAnalyzingNext: cachedPageSegments == null,
      isKokoroVoice: useKokoro,
      currentSpeaker: useCloudGoogle
          ? 'Google Cloud TTS'
          : (useKokoro ? 'Kokoro Voice AI' : 'Live Voice AI'),
      currentVoiceBadge: useCloudGoogle
          ? 'Chirp 3: HD Cast'
          : (useKokoro ? 'Kokoro Offline Cast' : 'Reading Page Context'),
      currentEmotion: TtsEmotion.neutral,
      statusMessage: cachedPageSegments != null
          ? 'Instant replay ready...'
          : (useCloudGoogle
              ? 'Preparing Google Cloud TTS...'
              : (useKokoro
                  ? (hasApiKey
                      ? 'Tagging speakers & warming Kokoro...'
                      : 'Warming Kokoro offline...')
                  : 'Preparing voices...')),
    );

    // Helper to play a list of segments with a 3-chunk rolling Kokoro lookahead
    // buffer so short headings never stall waiting for the next paragraph.
    Future<bool> playSegmentsBatch(
      List<TtsVoiceSegment> rawSegments, {
      required int windowDisplayIndex,
      required int totalDisplayCount,
      required bool hasNextWindow,
    }) async {
      final segments = useKokoro ? _expandForFastKokoro(rawSegments) : rawSegments;
      if (segments.isEmpty) return true;

      final Map<int, Future<String?>> wavQueue = {};
      String cloudVoiceFor(TtsVoiceSegment s, CharacterVoiceProfile? prof) {
        final isNarr = s.speaker.trim().toLowerCase() == 'narrator' || prof == null;
        if (isNarr) return cloudVoiceForKokoroSid(_narratorKokoroSid);
        if (prof.kokoroSid != null) return cloudVoiceForKokoroSid(prof.kokoroSid!);
        if (prof.gender == CharacterGender.female) return 'en-US-Chirp3-HD-Aoede';
        if (prof.gender == CharacterGender.male) return 'en-US-Chirp3-HD-Charon';
        return 'en-US-Chirp3-HD-Orus';
      }

      void scheduleChunk(int idx) {
        if (idx >= segments.length || wavQueue.containsKey(idx)) return;
        final s = segments[idx];
        final prof =
            _characterProfiles[s.speaker.trim().toLowerCase()] ??
                _characterProfiles['narrator'];
        if (useCloudGoogle) {
          final vName = cloudVoiceFor(s, prof);
          wavQueue[idx] = _tryCloudChirp3LedaWav(
            cleanText: _sanitizeForSpeech(s.text),
            styleDirection: s.emotion.name,
            voiceName: vName,
          );
          return;
        }
        if (!useKokoro) return;
        // Steady, snappy speed on Kokoro (no emotion-driven speed swings)
        final spd = (1.0 + _baseRateOffset * 1.3).clamp(0.84, 1.36);
        wavQueue[idx] = _synthesizeKokoroWav(
          text: s.text,
          sid: prof?.kokoroSid ?? _narratorKokoroSid,
          speed: spd,
        );
      }

      // Prime first chunks into the background worker immediately
      if (useKokoro) {
        for (int k = 0; k < 3 && k < segments.length; k++) {
          scheduleChunk(k);
        }
      } else if (useCloudGoogle) {
        for (int k = 0; k < 2 && k < segments.length; k++) {
          scheduleChunk(k);
        }
      }

      for (int sIdx = 0; sIdx < segments.length; sIdx++) {
        if (token != _sessionToken) return false;
        final seg = segments[sIdx];
        final spkKey = seg.speaker.trim().toLowerCase();
        final profile =
            _characterProfiles[spkKey] ?? _characterProfiles['narrator'];
        final isNarrator = spkKey == 'narrator' || profile == null;

        bool playedWithKokoro = false;
        final pending = wavQueue.remove(sIdx);
        if (pending != null) {
          final wavPath = await pending;
          if (token != _sessionToken) {
            await _deleteTempFile(wavPath);
            return false;
          }
          // Keep chunks queued ahead
          if (useKokoro && wavPath != null) {
            scheduleChunk(sIdx + 1);
            scheduleChunk(sIdx + 2);
            scheduleChunk(sIdx + 3);
          } else if (useCloudGoogle && wavPath != null) {
            scheduleChunk(sIdx + 1);
            scheduleChunk(sIdx + 2);
          }

          if (wavPath != null) {
            final sid = profile?.kokoroSid ?? _narratorKokoroSid;
            final vLabel = useCloudGoogle
                ? 'Google Chirp 3 HD'
                : KokoroVoiceService.speakerLabelForSid(sid);
            stateNotifier.value = TtsPlaybackState(
              isPlaying: true,
              isPreparing: false,
              aiMultiVoiceEnabled: true,
              isLiveContextMode: true,
              isAnalyzingNext: hasNextWindow,
              isKokoroVoice: useKokoro,
              currentIndex: windowDisplayIndex,
              totalSegments: totalDisplayCount,
              currentSpeaker: seg.speaker,
              currentVoiceBadge: '${profile?.badgeLabel ?? "Constant Narrator"} · $vLabel',
              currentEmotion: useKokoro ? TtsEmotion.neutral : seg.emotion,
              currentSnippet: _sanitizeForSpeech(seg.text),
            );
            playedWithKokoro = await _playWavFile(
              wavPath: wavPath,
              token: token,
              volume: useKokoro ? 1.0 : seg.emotion.volume,
            );
          }
        }

        if (!playedWithKokoro) {
          if (token != _sessionToken) return false;
          await _speakSegmentDeviceFallback(
            token: token,
            seg: seg,
            profile: profile,
            isNarrator: isNarrator,
            currentIndex: windowDisplayIndex,
            totalCount: totalDisplayCount,
            aiMultiVoice: true,
            isLiveContextMode: true,
            isAnalyzingNext: hasNextWindow,
          );
        }

        if (token != _sessionToken) return false;
        final pauseMs = (playedWithKokoro && useKokoro)
            ? 60
            : (playedWithKokoro ? 90 : seg.emotion.pauseMs);
        await Future.delayed(Duration(milliseconds: pauseMs));
      }
      return true;
    }

    if (cachedPageSegments != null && cachedPageSegments.isNotEmpty) {
      _assignVoices(cachedPageSegments, preserveExistingCast: true);
      final completed = await playSegmentsBatch(
        cachedPageSegments,
        windowDisplayIndex: 1,
        totalDisplayCount: 1,
        hasNextWindow: false,
      );
      if (!completed || token != _sessionToken) return;
    } else {
      String rollingContext = '';
      // Tight 2.6s budget for Window 0 so playback starts fast even on slow networks;
      // subsequent windows run concurrently with a full 4.5s budget while Window 0 plays!
      Future<List<TtsVoiceSegment>>? pendingNext = analyzeWindow(
        windows[0],
        rollingContext,
        timeout: const Duration(milliseconds: 1800),
      );

      final allDirectedForCache = <TtsVoiceSegment>[];

      for (int w = 0; w < windows.length; w++) {
        if (token != _sessionToken) return;
        final segments = await pendingNext!;
        if (token != _sessionToken) return;

        allDirectedForCache.addAll(segments);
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

        final completed = await playSegmentsBatch(
          segments,
          windowDisplayIndex: w + 1,
          totalDisplayCount: windows.length,
          hasNextWindow: hasNext,
        );
        if (!completed || token != _sessionToken) return;
      }

      if (allDirectedForCache.isNotEmpty) {
        if (_pageAnalysisCache.length >= 12) {
          _pageAnalysisCache.remove(_pageAnalysisCache.keys.first);
        }
        _pageAnalysisCache[pageCacheKey] = allDirectedForCache;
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

    _speakerVoiceIndex.putIfAbsent('narrator', () => 0);
    _characterProfiles.putIfAbsent('narrator', () => CharacterVoiceProfile(
      speaker: 'Narrator',
      gender: CharacterGender.neutral,
      ageGroup: CharacterAgeGroup.adult,
      voice: narratorVoice,
      kokoroSid: _narratorKokoroSid,
      basePitch: 0.98,
      rateDelta: 0.0,
    ));

    for (final seg in segments) {
      final key = seg.speaker.trim().toLowerCase();
      if (key.isEmpty || key == 'narrator') continue;
      if (_characterProfiles.containsKey(key)) {
        final overrideSid = _loreVoiceOverrides[key] ??
            _loreVoiceOverrides[key.split(RegExp(r'\s+')).first];
        final existingProf = _characterProfiles[key]!;
        if (overrideSid != null && existingProf.kokoroSid != overrideSid) {
          _characterProfiles[key] = CharacterVoiceProfile(
            speaker: existingProf.speaker,
            gender: existingProf.gender,
            ageGroup: existingProf.ageGroup,
            voice: existingProf.voice,
            kokoroSid: overrideSid,
            basePitch: existingProf.basePitch,
            rateDelta: existingProf.rateDelta,
          );
        }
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

      final overrideSid = _loreVoiceOverrides[key] ??
          _loreVoiceOverrides[key.split(RegExp(r'\s+')).first];
      final kokoroSid = overrideSid ??
          _pickKokoroSidForCharacter(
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
        kokoroSid: kokoroSid,
        basePitch: pitch,
        rateDelta: rateDelta,
      );
    }
  }

  Future<void> _runQueue(int token, {required bool aiMultiVoice}) async {
    final useKokoro = kokoro.isInstalled;
    if (useKokoro && _queue.isNotEmpty) {
      final expanded = _expandForFastKokoro(_queue);
      _queue
        ..clear()
        ..addAll(expanded);
    }

    Future<String?>? prefetchedWav;
    if (useKokoro && _queue.isNotEmpty) {
      final firstSeg = _queue[0];
      final firstProfile =
          _characterProfiles[firstSeg.speaker.trim().toLowerCase()] ??
              _characterProfiles['narrator'];
      final spd = (firstSeg.emotion.kokoroSpeedFactor + _baseRateOffset * 1.3)
          .clamp(0.78, 1.32);
      prefetchedWav = _synthesizeKokoroWav(
        text: firstSeg.text,
        sid: firstProfile?.kokoroSid ?? _narratorKokoroSid,
        speed: spd,
      );
    }

    for (int i = 0; i < _queue.length; i++) {
      if (token != _sessionToken) return;
      final seg = _queue[i];
      final spkKey = seg.speaker.trim().toLowerCase();
      final profile = _characterProfiles[spkKey] ?? _characterProfiles['narrator'];
      final isNarrator = spkKey == 'narrator' || profile == null;

      bool playedWithKokoro = false;
      if (prefetchedWav != null) {
        final wavPath = await prefetchedWav;
        if (token != _sessionToken) {
          await _deleteTempFile(wavPath);
          return;
        }
        if (i + 1 < _queue.length && wavPath != null && useKokoro) {
          final nextSeg = _queue[i + 1];
          final nextProfile =
              _characterProfiles[nextSeg.speaker.trim().toLowerCase()] ??
                  _characterProfiles['narrator'];
          final nextSpd =
              (nextSeg.emotion.kokoroSpeedFactor + _baseRateOffset * 1.3)
                  .clamp(0.78, 1.32);
          prefetchedWav = _synthesizeKokoroWav(
            text: nextSeg.text,
            sid: nextProfile?.kokoroSid ?? _narratorKokoroSid,
            speed: nextSpd,
          );
        } else {
          prefetchedWav = null;
        }

        if (wavPath != null) {
          final sid = profile?.kokoroSid ?? _narratorKokoroSid;
          final vLabel = KokoroVoiceService.speakerLabelForSid(sid);
          stateNotifier.value = TtsPlaybackState(
            isPlaying: true,
            isPreparing: false,
            aiMultiVoiceEnabled: aiMultiVoice,
            isLiveContextMode: stateNotifier.value.isLiveContextMode,
            isAnalyzingNext: stateNotifier.value.isAnalyzingNext,
            isKokoroVoice: true,
            currentIndex: i + 1,
            totalSegments: _queue.length,
            currentSpeaker: seg.speaker,
            currentVoiceBadge: '${profile?.badgeLabel ?? "Constant Narrator"} · $vLabel',
            currentEmotion: seg.emotion,
            currentSnippet: _sanitizeForSpeech(seg.text),
          );
          playedWithKokoro = await _playWavFile(
            wavPath: wavPath,
            token: token,
            volume: seg.emotion.volume,
          );
        }
      }

      if (!playedWithKokoro) {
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
      final pauseMs = playedWithKokoro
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
    _studioStateSub?.cancel();
    _studioPlayer.dispose();
    kokoro.dispose();
    if (!Platform.isLinux) {
      _tts.stop();
    }
    unawaited(_cleanupAllTempFiles());
    shioriSpeakingNotifier.dispose();
    stateNotifier.dispose();
  }
}
