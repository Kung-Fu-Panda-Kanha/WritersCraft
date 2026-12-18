import 'dart:convert';
import 'dart:io';
import '../models/novel_models.dart';
import 'studio_tts_service.dart';

class InlineAiSuggestion {
  final List<String> words;
  final String nextLine;
  final String? errorMessage;
  final bool needsApiKey;

  const InlineAiSuggestion({
    required this.words,
    required this.nextLine,
    this.errorMessage,
    this.needsApiKey = false,
  });

  bool get hasContent => words.isNotEmpty || nextLine.isNotEmpty;
}

class SlashCommandPreset {
  final String command;
  final String label;
  final String instruction;

  const SlashCommandPreset({
    required this.command,
    required this.label,
    required this.instruction,
  });
}

/// Shared Craft AI engine powering Craft AI Studio, context-aware Live AI
/// continuation, and the in-editor Slash-Command (`/expand`, `/intensify`, etc.)
/// paragraph editor.
class ParagraphPace {
  final int index;
  final int wordCount;
  final double intensity; // 0.0 (calm) -> 1.0 (high tension/action)
  final String preview;
  final String label;

  const ParagraphPace({
    required this.index,
    required this.wordCount,
    required this.intensity,
    required this.preview,
    required this.label,
  });
}

class BetaReaderReport {
  final int totalWords;
  final int dialoguePercent;
  final double avgSentenceWords;
  final Map<String, int> topFillerWords;
  final List<ParagraphPace> paragraphPaces;
  final String pacingVerdict;
  final String? aiCritique;
  final List<String> loreWarnings;

  const BetaReaderReport({
    required this.totalWords,
    required this.dialoguePercent,
    required this.avgSentenceWords,
    required this.topFillerWords,
    required this.paragraphPaces,
    required this.pacingVerdict,
    this.aiCritique,
    this.loreWarnings = const [],
  });
}

class CraftAiService {
  static const List<SlashCommandPreset> slashCommands = [
    SlashCommandPreset(
      command: '/expand',
      label: 'Expand with depth & sensory detail',
      instruction:
          'Expand this passage thoughtfully with richer sensory detail, interiority, and natural pacing while staying completely faithful to the scene, characters, and author voice.',
    ),
    SlashCommandPreset(
      command: '/intensify',
      label: 'Heighten tension & emotional stakes',
      instruction:
          'Intensify this passage: sharpen the dramatic tension, emotional weight, and vividness of every verb and beat without changing the plot facts.',
    ),
    SlashCommandPreset(
      command: '/polish',
      label: 'Smooth rhythm & literary flow',
      instruction:
          'Polish this passage for smoother prose rhythm, sharper word choice, and effortless readability while preserving the exact meaning and author voice.',
    ),
    SlashCommandPreset(
      command: '/tighten',
      label: 'Trim filler & make punchier',
      instruction:
          'Tighten this passage by cutting redundant words and weak modifiers so every sentence hits harder and moves faster.',
    ),
    SlashCommandPreset(
      command: '/poetic',
      label: 'Elevate lyrical imagery & cadence',
      instruction:
          'Rewrite this passage with lyrical, evocative imagery and musical cadence while preserving the core meaning and characters.',
    ),
    SlashCommandPreset(
      command: '/sensory',
      label: 'Add sight, sound, scent & texture',
      instruction:
          'Weave grounded sensory details (sound, light, texture, scent, physical sensation) naturally into this passage so the reader feels inside the room.',
    ),
    SlashCommandPreset(
      command: '/dialogue',
      label: 'Sharpen dialogue & subtext',
      instruction:
          'Rewrite or enrich this passage with natural, subtext-rich dialogue that reflects each character voice and tension.',
    ),
    SlashCommandPreset(
      command: '/continue',
      label: 'Keep original + continue seamlessly',
      instruction:
          'Keep the selected passage intact and seamlessly write 1–2 vivid continuation sentences right after it that follow the exact character, action, and mood.',
    ),
    SlashCommandPreset(
      command: '/fix',
      label: 'Fix grammar & punctuation only',
      instruction:
          'Fix only grammar, spelling, and punctuation errors in this passage. Do not change the style, tone, or phrasing.',
    ),
    SlashCommandPreset(
      command: '/translate',
      label: 'Translate naturally (or /translate to Hindi)',
      instruction:
          'Translate this passage naturally into English (or into Hindi if it is already in English), preserving its literary tone.',
    ),
  ];

