import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa_onnx;

class KokoroVoicePreset {
  final int sid;
  final String id;
  final String label;
  final String subtitle;

  const KokoroVoicePreset(this.sid, this.id, this.label, this.subtitle);
}

class KokoroPackState {
  final bool isInstalled;
  final bool isDownloading;
  final bool isExtracting;
  final double progress;
  final String statusText;
  final String? error;
  final int installedSizeMb;

  const KokoroPackState({
    this.isInstalled = false,
    this.isDownloading = false,
    this.isExtracting = false,
    this.progress = 0.0,
    this.statusText = 'Not downloaded (~126 MB · 53 offline voices)',
    this.error,
    this.installedSizeMb = 0,
  });

  bool get isBusy => isDownloading || isExtracting;
}

class _KokoroWorkerRequest {
  final int id;
  final String text;
  final int sid;
  final double speed;
  final String wavPath;
  final SendPort replyPort;

  const _KokoroWorkerRequest({
    required this.id,
    required this.text,
    required this.sid,
    required this.speed,
    required this.wavPath,
    required this.replyPort,
  });
}

class _KokoroWorkerInit {
  final SendPort mainPort;
  final String modelDir;

  const _KokoroWorkerInit(this.mainPort, this.modelDir);
}

void _kokoroWorkerMain(_KokoroWorkerInit init) {
  final receivePort = ReceivePort();
  sherpa_onnx.OfflineTts? tts;
  try {
    sherpa_onnx.initBindings();
    final dir = init.modelDir;
    final modelFile = File('$dir/model.int8.onnx').existsSync()
        ? '$dir/model.int8.onnx'
        : '$dir/model.onnx';
    final lexicons = <String>[
      if (File('$dir/lexicon-us-en.txt').existsSync()) '$dir/lexicon-us-en.txt',
      if (File('$dir/lexicon-gb-en.txt').existsSync()) '$dir/lexicon-gb-en.txt',
    ].join(',');

    final config = sherpa_onnx.OfflineTtsConfig(
      model: sherpa_onnx.OfflineTtsModelConfig(
        kokoro: sherpa_onnx.OfflineTtsKokoroModelConfig(
          model: modelFile,
          voices: '$dir/voices.bin',
          tokens: '$dir/tokens.txt',
          dataDir: '$dir/espeak-ng-data',
          lexicon: lexicons,
        ),
        numThreads: Platform.numberOfProcessors.clamp(2, 4),
        debug: false,
        provider: 'cpu',
      ),
      maxNumSentences: 1,
    );
    tts = sherpa_onnx.OfflineTts(config);
    init.mainPort.send(receivePort.sendPort);
  } catch (e) {
    init.mainPort.send('ERR:$e');
    receivePort.close();
    return;
  }

  receivePort.listen((msg) {
    if (msg == 'SHUTDOWN') {
      try {
        tts?.free();
      } catch (_) {}
      receivePort.close();
      return;
    }
    if (msg is _KokoroWorkerRequest) {
      try {
        final audio = tts!.generate(
          text: msg.text,
          sid: msg.sid,
          speed: msg.speed,
        );
        if (audio.samples.isEmpty || audio.sampleRate <= 0) {
          msg.replyPort.send(false);
          return;
        }
        final ok = sherpa_onnx.writeWave(
          filename: msg.wavPath,
          samples: audio.samples,
          sampleRate: audio.sampleRate,
        );
        msg.replyPort.send(ok);
      } catch (_) {
        msg.replyPort.send(false);
      }
    }
  });
}

void _extractTarBz2Isolate(Map<String, String> args) {
  final archivePath = args['archivePath']!;
  final outDirPath = args['outDirPath']!;
  final compressed = File(archivePath).readAsBytesSync();
  final tarBytes = BZip2Decoder().decodeBytes(compressed);
  final archive = TarDecoder().decodeBytes(tarBytes);
  final outRoot = Directory(outDirPath);
  if (!outRoot.existsSync()) {
    outRoot.createSync(recursive: true);
  }
  for (final file in archive) {
    final name = file.name.replaceAll('\\', '/');
    if (name.contains('..')) continue;
    final targetPath = '$outDirPath/$name';
    if (file.isFile) {
      final outFile = File(targetPath);
      outFile.parent.createSync(recursive: true);
      outFile.writeAsBytesSync(file.content as List<int>, flush: false);
    } else {
      Directory(targetPath).createSync(recursive: true);
    }
  }
}

