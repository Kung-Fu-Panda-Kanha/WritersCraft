import 'dart:convert';
import 'dart:io';

class TranslationLanguage {
  final String code;
  final String name;
  final String nativeName;

  const TranslationLanguage(this.code, this.name, this.nativeName);
}

/// Zero-backend, cross-platform client-side translator supporting 16+ scripts
/// (Latin, Indic, Arabic, CJK) with automatic chunking for long chapters.
class TranslationService {
  static const List<TranslationLanguage> languages = [
    TranslationLanguage('en', 'English', 'English'),
    TranslationLanguage('hi', 'Hindi', 'हिन्दी'),
    TranslationLanguage('or', 'Odia', 'ଓଡ଼ିଆ'),
    TranslationLanguage('bn', 'Bengali', 'বাংলা'),
    TranslationLanguage('ta', 'Tamil', 'தமிழ்'),
    TranslationLanguage('te', 'Telugu', 'తెలుగు'),
    TranslationLanguage('mr', 'Marathi', 'मराठी'),
    TranslationLanguage('ur', 'Urdu', 'اردو'),
    TranslationLanguage('ar', 'Arabic', 'العربية'),
    TranslationLanguage('es', 'Spanish', 'Español'),
    TranslationLanguage('fr', 'French', 'Français'),
    TranslationLanguage('de', 'German', 'Deutsch'),
    TranslationLanguage('ja', 'Japanese', '日本語'),
    TranslationLanguage('ko', 'Korean', '한국어'),
    TranslationLanguage('zh-CN', 'Chinese', '中文'),
    TranslationLanguage('ru', 'Russian', 'Русский'),
  ];

  static Future<String> translateText({
    required String text,
    required String targetLangCode,
    String sourceLangCode = 'auto',
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return '';

    // Split long chapters into ~900-char paragraph chunks to stay fast & reliable
    final paragraphs = trimmed.split('\n');
    final chunks = <String>[];
    final buf = StringBuffer();
    for (final p in paragraphs) {
      if (buf.length + p.length + 1 > 900 && buf.isNotEmpty) {
        chunks.add(buf.toString());
        buf.clear();
      }
      if (buf.isNotEmpty) buf.writeln();
      buf.write(p);
    }
    if (buf.isNotEmpty) chunks.add(buf.toString());

    final out = StringBuffer();
    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 10);
    try {
      for (int i = 0; i < chunks.length; i++) {
        final uri = Uri.https(
          'translate.googleapis.com',
          '/translate_a/single',
          {
            'client': 'gtx',
            'sl': sourceLangCode,
            'tl': targetLangCode,
            'dt': 't',
            'q': chunks[i],
          },
        );
        final req = await client.getUrl(uri);
        req.headers.set('User-Agent', 'NovelCraft/7.0');
        final resp = await req.close();
        final body = await resp.transform(utf8.decoder).join();
        if (resp.statusCode < 200 || resp.statusCode >= 300) {
          throw Exception('Translation server returned ${resp.statusCode}');
        }
        final decoded = jsonDecode(body) as List<dynamic>;
        final segments = decoded.first as List<dynamic>;
        if (i > 0) out.writeln();
        for (final seg in segments) {
          if (seg is List && seg.isNotEmpty && seg.first != null) {
            out.write(seg.first.toString());
          }
        }
      }
      return out.toString();
    } finally {
      client.close();
    }
  }
}