  /// Resolves a user slash command (e.g. `/expand`, `/intensify`, `/translate to Urdu`,
  /// or any freeform instruction) into a clear editing directive for Gemini.
  static String resolveSlashInstruction(
    String rawInput, {
    List<Map<String, String>> customCommands = const [],
  }) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) return slashCommands.first.instruction;
    final lower = trimmed.toLowerCase();
    for (final c in customCommands) {
      final cmd = (c['command'] ?? '').toLowerCase();
      final inst = (c['instruction'] ?? '').trim();
      if (cmd.isEmpty || inst.isEmpty) continue;
      if (lower == cmd) return inst;
      if (lower.startsWith('$cmd ')) {
        final extra = trimmed.substring(cmd.length).trim();
        return '$inst Additional user direction: $extra';
      }
    }
    for (final preset in slashCommands) {
      if (lower == preset.command) {
        return preset.instruction;
      }
      if (lower.startsWith('${preset.command} ')) {
        final extra = trimmed.substring(preset.command.length).trim();
        return '${preset.instruction} Additional user direction: $extra';
      }
    }
    final cleaned = trimmed.startsWith('/') ? trimmed.substring(1).trim() : trimmed;
    return 'Apply this exact editing direction to the selected passage: $cleaned';
  }

  static String buildProjectContext({
    NovelProject? novel,
    StoryNode? node,
    bool includeLorebook = true,
  }) {
    final buf = StringBuffer();
    if (novel != null) {
      buf.writeln(
          'Project: "${novel.title}" (${novel.projectType.label} · Genre: ${novel.genre})');
      if (novel.synopsis.trim().isNotEmpty) {
        buf.writeln('Memory / Synopsis: ${novel.synopsis.trim()}');
      }
      if (novel.authorsNote.trim().isNotEmpty) {
        buf.writeln(
            "Author's Note (Style/Steering): ${novel.authorsNote.trim()}");
      }
      if (includeLorebook && novel.loreEntries.isNotEmpty) {
        buf.writeln('\nLorebook (Active Characters & World):');
        for (final l in novel.loreEntries.take(10)) {
          buf.writeln(
              '- [${l.category}] ${l.name}${l.role.isNotEmpty ? " (${l.role})" : ""}: ${l.traits} ${l.backstory}'.trim());
        }
      }
      if (novel.nodes.isNotEmpty) {
        final titles = <String>[];
        void collect(List<StoryNode> list) {
          for (final n in list) {
            if (titles.length < 14) {
              titles.add('${novel.labelForType(n.type)}: ${n.title}');
            }
            collect(n.children);
          }
        }
        collect(novel.nodes);
        buf.writeln('\nOutline: ${titles.join(" -> ")}');
      }
    }

    if (node != null) {
      buf.writeln('\nActive Page: "${node.title}"');
      if (node.povCharacter.trim().isNotEmpty) {
        buf.writeln('POV Character: ${node.povCharacter.trim()}');
      }
      if (node.setting.trim().isNotEmpty) {
        buf.writeln('Setting: ${node.setting.trim()}');
      }
      if (node.notes.trim().isNotEmpty) {
        buf.writeln('Scene Notes: ${node.notes.trim()}');
      }
      final raw = node.plainText.replaceAll(inlineImageTokenRegex, '').trim();
      final excerpt = raw.length > 3500 ? raw.substring(raw.length - 3500) : raw;
      buf.writeln(
          '\n--- CURRENT PAGE TEXT ---\n${excerpt.isEmpty ? "(Blank page)" : excerpt}');
    }
    return buf.toString();
  }

  /// Automatically identifies the AI provider from the pasted API key prefix.
  static String detectProviderName(String apiKey) {
    final k = apiKey.trim();
    if (k.isEmpty) return 'No Key';
    if (k.startsWith('sk-ant-')) return 'Anthropic Claude';
    if (k.startsWith('sk-or-')) return 'OpenRouter';
    if (k.startsWith('gsk_')) return 'Groq (Llama 3.3)';
    if (k.startsWith('xai-')) return 'xAI Grok';
    if (k.startsWith('AIza')) return 'Google Gemini';
    if (k.startsWith('sk-')) return 'OpenAI (ChatGPT)';
    return 'Google Gemini';
  }

  static Future<({String? text, String? error, bool retryable})> _callOpenAiCompatible(
    HttpClient client, {
    required String baseUrl,
    required String apiKey,
    required String model,
    required String prompt,
    bool jsonMode = false,
    Map<String, String> extraHeaders = const {},
  }) async {
    final uri = Uri.parse(baseUrl);
    final req = await client.postUrl(uri).timeout(const Duration(seconds: 10));
    req.headers.set('Content-Type', 'application/json; charset=utf-8');
    req.headers.set('Authorization', 'Bearer $apiKey');
    extraHeaders.forEach((k, v) => req.headers.set(k, v));

    final payload = <String, dynamic>{
      'model': model,
      'messages': [
        {'role': 'user', 'content': prompt},
      ],
      'temperature': 0.65,
      if (jsonMode) 'response_format': {'type': 'json_object'},
    };
    req.add(utf8.encode(jsonEncode(payload)));
    final resp = await req.close().timeout(const Duration(seconds: 14));
    final body = await resp.transform(utf8.decoder).join().timeout(const Duration(seconds: 14));

    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      String msg = 'HTTP ${resp.statusCode}';
      try {
        final err = jsonDecode(body) as Map<String, dynamic>;
        final m = (err['error'] as Map<String, dynamic>?)?['message'] as String? ??
            err['message'] as String?;
        if (m != null && m.isNotEmpty) msg = 'HTTP ${resp.statusCode}: $m';
      } catch (_) {}
      final retryable = resp.statusCode == 404 ||
          resp.statusCode == 429 ||
          resp.statusCode == 503 ||
          resp.statusCode == 400;
      return (text: null, error: msg, retryable: retryable);
    }

    final data = jsonDecode(body) as Map<String, dynamic>;
    final choices = data['choices'] as List<dynamic>? ?? [];
    if (choices.isEmpty) {
      return (text: null, error: 'Empty response from $model', retryable: true);
    }
    final content = ((choices.first as Map<String, dynamic>)['message']
            as Map<String, dynamic>?)?['content'] as String? ??
        '';
    if (content.trim().isEmpty) {
      return (text: null, error: 'Empty text from $model', retryable: true);
    }
    return (text: content.trim(), error: null, retryable: false);
  }

  static Future<({String? text, String? error, bool retryable})> _callAnthropic(
    HttpClient client, {
    required String apiKey,
    required String model,
    required String prompt,
    bool fastInline = false,
  }) async {
    final uri = Uri.parse('https://api.anthropic.com/v1/messages');
    final req = await client.postUrl(uri).timeout(const Duration(seconds: 10));
    req.headers.set('Content-Type', 'application/json; charset=utf-8');
    req.headers.set('x-api-key', apiKey);
    req.headers.set('anthropic-version', '2023-06-01');

    final payload = <String, dynamic>{
      'model': model,
      'max_tokens': fastInline ? 360 : 1200,
      'messages': [
        {'role': 'user', 'content': prompt},
      ],
    };
    req.add(utf8.encode(jsonEncode(payload)));
    final resp = await req.close().timeout(const Duration(seconds: 14));
    final body = await resp.transform(utf8.decoder).join().timeout(const Duration(seconds: 14));

    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      String msg = 'HTTP ${resp.statusCode}';
      try {
        final err = jsonDecode(body) as Map<String, dynamic>;
        final m = (err['error'] as Map<String, dynamic>?)?['message'] as String?;
        if (m != null && m.isNotEmpty) msg = 'HTTP ${resp.statusCode}: $m';
      } catch (_) {}
      final retryable = resp.statusCode == 404 ||
          resp.statusCode == 429 ||
          resp.statusCode == 529 ||
          resp.statusCode == 503;
      return (text: null, error: msg, retryable: retryable);
    }

    final data = jsonDecode(body) as Map<String, dynamic>;
    final blocks = data['content'] as List<dynamic>? ?? [];
    final text = blocks
        .where((b) => (b as Map<String, dynamic>)['type'] == 'text')
        .map((b) => (b as Map<String, dynamic>)['text'] as String? ?? '')
        .join('\n')
        .trim();
    if (text.isEmpty) {
      return (text: null, error: 'Empty response from $model', retryable: true);
    }
    return (text: text, error: null, retryable: false);
  }

  static Future<String> _generateNonGemini({
    required HttpClient client,
    required String apiKey,
    required String prompt,
    required bool fastInline,
  }) async {
    String? lastError;

    // 1. Anthropic Claude (sk-ant-...)
    if (apiKey.startsWith('sk-ant-')) {
      final models = fastInline
          ? const ['claude-3-5-haiku-latest', 'claude-sonnet-4-5', 'claude-3-7-sonnet-latest']
          : const ['claude-sonnet-4-5', 'claude-3-7-sonnet-latest', 'claude-3-5-haiku-latest'];
      for (final m in models) {
        final res = await _callAnthropic(
          client,
          apiKey: apiKey,
          model: m,
          prompt: prompt,
          fastInline: fastInline,
        );
        if (res.text != null) return res.text!;
        lastError = res.error;
        if (!res.retryable) throw Exception(lastError ?? 'Claude request failed.');
      }
      throw Exception(lastError ?? 'Claude models unavailable for this key.');
    }

    // 2. OpenRouter (sk-or-...)
    if (apiKey.startsWith('sk-or-')) {
      final models = fastInline
          ? const ['google/gemini-2.5-flash', 'openai/gpt-4o-mini', 'openrouter/auto']
          : const ['openrouter/auto', 'openai/gpt-4o-mini', 'anthropic/claude-3.5-sonnet'];
      for (final m in models) {
        final res = await _callOpenAiCompatible(
          client,
          baseUrl: 'https://openrouter.ai/api/v1/chat/completions',
          apiKey: apiKey,
          model: m,
          prompt: prompt,
          jsonMode: fastInline,
          extraHeaders: const {'X-Title': "Writer's Craft"},
        );
        if (res.text != null) return res.text!;
        lastError = res.error;
        if (!res.retryable) throw Exception(lastError ?? 'OpenRouter request failed.');
      }
      throw Exception(lastError ?? 'OpenRouter models unavailable for this key.');
    }

    // 3. Groq (gsk_...)
    if (apiKey.startsWith('gsk_')) {
      final models = fastInline
          ? const ['llama-3.1-8b-instant', 'llama-3.3-70b-versatile']
          : const ['llama-3.3-70b-versatile', 'llama-3.1-8b-instant'];
      for (final m in models) {
        final res = await _callOpenAiCompatible(
          client,
          baseUrl: 'https://api.groq.com/openai/v1/chat/completions',
          apiKey: apiKey,
          model: m,
          prompt: prompt,
          jsonMode: fastInline,
        );
        if (res.text != null) return res.text!;
        lastError = res.error;
        if (!res.retryable) throw Exception(lastError ?? 'Groq request failed.');
      }
      throw Exception(lastError ?? 'Groq models unavailable for this key.');
    }

    // 4. xAI Grok (xai-...)
    if (apiKey.startsWith('xai-')) {
      final models = fastInline
          ? const ['grok-3-mini', 'grok-3']
          : const ['grok-3', 'grok-3-mini'];
      for (final m in models) {
        final res = await _callOpenAiCompatible(
          client,
          baseUrl: 'https://api.x.ai/v1/chat/completions',
          apiKey: apiKey,
          model: m,
          prompt: prompt,
          jsonMode: fastInline,
        );
        if (res.text != null) return res.text!;
        lastError = res.error;
        if (!res.retryable) throw Exception(lastError ?? 'xAI Grok request failed.');
      }
      throw Exception(lastError ?? 'xAI Grok models unavailable for this key.');
    }

    // 5. OpenAI / ChatGPT (sk-... / sk-proj-...)
    final models = fastInline
        ? const ['gpt-4o-mini', 'gpt-4.1-mini', 'gpt-4o']
        : const ['gpt-4.1-mini', 'gpt-4o-mini', 'gpt-4o'];
    for (final m in models) {
      final res = await _callOpenAiCompatible(
        client,
        baseUrl: 'https://api.openai.com/v1/chat/completions',
        apiKey: apiKey,
        model: m,
        prompt: prompt,
        jsonMode: fastInline,
      );
      if (res.text != null) return res.text!;
      lastError = res.error;
      if (!res.retryable) throw Exception(lastError ?? 'OpenAI request failed.');
    }
    throw Exception(lastError ?? 'OpenAI models unavailable for this key.');
  }

  static String? _cachedFastModel;
  static String? _cachedStudioModel;
  static int sessionRequestCount = 0;
  static String? lastUsedModel;

  /// Calls a specific Gemini API model and returns (replyText, errorMessage).
  /// Returns retryable=true when the model is 404/429/503 so we can fall back to the next model.
  static Future<({String? text, String? error, bool retryable})> _callModel(
    HttpClient client,
    String apiKey,
    String model,
    String prompt, {
    bool jsonMode = false,
    int maxTokens = 400,
  }) async {
    final uri = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=$apiKey',
    );
    final req = await client.postUrl(uri).timeout(const Duration(seconds: 10));
    req.headers.set('Content-Type', 'application/json; charset=utf-8');

    final payload = <String, dynamic>{
      'contents': [
        {
          'parts': [
            {'text': prompt}
          ]
        }
      ],
    };
    if (jsonMode && !model.startsWith('gemma')) {
      payload['generationConfig'] = {
        'responseMimeType': 'application/json',
        'temperature': 0.65,
        'maxOutputTokens': maxTokens,
      };
    }

    req.add(utf8.encode(jsonEncode(payload)));
    final resp = await req.close().timeout(const Duration(seconds: 14));
    final body = await resp.transform(utf8.decoder).join().timeout(const Duration(seconds: 14));

    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      String msg = 'HTTP ${resp.statusCode}';
      try {
        final errJson = jsonDecode(body) as Map<String, dynamic>;
        final errMsg =
            (errJson['error'] as Map<String, dynamic>?)?['message'] as String?;
        if (errMsg != null && errMsg.isNotEmpty) msg = 'HTTP ${resp.statusCode}: $errMsg';
      } catch (_) {}
      final retryable = resp.statusCode == 404 ||
          resp.statusCode == 429 ||
          resp.statusCode == 503 ||
          resp.statusCode == 400;
      return (text: null, error: msg, retryable: retryable);
    }

    final data = jsonDecode(body) as Map<String, dynamic>;
    final candidates = data['candidates'] as List<dynamic>? ?? [];
    if (candidates.isEmpty) {
      return (text: null, error: 'Empty response from $model', retryable: true);
    }
    final parts = ((candidates.first as Map<String, dynamic>)['content']
            as Map<String, dynamic>?)?['parts'] as List<dynamic>? ??
        [];
    final out = parts
        .where((e) => (e as Map<String, dynamic>)['thought'] != true)
        .map((e) => (e as Map<String, dynamic>)['text'] as String? ?? '')
        .join('\n')
        .trim();
    if (out.isEmpty) {
      return (text: null, error: 'Empty text from $model', retryable: true);
    }
    return (text: out, error: null, retryable: false);
  }

  /// Dynamically queries the user's own API key for currently active generateContent models
  /// so deprecated/renamed models never break the app.
  static Future<List<String>> _discoverModels(
    HttpClient client,
    String apiKey,
  ) async {
    try {
      final uri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models?key=$apiKey',
      );
      final req = await client.getUrl(uri).timeout(const Duration(seconds: 8));
      final resp = await req.close().timeout(const Duration(seconds: 8));
      final body = await resp.transform(utf8.decoder).join().timeout(const Duration(seconds: 8));
      if (resp.statusCode != 200) return const [];
      final data = jsonDecode(body) as Map<String, dynamic>;
      final rawModels = data['models'] as List<dynamic>? ?? [];
      final candidates = <String>[];
      for (final m in rawModels) {
        if (m is! Map<String, dynamic>) continue;
        final methods = (m['supportedGenerationMethods'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .toList();
        if (!methods.contains('generateContent')) continue;
        final fullName = (m['name'] as String? ?? '').replaceFirst('models/', '');
        if (fullName.isEmpty) continue;
        // Skip image/tts/audio/embedding/robotics/computer-use specialized models
        final low = fullName.toLowerCase();
        if (low.contains('embedding') ||
            low.contains('tts') ||
            low.contains('image') ||
            low.contains('audio') ||
            low.contains('live') ||
            low.contains('robotics') ||
            low.contains('veo') ||
            low.contains('lyria') ||
            low.contains('deep-research')) {
          continue;
        }
        candidates.add(fullName);
      }
      // Prioritize flash-lite, flash, hydrogen, and gemma text models
      int rank(String name) {
        final l = name.toLowerCase();
        if (l.contains('flash-lite') && !l.contains('preview')) return 0;
        if (l.contains('flash') && !l.contains('preview')) return 1;
        if (l.contains('flash-lite')) return 2;
        if (l.contains('flash')) return 3;
        if (l.contains('hydrogen')) return 4;
        if (l.contains('gemma')) return 5;
        return 6;
      }
      candidates.sort((a, b) => rank(a).compareTo(rank(b)));
      return candidates.take(8).toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<String> generate({
    required String apiKey,
    required String prompt,
    bool fastInline = false,
    String preferredModel = '',
  }) async {
    final cleanKey = apiKey.trim();
    final pinned = preferredModel.trim();
    sessionRequestCount++;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    final isNonGemini = cleanKey.startsWith('sk-') ||
        cleanKey.startsWith('gsk_') ||
        cleanKey.startsWith('xai-');
    if (isNonGemini) {
      try {
        return await _generateNonGemini(
          client: client,
          apiKey: cleanKey,
          prompt: prompt,
          fastInline: fastInline,
        );
      } finally {
        client.close(force: true);
      }
    }
    final cached = fastInline ? _cachedFastModel : _cachedStudioModel;
    final candidates = <String>[
      if (pinned.isNotEmpty) pinned,
      if (cached != null) cached,
    ];

    final tried = <String>{};
    String? lastError;

    try {
      // Discover-First when no cached model yet: 1 fast call gets exact live models for this key
      if (candidates.isEmpty) {
        final discovered = await _discoverModels(client, cleanKey);
        if (discovered.isNotEmpty) {
          candidates.addAll(discovered.take(4));
        } else {
          candidates.addAll(
            fastInline
                ? const ['gemini-3.5-flash-lite', 'gemini-3.8-flash', 'gemini-2.5-flash-lite']
                : const ['gemini-3.8-flash', 'gemini-3.5-flash-lite', 'gemini-2.5-flash'],
          );
        }
      }

      int attempts = 0;
      for (final m in candidates) {
        if (!tried.add(m)) continue;
        attempts++;
        final res = await _callModel(
          client,
          cleanKey,
          m,
          prompt,
          jsonMode: fastInline,
        );
        if (res.text != null) {
          lastUsedModel = m;
          if (fastInline) {
            _cachedFastModel = m;
          } else {
            _cachedStudioModel = m;
          }
          return res.text!;
        }
        lastError = res.error;
        if (!res.retryable || attempts >= 3) {
          throw Exception(lastError ?? 'AI request failed.');
        }
      }

      throw Exception(
        lastError ?? 'No active Gemini model responded. Tap Key -> Test Key to inspect.',
      );
    } finally {
      client.close(force: true);
    }
  }

  /// True token-by-token streaming for Craft AI Studio across Gemini, OpenAI,
  /// Groq, OpenRouter, xAI, and Claude — gracefully falls back to [generate] if needed.
  static Stream<String> generateStream({
    required String apiKey,
    required String prompt,
    String preferredModel = '',
  }) async* {
    final cleanKey = apiKey.trim();
    final pinned = preferredModel.trim();
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    sessionRequestCount++;

    try {
      // A. Google Gemini SSE streaming
      if (!cleanKey.startsWith('sk-') &&
          !cleanKey.startsWith('gsk_') &&
          !cleanKey.startsWith('xai-')) {
        String? model = pinned.isNotEmpty ? pinned : _cachedStudioModel;
        if (model == null) {
          final discovered = await _discoverModels(client, cleanKey);
          model = discovered.isNotEmpty ? discovered.first : 'gemini-3.8-flash';
        }
        final uri = Uri.parse(
          'https://generativelanguage.googleapis.com/v1beta/models/$model:streamGenerateContent?alt=sse&key=$cleanKey',
        );
        final req = await client.postUrl(uri).timeout(const Duration(seconds: 10));
        req.headers.set('Content-Type', 'application/json; charset=utf-8');
        req.add(utf8.encode(jsonEncode({
          'contents': [
            {
              'parts': [
                {'text': prompt}
              ]
            }
          ],
        })));
        final resp = await req.close().timeout(const Duration(seconds: 14));
        if (resp.statusCode >= 200 && resp.statusCode < 300) {
          _cachedStudioModel = model;
          lastUsedModel = model;
          bool yieldedAny = false;
          await for (final line
              in resp.transform(utf8.decoder).transform(const LineSplitter()).timeout(const Duration(seconds: 25))) {
            if (!line.startsWith('data:')) continue;
            final dataStr = line.substring(5).trim();
            if (dataStr.isEmpty || dataStr == '[DONE]') continue;
            try {
              final json = jsonDecode(dataStr) as Map<String, dynamic>;
              final cands = json['candidates'] as List<dynamic>? ?? [];
              if (cands.isEmpty) continue;
              final parts = ((cands.first as Map<String, dynamic>)['content']
                      as Map<String, dynamic>?)?['parts'] as List<dynamic>? ??
                  [];
              for (final p in parts) {
                final map = p as Map<String, dynamic>;
                if (map['thought'] == true) continue;
                final chunk = map['text'] as String? ?? '';
                if (chunk.isNotEmpty) {
                  yieldedAny = true;
                  yield chunk;
                }
              }
            } catch (_) {}
          }
          if (yieldedAny) return;
        }
        // Fallback to standard auto-fallback generate()
        client.close(force: true);
        yield await generate(
          apiKey: cleanKey,
          prompt: prompt,
          preferredModel: pinned,
        );
        return;
      }

      // B. OpenAI / Groq / OpenRouter / xAI SSE streaming
      if (!cleanKey.startsWith('sk-ant-')) {
        String baseUrl = 'https://api.openai.com/v1/chat/completions';
        String model = pinned.isNotEmpty ? pinned : 'gpt-4o-mini';
        final extraHeaders = <String, String>{};
        if (cleanKey.startsWith('gsk_')) {
          baseUrl = 'https://api.groq.com/openai/v1/chat/completions';
          model = pinned.isNotEmpty ? pinned : 'llama-3.3-70b-versatile';
        } else if (cleanKey.startsWith('sk-or-')) {
          baseUrl = 'https://openrouter.ai/api/v1/chat/completions';
          model = pinned.isNotEmpty ? pinned : 'openrouter/auto';
          extraHeaders['X-Title'] = "Writer's Craft";
        } else if (cleanKey.startsWith('xai-')) {
          baseUrl = 'https://api.x.ai/v1/chat/completions';
          model = pinned.isNotEmpty ? pinned : 'grok-3-mini';
        }
        final req = await client
            .postUrl(Uri.parse(baseUrl))
            .timeout(const Duration(seconds: 10));
        req.headers.set('Content-Type', 'application/json; charset=utf-8');
        req.headers.set('Authorization', 'Bearer $cleanKey');
        extraHeaders.forEach((k, v) => req.headers.set(k, v));
        req.add(utf8.encode(jsonEncode({
          'model': model,
          'stream': true,
          'messages': [
            {'role': 'user', 'content': prompt},
          ],
        })));
        final resp = await req.close().timeout(const Duration(seconds: 14));
        if (resp.statusCode >= 200 && resp.statusCode < 300) {
          lastUsedModel = model;
          bool yieldedAny = false;
          await for (final line
              in resp.transform(utf8.decoder).transform(const LineSplitter()).timeout(const Duration(seconds: 25))) {
            if (!line.startsWith('data:')) continue;
            final dataStr = line.substring(5).trim();
            if (dataStr.isEmpty || dataStr == '[DONE]') continue;
            try {
              final json = jsonDecode(dataStr) as Map<String, dynamic>;
              final choices = json['choices'] as List<dynamic>? ?? [];
              if (choices.isEmpty) continue;
              final delta = (choices.first as Map<String, dynamic>)['delta']
                  as Map<String, dynamic>?;
              final chunk = delta?['content'] as String? ?? '';
              if (chunk.isNotEmpty) {
                yieldedAny = true;
                yield chunk;
              }
            } catch (_) {}
          }
          if (yieldedAny) return;
        }
      }

      // C. Fallback (including Claude & error handling)
      client.close(force: true);
      yield await generate(
        apiKey: cleanKey,
        prompt: prompt,
        preferredModel: pinned,
      );
    } finally {
      client.close(force: true);
    }
  }

  /// Generates a crisp 3-line continuity summary to store in the page's notes.
  static Future<String> summarizeForContinuity({
    required String apiKey,
    required NovelProject novel,
    required StoryNode node,
    String preferredModel = '',
  }) async {
    final text = node.plainText.replaceAll(inlineImageTokenRegex, '').trim();
    if (text.isEmpty) {
      throw Exception('Write some text on this page before generating a continuity summary.');
    }
    final excerpt = text.length > 5000 ? text.substring(0, 5000) : text;
    final prompt = '''
Summarize this scene from "${novel.title}" ("${node.title}") in exactly 3 concise bullet lines for story continuity memory:
• Key Event: what happened
• Character State: emotional/physical shift
• Open Thread: clue, question, or hook for the next scene

Match the language of the scene. Return ONLY the 3 bullet lines.

Scene text:
$excerpt''';
    return generate(
      apiKey: apiKey.trim(),
      prompt: prompt,
      preferredModel: preferredModel,
    );
  }

  /// Quick 1-tap API key connectivity test returning (ok, statusMessage).
  static Future<(bool, String)> testApiKey(String apiKey, {String preferredModel = ''}) async {
    final cleanKey = apiKey.trim();
    if (cleanKey.isEmpty) {
      return (false, 'Paste your Gemini API key first.');
    }
    final provider = detectProviderName(cleanKey);
    final sw = Stopwatch()..start();
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    String? lastError;
    try {
      if (cleanKey.startsWith('sk-') ||
          cleanKey.startsWith('gsk_') ||
          cleanKey.startsWith('xai-')) {
        await _generateNonGemini(
          client: client,
          apiKey: cleanKey,
          prompt: 'Reply with OK only.',
          fastInline: true,
        );
        sw.stop();
        return (true, 'Connected to $provider (${sw.elapsedMilliseconds}ms)');
      }
      final candidates = <String>[
        if (preferredModel.trim().isNotEmpty) preferredModel.trim(),
        'gemini-3.5-flash-lite',
        'gemini-3.8-flash',
        'gemini-3.6-flash',
        'gemini-3.1-flash-lite',
        'gemini-2.5-flash-lite',
        'gemini-2.5-flash',
      ];
      final tried = <String>{};
      for (final m in candidates) {
        if (!tried.add(m)) continue;
        final res = await _callModel(client, cleanKey, m, 'Reply with OK only.');
        if (res.text != null) {
          sw.stop();
          _cachedFastModel = m;
          _cachedStudioModel = m;
          return (true, 'Connected to $m (${sw.elapsedMilliseconds}ms)');
        }
        lastError = res.error;
        if (!res.retryable) return (false, lastError ?? 'Key test failed.');
      }
      final discovered = await _discoverModels(client, cleanKey);
      for (final m in discovered) {
        if (!tried.add(m)) continue;
        final res = await _callModel(client, cleanKey, m, 'Reply with OK only.');
        if (res.text != null) {
          sw.stop();
          _cachedFastModel = m;
          _cachedStudioModel = m;
          return (true, 'Connected to $m (${sw.elapsedMilliseconds}ms)');
        }
        lastError = res.error;
      }
      return (false, lastError ?? 'No active model found for this API key.');
    } catch (e) {
      return (false, e.toString().replaceFirst('Exception: ', '').trim());
    } finally {
      client.close(force: true);
    }
  }

  /// Extracts Characters, Locations, and World Rules from the active draft as LoreEntry objects.
  static Future<List<LoreEntry>> extractLoreEntries({
    required String apiKey,
    required NovelProject novel,
    StoryNode? node,
  }) async {
    final ctx = buildProjectContext(novel: novel, node: node, includeLorebook: false);
    final prompt = '''
Analyze this creative work and extract up to 4 notable Characters, Locations, or World Rules not yet documented.
Return STRICTLY a JSON array of objects with keys: "name", "category" ("Character", "Location", or "World Rule"), "role" (short 2-4 word role), "traits" (1 concise line).
Example: [{"name":"Aarav","category":"Character","role":"Watchmaker Apprentice","traits":"Observant, patient, carries a brass ledger."}]

$ctx''';
    final raw = await generate(
      apiKey: apiKey.trim(),
      prompt: prompt,
      fastInline: true,
    );
    final cleaned = raw
        .replaceAll(RegExp(r'^```json\s*', multiLine: true), '')
        .replaceAll(RegExp(r'^```\s*', multiLine: true), '')
        .replaceAll(RegExp(r'```$', multiLine: true), '')
        .trim();
    final start = cleaned.indexOf('[');
    final end = cleaned.lastIndexOf(']');
    if (start < 0 || end <= start) return const [];
    final list = jsonDecode(cleaned.substring(start, end + 1)) as List<dynamic>;
    final entries = <LoreEntry>[];
    for (final item in list) {
      if (item is! Map<String, dynamic>) continue;
      final name = (item['name'] as String? ?? '').trim();
      if (name.isEmpty) continue;
      entries.add(LoreEntry(
        name: name,
        category: (item['category'] as String? ?? 'Character').trim(),
        role: (item['role'] as String? ?? '').trim(),
        traits: (item['traits'] as String? ?? '').trim(),
      ));
    }
    return entries;
  }

  /// Slash-Command Paragraph Editor: analyzes the full surrounding scene, story context,
  /// and exact selected passage, then rewrites ONLY the selected passage per the user's command.
  static Future<String> rewriteSelection({
    required String apiKey,
    required NovelProject novel,
    required StoryNode node,
    required String selectedText,
    required String commandOrInstruction,
    List<Map<String, String>> customCommands = const [],
    String preferredModel = '',
  }) async {
    final directive = resolveSlashInstruction(
      commandOrInstruction,
      customCommands: customCommands,
    );
    final storyCtx = buildProjectContext(novel: novel, node: node);
    final prompt = '''
You are an expert literary co-writer inside Writer's Craft (${novel.projectType.label}).
Carefully analyze the full story context, character names, tense, POV, and prose rhythm below.

--- STORY CONTEXT ---
$storyCtx

--- USER EDITING COMMAND ---
$directive

--- SELECTED PASSAGE TO TRANSFORM ---
$selectedText

Rules:
1. Stay 100% connected to the characters, objects, mood, and continuity of the scene above.
2. Match the exact language, script, tense, and POV of the selected passage (unless asked to translate).
3. Return ONLY the final replacement text for the selected passage—no quotes around it, no explanations, no markdown headers.''';

    final raw = await generate(apiKey: apiKey.trim(), prompt: prompt, preferredModel: preferredModel);
    return raw.trim();
  }

  /// Deeply context-aware Live AI continuation: analyzes the story, characters,
  /// Lorebook, and exact text up to the cursor, returning connected next-word
  /// suggestions and 1 seamless continuation line (never canned offline filler).
  static Future<InlineAiSuggestion> fetchInlineSuggestions({
    required String apiKey,
    required NovelProject novel,
    required StoryNode node,
    required String currentText,
    int? cursorOffset,
    String preferredModel = '',
  }) async {
    final cleanKey = apiKey.trim();
    if (cleanKey.isEmpty) {
      return const InlineAiSuggestion(
        words: [],
        nextLine: '',
        needsApiKey: true,
        errorMessage: 'Add your free Gemini API key in Craft AI to activate Live AI.',
      );
    }

    final safeCursor = (cursorOffset != null &&
            cursorOffset >= 0 &&
            cursorOffset <= currentText.length)
        ? cursorOffset
        : currentText.length;
    final beforeCursor = currentText
        .substring(0, safeCursor)
        .replaceAll(inlineImageTokenRegex, '')
        .trimRight();

    if (beforeCursor.trim().length < 6) {
      return const InlineAiSuggestion(
        words: [],
        nextLine: '',
        errorMessage: 'Write a few words so Live AI can analyze your scene...',
      );
    }

    final tail = beforeCursor.length > 2200
        ? beforeCursor.substring(beforeCursor.length - 2200)
        : beforeCursor;
    final isPoetry = novel.projectType == WritingProjectType.poetry;

    final ctxBuf = StringBuffer();
    ctxBuf.writeln('Work: "${novel.title}" (${novel.projectType.label} · ${novel.genre})');
    if (novel.synopsis.trim().isNotEmpty) {
      ctxBuf.writeln('Synopsis: ${novel.synopsis.trim()}');
    }
    if (novel.authorsNote.trim().isNotEmpty) {
      ctxBuf.writeln("Author's Note: ${novel.authorsNote.trim()}");
    }
    if (novel.loreEntries.isNotEmpty) {
      final lore = novel.loreEntries
          .take(6)
          .map((l) => '${l.name} (${l.role.isNotEmpty ? l.role : l.category}): ${l.traits}')
          .join('; ');
      ctxBuf.writeln('Characters/Lore: $lore');
    }
    ctxBuf.writeln('Scene: "${node.title}"');
    if (node.povCharacter.trim().isNotEmpty) {
      ctxBuf.writeln('POV: ${node.povCharacter.trim()}');
    }

    final prompt = '''
You are a deeply attentive co-writer inside Writer's Craft.
Analyze the story context and the exact text the author just wrote up to their cursor.
${ctxBuf.toString()}

Rules:
- Stay 100% connected to the exact characters, objects, dialogue, and emotional beat just written.
- NEVER invent unrelated clichés or ignore the previous sentence.
- Match the exact language/script (English, Hindi, Urdu, Odia, etc.), tense, and prose style.
- Return STRICTLY valid JSON:
  {"words":["phrase1","phrase2","phrase3","phrase4"],"nextLine":"one seamless ${isPoetry ? "next poetic line" : "next sentence"} continuing directly from the cursor"}
- "words": 4 natural 1–3 word continuations that can follow IMMEDIATELY after the final word of the text below.
- "nextLine": 1 vivid, context-faithful ${isPoetry ? "poetic line" : "continuation sentence"} that flows directly from the last line.

--- TEXT UP TO CURSOR ---
$tail''';

    try {
      final raw = await generate(
        apiKey: cleanKey,
        prompt: prompt,
        fastInline: true,
        preferredModel: preferredModel,
      );
      final cleanedRaw = raw
          .replaceAll(RegExp(r'^```json\s*', multiLine: true), '')
          .replaceAll(RegExp(r'^```\s*', multiLine: true), '')
          .replaceAll(RegExp(r'```$', multiLine: true), '')
          .trim();

      final jsonStart = cleanedRaw.indexOf('{');
      final jsonEnd = cleanedRaw.lastIndexOf('}');
      if (jsonStart >= 0 && jsonEnd > jsonStart) {
        final decoded = jsonDecode(cleanedRaw.substring(jsonStart, jsonEnd + 1))
            as Map<String, dynamic>;
        final words = (decoded['words'] as List<dynamic>? ?? [])
            .map((e) => e.toString().trim())
            .where((w) => w.isNotEmpty)
            .take(4)
            .toList();
        final nextLine = (decoded['nextLine'] as String? ?? '').trim();
        if (words.isNotEmpty || nextLine.isNotEmpty) {
          return InlineAiSuggestion(words: words, nextLine: nextLine);
        }
      }

      return const InlineAiSuggestion(
        words: [],
        nextLine: '',
        errorMessage: 'Live AI returned an unexpected format. Tap refresh to retry.',
      );
    } catch (e) {
      final msg = e.toString().replaceFirst('Exception: ', '').trim();
      return InlineAiSuggestion(
        words: const [],
        nextLine: '',
        errorMessage: msg.length > 85 ? '${msg.substring(0, 85)}…' : msg,
      );
    }
  }

  /// Casts speakers & emotional tones across a passage for expressive multi-voice TTS.
  /// Uses compact index-only JSON tagging (zero passage text echoing) for ~5x faster
  /// response times while preserving 100% verbatim text, all 30 emotions, and full cast continuity.
  static Future<List<TtsVoiceSegment>> directVoiceDrama({
    required String apiKey,
    required NovelProject novel,
    required StoryNode node,
    required String passage,
    String preferredModel = '',
    String previousContext = '',
    Map<String, String> existingCast = const {},
    Duration timeout = const Duration(milliseconds: 4500),
    bool speakerOnly = false,
  }) async {
    final cleanKey = apiKey.trim();
    if (cleanKey.isEmpty || passage.trim().isEmpty) return [];

    final trimmed = passage.length > 3500 ? passage.substring(0, 3500) : passage;
    final baseUnits = StudioTtsService.parseOfflineExpressive(trimmed);
    if (baseUnits.isEmpty) return [];

    final loreNames = novel.loreEntries
        .take(8)
        .map((e) => e.name)
        .where((n) => n.trim().isNotEmpty)
        .join(', ');

    final castSummary = existingCast.entries
        .where((e) => e.key.toLowerCase() != 'narrator')
        .take(12)
        .map((e) => '${e.key} (${e.value})')
        .join(', ');
    final prevSnippet = previousContext.trim().isEmpty
        ? ''
        : 'Prev context (continuity only): "${previousContext.trim()}"\n';

    final numberedLines = StringBuffer();
    for (int i = 0; i < baseUnits.length; i++) {
      final u = baseUnits[i];
      final kind = u.speaker.toLowerCase() == 'narrator' ? 'N' : 'D';
      numberedLines.writeln('[$i|$kind] ${u.text}');
    }

    final prompt = speakerOnly
        ? '''
Speaker Attributor for "${novel.title}" ("${node.title}").
${loreNames.isNotEmpty ? 'Characters: $loreNames\n' : ''}${castSummary.isNotEmpty ? 'Established cast (keep identical gender/age): $castSummary\n' : ''}$prevSnippet
Tag EVERY numbered unit [0..${baseUnits.length - 1}] below. Do NOT repeat or echo the text.
Rules:
- Keep "Narrator" for all [i|N] narration/tags (gender="n", age="a").
- For [i|D] dialogue, identify the exact speaking character name, gender (f|m|n), and age (c=child|y=young|a=adult|e=elder).

Return STRICTLY a compact JSON array of [index,"Speaker","f|m|n","c|y|a|e"]:
[[0,"Narrator","n","a"],[1,"Elder Rowan","m","e"]]

--- UNITS ---
${numberedLines.toString().trim()}'''
        : '''
Real-Time Voice & Emotion Director for "${novel.title}" ("${node.title}").
${loreNames.isNotEmpty ? 'Characters: $loreNames\n' : ''}${castSummary.isNotEmpty ? 'Established cast (keep identical gender/age): $castSummary\n' : ''}$prevSnippet
Tag EVERY numbered unit [0..${baseUnits.length - 1}] below. Do NOT repeat or echo the text.
Rules:
- Keep "Narrator" for all [i|N] narration/tags (gender="n", age="a").
- For [i|D] dialogue, identify the exact speaking character name, gender (f|m|n), and age (c=child|y=young|a=adult|e=elder).
- Pick the exact nuanced emotion from: [neutral,warm,tender,affectionate,nostalgic,hopeful,relieved,joyful,excited,amused,proud,awed,tense,anxious,fearful,panicked,mysterious,whisper,sad,grieving,lonely,vulnerable,ashamed,angry,furious,sarcastic,disgusted,determined,urgent,confused].

Return STRICTLY a compact JSON array of [index,"Speaker","f|m|n","c|y|a|e","emotion"]:
[[0,"Narrator","n","a","tense"],[1,"Elder Rowan","m","e","warm"]]

--- UNITS ---
${numberedLines.toString().trim()}''';

    final raw = await generate(
      apiKey: cleanKey,
      prompt: prompt,
      fastInline: true,
      preferredModel: preferredModel,
    ).timeout(timeout);

    final cleaned = raw
        .replaceAll(RegExp(r'^```json\s*', multiLine: true), '')
        .replaceAll(RegExp(r'^```\s*', multiLine: true), '')
        .replaceAll(RegExp(r'```$', multiLine: true), '')
        .trim();
    final start = cleaned.indexOf('[');
    final end = cleaned.lastIndexOf(']');
    if (start < 0 || end <= start) return [];

    CharacterGender parseCompactGender(String rawG) {
      final g = rawG.trim().toLowerCase();
      if (g == 'f' || g.startsWith('fem')) return CharacterGender.female;
      if (g == 'm' || g.startsWith('mal')) return CharacterGender.male;
      return CharacterGender.fromTag(g);
    }

    CharacterAgeGroup parseCompactAge(String rawA) {
      final a = rawA.trim().toLowerCase();
      if (a == 'c' || a.startsWith('chi')) return CharacterAgeGroup.child;
      if (a == 'y' || a.startsWith('you')) return CharacterAgeGroup.young;
      if (a == 'e' || a.startsWith('eld')) return CharacterAgeGroup.elder;
      if (a == 'a' || a.startsWith('adu')) return CharacterAgeGroup.adult;
      return CharacterAgeGroup.fromTag(a);
    }

    final list = jsonDecode(cleaned.substring(start, end + 1)) as List<dynamic>;
    final tagged = List<TtsVoiceSegment>.from(baseUnits);
    bool appliedAny = false;

    for (final item in list) {
      if (item is List && item.length >= 4) {
        final idx = item[0] is int
            ? item[0] as int
            : int.tryParse(item[0].toString()) ?? -1;
        if (idx < 0 || idx >= baseUnits.length) continue;
        final speaker = item[1].toString().trim();
        final isNarr = speaker.isEmpty || speaker.toLowerCase() == 'narrator';
        final gender = isNarr
            ? CharacterGender.neutral
            : parseCompactGender(item[2].toString());
        final ageGroup = isNarr
            ? CharacterAgeGroup.adult
            : parseCompactAge(item[3].toString());
        final emotion = item.length >= 5
            ? TtsEmotion.fromTag(item[4].toString())
            : TtsEmotion.neutral;
        tagged[idx] = TtsVoiceSegment(
          speaker: isNarr ? 'Narrator' : speaker,
          gender: gender,
          ageGroup: ageGroup,
          emotion: emotion,
          text: baseUnits[idx].text,
        );
        appliedAny = true;
      } else if (item is Map) {
        final idxVal = item['index'] ?? item['i'];
        final idx = idxVal is int
            ? idxVal
            : int.tryParse((idxVal ?? '').toString()) ?? -1;
        if (idx >= 0 && idx < baseUnits.length) {
          final speaker = (item['speaker'] ?? 'Narrator').toString().trim();
          final isNarr = speaker.isEmpty || speaker.toLowerCase() == 'narrator';
          tagged[idx] = TtsVoiceSegment(
            speaker: isNarr ? 'Narrator' : speaker,
            gender: isNarr
                ? CharacterGender.neutral
                : parseCompactGender((item['gender'] ?? 'n').toString()),
            ageGroup: isNarr
                ? CharacterAgeGroup.adult
                : parseCompactAge((item['ageGroup'] ?? item['age'] ?? 'a').toString()),
            emotion: TtsEmotion.fromTag((item['emotion'] ?? 'neutral').toString()),
            text: baseUnits[idx].text,
          );
          appliedAny = true;
        }
      }
    }
    return appliedAny ? tagged : [];
  }

  /// Instant offline Pacing Heatmap + Dialogue/Filler metrics, enriched with
  /// Craft AI Beta Reader critique & Lore consistency warnings when an API key is set.
  static Future<BetaReaderReport> analyzeBetaReader({
    required String apiKey,
    required NovelProject novel,
    required StoryNode node,
    String preferredModel = '',
    bool runAiCritique = true,
  }) async {
    final text = node.plainText.replaceAll(inlineImageTokenRegex, '').trim();
    final words = RegExp(r"\b[\w'’-]+\b")
        .allMatches(text)
        .map((m) => m.group(0)!)
        .toList();
    final totalWords = words.length;

    // Dialogue ratio
    final quoteMatches = RegExp(r'("[^"\n]+"|“[^”\n]+”)').allMatches(text);
    int dialogueWords = 0;
    for (final m in quoteMatches) {
      dialogueWords += RegExp(r"\b[\w'’-]+\b").allMatches(m.group(0)!).length;
    }
    final dialoguePercent = totalWords == 0
        ? 0
        : ((dialogueWords / totalWords) * 100).round().clamp(0, 100);

    // Average sentence length
    final sentences = text
        .split(RegExp(r'[.!?]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final avgSentenceWords = sentences.isEmpty
        ? 0.0
        : totalWords / sentences.length;

    // Filler word radar
    const fillers = [
      'just',
      'really',
      'very',
      'suddenly',
      'actually',
      'basically',
      'literally',
      'seemed',
      'started',
      'began',
      'felt',
      'almost',
    ];
    final fillerCounts = <String, int>{};
    for (final w in words) {
      final low = w.toLowerCase();
      if (fillers.contains(low)) {
        fillerCounts[low] = (fillerCounts[low] ?? 0) + 1;
      }
    }
    final sortedFillers = fillerCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final topFillers = Map<String, int>.fromEntries(sortedFillers.take(5));

    // Per-paragraph Pacing Heatmap
    final rawParas = text
        .split(RegExp(r'\n+'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
    final paces = <ParagraphPace>[];
    for (int i = 0; i < rawParas.length; i++) {
      final p = rawParas[i];
      final pWords = RegExp(r"\b[\w'’-]+\b").allMatches(p).length;
      final pSents = p.split(RegExp(r'[.!?]+')).where((s) => s.trim().isNotEmpty).length;
      final avgLen = pSents == 0 ? pWords.toDouble() : pWords / pSents;
      final hasDialogue = p.contains('"') || p.contains('“');
      final exclamations = '!'.allMatches(p).length;
      // Shorter sentences + dialogue + exclamations = faster/higher intensity
      double score = 0.42;
      if (avgLen <= 9) score += 0.25;
      else if (avgLen >= 22) score -= 0.18;
      if (hasDialogue) score += 0.16;
      score += (exclamations * 0.09).clamp(0.0, 0.22);
      score = score.clamp(0.10, 0.98);
      final label = score >= 0.72
          ? 'High Tension'
          : score >= 0.46
              ? 'Steady Flow'
              : 'Reflective';
      paces.add(ParagraphPace(
        index: i + 1,
        wordCount: pWords,
        intensity: score,
        preview: p.length > 70 ? '${p.substring(0, 70)}…' : p,
        label: label,
      ));
    }

    final pacingVerdict = totalWords < 30
        ? 'Write a bit more to unlock full pacing analysis.'
        : avgSentenceWords > 22
            ? 'Rich, atmospheric prose — consider breaking up a few long sentences for punchier tension.'
            : dialoguePercent > 55
                ? 'Fast, dialogue-driven scene — strong momentum.'
                : 'Balanced rhythm between action, description, and dialogue.';

    String? aiCritique;
    List<String> loreWarnings = [];

    if (runAiCritique && apiKey.trim().isNotEmpty && totalWords >= 25) {
      try {
        final loreCtx = novel.loreEntries
            .take(10)
            .map((e) => '- ${e.name} (${e.category}): ${e.traits}')
            .join('\n');
        final sample = text.length > 4200 ? text.substring(0, 4200) : text;
        final prompt = '''
Act as an insightful Beta Reader for "${novel.title}" (${novel.projectType.label}, ${novel.genre}).
Chapter/Scene: "${node.title}"
${loreCtx.isNotEmpty ? 'Established Lorebook:\n$loreCtx' : ''}

Analyze the scene below and return STRICTLY valid JSON:
{
  "critique": "2-3 concise, constructive sentences covering emotional punch, pacing, and 1 specific improvement",
  "loreWarnings": ["any continuity or character-trait contradiction against the Lorebook, or empty list"]
}

--- SCENE TEXT ---
$sample''';
        final raw = await generate(
          apiKey: apiKey.trim(),
          prompt: prompt,
          preferredModel: preferredModel,
        );
        final cleaned = raw
            .replaceAll(RegExp(r'^```json\s*', multiLine: true), '')
            .replaceAll(RegExp(r'^```\s*', multiLine: true), '')
            .replaceAll(RegExp(r'```$', multiLine: true), '')
            .trim();
        final start = cleaned.indexOf('{');
        final end = cleaned.lastIndexOf('}');
        if (start >= 0 && end > start) {
          final map = jsonDecode(cleaned.substring(start, end + 1)) as Map<String, dynamic>;
          aiCritique = (map['critique'] as String?)?.trim();
          loreWarnings = (map['loreWarnings'] as List<dynamic>? ?? [])
              .map((e) => e.toString().trim())
              .where((w) => w.isNotEmpty)
              .toList();
        }
      } catch (_) {}
    }

    return BetaReaderReport(
      totalWords: totalWords,
      dialoguePercent: dialoguePercent,
      avgSentenceWords: avgSentenceWords,
      topFillerWords: topFillers,
      paragraphPaces: paces,
      pacingVerdict: pacingVerdict,
      aiCritique: aiCritique,
      loreWarnings: loreWarnings,
    );
  }
}