/// Manages the internally-downloaded Kokoro-82M offline neural voice pack
/// (53 voices via sherpa_onnx) with a persistent background worker Isolate
/// so audiobook narration & dialogue synthesis never blocks the UI thread.
class KokoroVoiceService {
  static const String packDownloadUrl =
      'https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/kokoro-int8-multi-lang-v1_0.tar.bz2';
  static const String _packFolderName = 'kokoro-int8-multi-lang-v1_0';

  static const List<KokoroVoicePreset> shioriPresets = [
    KokoroVoicePreset(39, 'jf_nezumi', 'Nezumi (JP)', 'Japanese teen · cute & light'),
    KokoroVoicePreset(37, 'jf_alpha', 'Alpha (JP)', 'Japanese teen · bright & clear'),
    KokoroVoicePreset(38, 'jf_gongitsune', 'Gongitsune (JP)', 'Japanese teen · soft'),
    KokoroVoicePreset(40, 'jf_tebukuro', 'Tebukuro (JP)', 'Japanese teen · gentle'),
    KokoroVoicePreset(10, 'af_sky', 'Sky (EN)', 'Youthful English · airy'),
    KokoroVoicePreset(3, 'af_heart', 'Heart (EN)', 'Warm expressive English'),
  ];

  static const List<KokoroVoicePreset> narratorPresets = [
    KokoroVoicePreset(26, 'bm_george', 'George (UK)', 'Classic British audiobook'),
    KokoroVoicePreset(16, 'am_michael', 'Michael (US)', 'Warm steady American'),
  ];

  static String speakerLabelForSid(int sid) {
    switch (sid) {
      case 1: return 'Aoede';
      case 2: return 'Bella';
      case 3: return 'Heart';
      case 5: return 'Kore';
      case 10: return 'Sky';
      case 14: return 'Fenrir';
      case 15: return 'Liam';
      case 16: return 'Michael';
      case 17: return 'Onyx';
      case 18: return 'Puck';
      case 21: return 'Emma';
      case 26: return 'George';
      case 27: return 'Lewis';
      case 37: return 'Alpha JP';
      case 38: return 'Gongitsune JP';
      case 39: return 'Nezumi JP';
      case 40: return 'Tebukuro JP';
      default: return 'Voice #$sid';
    }
  }

  final ValueNotifier<KokoroPackState> packState =
      ValueNotifier<KokoroPackState>(const KokoroPackState());

  Isolate? _workerIsolate;
  SendPort? _workerSendPort;
  Completer<SendPort?>? _workerBootCompleter;
  int _reqId = 0;
  bool _cancelDownload = false;
  String? _cachedModelDir;

  bool get isInstalled => packState.value.isInstalled;

  Future<Directory> _packRootDir() async {
    final support = await getApplicationSupportDirectory();
    return Directory('${support.path}/kokoro_voice_pack');
  }

  Future<String?> _resolveInstalledModelDir() async {
    final root = await _packRootDir();
    final direct = Directory('${root.path}/$_packFolderName');
    if (await _hasRequiredFiles(direct)) return direct.path;
    if (await _hasRequiredFiles(root)) return root.path;
    return null;
  }

  Future<bool> _hasRequiredFiles(Directory dir) async {
    if (!await dir.exists()) return false;
    final hasModel = await File('${dir.path}/model.int8.onnx').exists() ||
        await File('${dir.path}/model.onnx').exists();
    final hasVoices = await File('${dir.path}/voices.bin').exists();
    final hasTokens = await File('${dir.path}/tokens.txt').exists();
    final hasEspeak = await Directory('${dir.path}/espeak-ng-data').exists();
    return hasModel && hasVoices && hasTokens && hasEspeak;
  }

