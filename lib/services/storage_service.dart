import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'dart:convert';
import '../models/novel_models.dart';
import '../theme/app_theme.dart';

/// Local persistent storage using device application documents directory.
/// Works natively on Android, Windows, and macOS with zero external cloud lock-in.
class StorageService {
  static const _libraryFileName = 'novelcraft_library.json';
  static const _prefsFileName = 'novelcraft_prefs.json';

  Future<File> _getLibraryFile() async {
    final dir = await getApplicationDocumentsDirectory();
    final folder = Directory('${dir.path}${Platform.pathSeparator}NovelCraft');
    if (!await folder.exists()) {
      await folder.create(recursive: true);
    }
    return File('${folder.path}${Platform.pathSeparator}$_libraryFileName');
  }

  Future<List<NovelProject>> loadLibrary() async {
    try {
      final file = await _getLibraryFile();
      if (!await file.exists()) {
        final starter = _buildStarterLibrary();
        await saveLibrary(starter);
        return starter;
      }
      final contents = await file.readAsString();
      if (contents.trim().isEmpty) {
        return _buildStarterLibrary();
      }
      return NovelProject.decodeLibrary(contents);
    } catch (_) {
      return _buildStarterLibrary();
    }
  }

  
  Future<StudioPreferences> loadPreferences() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}${Platform.pathSeparator}NovelCraft${Platform.pathSeparator}$_prefsFileName');
      if (!await file.exists()) return StudioPreferences();
      final decoded = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      return StudioPreferences.fromJson(decoded);
    } catch (_) {
      return StudioPreferences();
    }
  }

  Future<void> savePreferences(StudioPreferences prefs) async {
    final dir = await getApplicationDocumentsDirectory();
    final folder = Directory('${dir.path}${Platform.pathSeparator}NovelCraft');
    if (!await folder.exists()) await folder.create(recursive: true);
    final file = File('${folder.path}${Platform.pathSeparator}$_prefsFileName');
    await file.writeAsString(const JsonEncoder.withIndent('  ').convert(prefs.toJson()), flush: true);
  }

  Future<void> saveLibrary(List<NovelProject> novels) async {
    final file = await _getLibraryFile();
    final encoded = NovelProject.encodeLibrary(novels);
    await file.writeAsString(encoded, flush: true);
  }

  /// Exports a single novel to a standalone Markdown file in the NovelCraft/Exports folder.
  Future<String> exportNovelMarkdown(NovelProject novel) async {
    final dir = await getApplicationDocumentsDirectory();
    final exportsDir = Directory(
      '${dir.path}${Platform.pathSeparator}NovelCraft${Platform.pathSeparator}Exports',
    );
    if (!await exportsDir.exists()) {
      await exportsDir.create(recursive: true);
    }
    final safeName = novel.title
        .replaceAll(RegExp(r'[^\w\s-]'), '')
        .trim()
        .replaceAll(RegExp(r'\s+'), '_');
    final fileName = '${safeName.isEmpty ? 'novel' : safeName}.md';
    final outFile = File('${exportsDir.path}${Platform.pathSeparator}$fileName');
    await outFile.writeAsString(novel.toMarkdown(), flush: true);
    return outFile.path;
  }

  List<NovelProject> _buildStarterLibrary() {
    const sampleIntroText =
        'The Lantern of Cuttack\n\n'
        'Rain tapped steadily against the brass shutters as Aarav opened the ledger. '
        'Every margin carried notes written in ink that refused to fade.\n\n'
        '“Do not rush the first chapter,” his mentor had whispered. “Let the arc breathe.”';

    const multiScriptText =
        'Multi-Script Formatting Showcase\n\n'
        'Latin: Bold emphasis, subtle italics, and underlined dialogue.\n'
        'Devanagari (हिन्दी): कहानी का हर अध्याय एक नया मोड़ लाता है।\n'
        'Odia (ଓଡ଼ିଆ): ପ୍ରତ୍ୟେକ ଗଳ୍ପର ଆରମ୍ଭ ଏକ ଛୋଟ ଚିନ୍ତାରୁ ହୁଏ।\n'
        'Arabic (العربية): كل فصل يفتح باباً جديداً للقارئ.\n'
        'Japanese (日本語): 物語の章を重ねるごとに世界が広がる。';

    return [
      NovelProject(
        title: 'The Glass Horizon',
        author: 'Your Name',
        genre: 'Literary Fantasy',
        synopsis:
            'Starter novel showcasing both full nesting (Arc > Sub-Arc > Chapter > Unit) and flexible shortcuts (Arc > Chapter, Sub-Arc > Unit).',
        coverColorValue: 0xFF3730A3,
        nodes: [
          StoryNode(
            type: NodeType.arc,
            title: 'Arc I: The Awakening',
            notes: 'Main opening arc with nested Sub-Arcs, direct Chapters, and Units.',
            children: [
              StoryNode(
                type: NodeType.subArc,
                title: 'Sub-Arc 1.1: Signals in the Rain',
                children: [
                  StoryNode(
                    type: NodeType.chapter,
                    title: 'Chapter 1: The Brass Shutters',
                    targetWordCount: 1500,
                    children: [
                      StoryNode(
                        type: NodeType.unit,
                        title: 'Unit 1.1 — Opening Beat',
                        povCharacter: 'Aarav',
                        setting: 'Old Riverfront Study',
                        status: WritingStatus.drafting,
                        notes: 'Focus on sensory details: rain, brass, wet paper.',
                        plainText: sampleIntroText,
                        spans: const [
                          StyleSpan(start: 0, end: 22, bold: true, headingLevel: 1),
                          StyleSpan(start: 170, end: 204, italic: true),
                          StyleSpan(start: 231, end: 253, bold: true, italic: true),
                        ],
                      ),
                      StoryNode(
                        type: NodeType.unit,
                        title: 'Unit 1.2 — Multi-Script Test',
                        povCharacter: 'Narrator',
                        setting: 'Global Script Sandbox',
                        status: WritingStatus.idea,
                        notes:
                            'Select any text in any script and toggle Bold, Italic, Underline, or RTL.',
                        plainText: multiScriptText,
                        spans: const [
                          StyleSpan(start: 0, end: 32, bold: true, headingLevel: 2),
                          StyleSpan(start: 41, end: 54, bold: true),
                          StyleSpan(start: 56, end: 70, italic: true),
                          StyleSpan(start: 76, end: 95, underline: true),
                          StyleSpan(start: 118, end: 139, bold: true),
                          StyleSpan(start: 140, end: 162, italic: true),
                          StyleSpan(start: 177, end: 196, bold: true),
                          StyleSpan(start: 197, end: 223, italic: true),
                        ],
                      ),
                    ],
                  ),
                  // Example of placing a Unit directly under a Sub-Arc (skipping Chapter)
                  StoryNode(
                    type: NodeType.unit,
                    title: 'Interlude Unit (Direct under Sub-Arc)',
                    povCharacter: 'Mira',
                    setting: 'Clocktower Courtyard',
                    status: WritingStatus.outlining,
                    plainText:
                        'You can place a Unit directly inside a Sub-Arc without creating a Chapter first.',
                  ),
                ],
              ),
              // Example of placing a Chapter directly under an Arc (skipping Sub-Arc)
              StoryNode(
                type: NodeType.chapter,
                title: 'Chapter 2: Direct Under Arc',
                status: WritingStatus.outlining,
                plainText:
                    'You can also place a Chapter directly inside an Arc (skipping Sub-Arc) — every page is freely nestable and editable!',
              ),
            ],
          ),
        ],
      ),
    ];
  }
}