  Future<int> _computeFolderSizeMb(Directory dir) async {
    int total = 0;
    try {
      await for (final entity in dir.list(recursive: true, followLinks: false)) {
        if (entity is File) {
          total += await entity.length();
        }
      }
    } catch (_) {}
    return (total / (1024 * 1024)).round();
  }

  Future<void> refreshStatus() async {
    if (packState.value.isBusy) return;
    final dirPath = await _resolveInstalledModelDir();
    _cachedModelDir = dirPath;
    if (dirPath != null) {
      final sizeMb = await _computeFolderSizeMb(Directory(dirPath));
      packState.value = KokoroPackState(
        isInstalled: true,
        progress: 1.0,
        installedSizeMb: sizeMb,
        statusText: 'Installed ($sizeMb MB) · 53 offline voices ready',
      );
    } else {
      packState.value = const KokoroPackState(
        isInstalled: false,
        progress: 0.0,
        statusText: 'Not downloaded (~126 MB · 53 offline voices)',
      );
    }
  }

  void cancelDownload() {
    _cancelDownload = true;
  }

  Future<bool> downloadAndInstallPack() async {
    if (packState.value.isBusy) return false;
    _cancelDownload = false;
    packState.value = const KokoroPackState(
      isDownloading: true,
      progress: 0.01,
      statusText: 'Connecting to Kokoro voice pack server...',
    );

    final tmpDir = await getTemporaryDirectory();
    final archiveFile = File('${tmpDir.path}/kokoro_int8_pack.tar.bz2');
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    IOSink? sink;

    try {
      final req = await client.getUrl(Uri.parse(packDownloadUrl));
      req.followRedirects = true;
      req.maxRedirects = 8;
      final resp = await req.close().timeout(const Duration(seconds: 30));
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw HttpException('Download failed (HTTP ${resp.statusCode})');
      }

      final totalBytes = resp.contentLength > 0 ? resp.contentLength : 132353410;
      if (await archiveFile.exists()) {
        await archiveFile.delete();
      }
      sink = archiveFile.openWrite();

      int received = 0;
      int lastNotifyMs = 0;
      await for (final chunk in resp) {
        if (_cancelDownload) {
          throw Exception('Download cancelled');
        }
        sink.add(chunk);
        received += chunk.length;
        final now = DateTime.now().millisecondsSinceEpoch;
        if (now - lastNotifyMs > 180) {
          lastNotifyMs = now;
          final pct = (received / totalBytes).clamp(0.01, 0.99);
          final recvMb = (received / (1024 * 1024)).toStringAsFixed(1);
          final totMb = (totalBytes / (1024 * 1024)).toStringAsFixed(1);
          packState.value = KokoroPackState(
            isDownloading: true,
            progress: pct * 0.85,
            statusText: 'Downloading Kokoro pack ($recvMb / $totMb MB)...',
          );
        }
      }
      await sink.flush();
      await sink.close();
      sink = null;

      if (_cancelDownload) {
        throw Exception('Download cancelled');
      }

      packState.value = const KokoroPackState(
        isExtracting: true,
        progress: 0.88,
        statusText: 'Extracting 53 neural voices (takes ~10-20s)...',
      );

      await shutdownWorker();
      final rootDir = await _packRootDir();
      if (await rootDir.exists()) {
        await rootDir.delete(recursive: true);
      }
      await rootDir.create(recursive: true);

      await Isolate.run(() => _extractTarBz2Isolate({
            'archivePath': archiveFile.path,
            'outDirPath': rootDir.path,
          }));

      if (await archiveFile.exists()) {
        await archiveFile.delete();
      }

      final installedDir = await _resolveInstalledModelDir();
      if (installedDir == null) {
        throw Exception('Extracted voice pack is incomplete.');
      }
      _cachedModelDir = installedDir;
      final sizeMb = await _computeFolderSizeMb(Directory(installedDir));
      packState.value = KokoroPackState(
        isInstalled: true,
        progress: 1.0,
        installedSizeMb: sizeMb,
        statusText: 'Installed ($sizeMb MB) · 53 offline voices ready',
      );
      return true;
    } catch (e) {
      try {
        await sink?.close();
      } catch (_) {}
      try {
        if (await archiveFile.exists()) await archiveFile.delete();
      } catch (_) {}
      final msg = e.toString().replaceFirst('Exception: ', '');
      packState.value = KokoroPackState(
        isInstalled: false,
        progress: 0.0,
        statusText: 'Not downloaded (~126 MB · 53 offline voices)',
        error: msg,
      );
      return false;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> deletePack() async {
    await shutdownWorker();
    _cachedModelDir = null;
    try {
      final root = await _packRootDir();
      if (await root.exists()) {
        await root.delete(recursive: true);
      }
    } catch (_) {}
    packState.value = const KokoroPackState(
      isInstalled: false,
      progress: 0.0,
      statusText: 'Not downloaded (~126 MB · 53 offline voices)',
    );
  }

  bool get isWorkerReady => _workerSendPort != null;

  /// Silently pre-warms the background Kokoro ONNX worker Isolate so tapping
  /// Play in the Book Reader starts with zero model-load latency.
  Future<void> warmUp() async {
    if (_workerSendPort != null) return;
    if (!isInstalled) {
      await refreshStatus();
      if (!isInstalled) return;
    }
    await _ensureWorker();
  }

  Future<SendPort?> _ensureWorker() async {
    if (_workerSendPort != null) return _workerSendPort;
    if (_workerBootCompleter != null) return _workerBootCompleter!.future;

    final modelDir = _cachedModelDir ?? await _resolveInstalledModelDir();
    if (modelDir == null) return null;
    _cachedModelDir = modelDir;

    final completer = Completer<SendPort?>();
    _workerBootCompleter = completer;

    final handshakePort = ReceivePort();
    try {
      _workerIsolate = await Isolate.spawn(
        _kokoroWorkerMain,
        _KokoroWorkerInit(handshakePort.sendPort, modelDir),
      );
      final first = await handshakePort.first.timeout(const Duration(seconds: 25));
      handshakePort.close();
      if (first is SendPort) {
        _workerSendPort = first;
        if (!completer.isCompleted) completer.complete(first);
        return first;
      }
      if (!completer.isCompleted) completer.complete(null);
      return null;
    } catch (_) {
      handshakePort.close();
      if (!completer.isCompleted) completer.complete(null);
      return null;
    } finally {
      _workerBootCompleter = null;
    }
  }

  /// Synthesizes [text] into [wavPath] using Kokoro-82M speaker [sid] on the
  /// background worker Isolate. Returns true on success.
  Future<bool> synthesizeToWav({
    required String text,
    required int sid,
    required String wavPath,
    double speed = 1.0,
  }) async {
    if (text.trim().isEmpty) return false;
    final port = await _ensureWorker();
    if (port == null) return false;

    final replyPort = ReceivePort();
    try {
      port.send(_KokoroWorkerRequest(
        id: ++_reqId,
        text: text.trim(),
        sid: sid.clamp(0, 52),
        speed: speed.clamp(0.75, 1.35),
        wavPath: wavPath,
        replyPort: replyPort.sendPort,
      ));
      final res = await replyPort.first.timeout(const Duration(seconds: 35));
      return res == true;
    } catch (_) {
      return false;
    } finally {
      replyPort.close();
    }
  }

  Future<void> shutdownWorker() async {
    final port = _workerSendPort;
    _workerSendPort = null;
    if (port != null) {
      try {
        port.send('SHUTDOWN');
      } catch (_) {}
    }
    _workerIsolate?.kill(priority: Isolate.beforeNextEvent);
    _workerIsolate = null;
  }

  void dispose() {
    shutdownWorker();
    packState.dispose();
  }
}
