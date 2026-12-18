import 'dart:convert';
import 'package:uuid/uuid.dart';

const _uuid = Uuid();

/// Regex matching inline image markers placed anywhere inside a page's text: [[IMG:<id>]]
final RegExp inlineImageTokenRegex = RegExp(r'\[\[IMG:([a-zA-Z0-9_-]+)\]\]');

/// An inline picture, sketch, or diagram embedded inside a StoryNode page.
class PageIllustration {
  final String id;
  final String imagePath;
  String caption;

  PageIllustration({
    String? id,
    required this.imagePath,
    this.caption = '',
  }) : id = id ?? _uuid.v4().substring(0, 8);

  String get marker => '[[IMG:$id]]';

  Map<String, dynamic> toJson() => {
        'id': id,
        'imagePath': imagePath,
        'caption': caption,
      };

  factory PageIllustration.fromJson(Map<String, dynamic> json) =>
      PageIllustration(
        id: json['id'] as String?,
        imagePath: json['imagePath'] as String? ?? '',
        caption: json['caption'] as String? ?? '',
      );
}

/// A saved point-in-time draft snapshot (Time Machine) for any StoryNode.
class PageSnapshot {
  final String id;
  final String label;
  final String plainText;
  final DateTime savedAt;

  PageSnapshot({
    String? id,
    required this.label,
    required this.plainText,
    DateTime? savedAt,
  })  : id = id ?? _uuid.v4().substring(0, 8),
        savedAt = savedAt ?? DateTime.now();

  int get wordCount => countUnicodeWords(plainText);

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'plainText': plainText,
        'savedAt': savedAt.toIso8601String(),
      };

  factory PageSnapshot.fromJson(Map<String, dynamic> json) => PageSnapshot(
        id: json['id'] as String?,
        label: json['label'] as String? ?? 'Draft Snapshot',
        plainText: json['plainText'] as String? ?? '',
        savedAt: DateTime.tryParse(json['savedAt'] as String? ?? ''),
      );
}

/// A per-novel Character, Place, Faction, or Artifact entry in the Lore Bible.
class LoreEntry {
  final String id;
  String category; // 'Character', 'Place', 'Faction', 'Item'
  String name;
  String role;
  String traits;
  String backstory;
  String? portraitPath;
  int? kokoroVoiceSid;

  LoreEntry({
    String? id,
    this.category = 'Character',
    required this.name,
    this.role = '',
    this.traits = '',
    this.backstory = '',
    this.portraitPath,
    this.kokoroVoiceSid,
  }) : id = id ?? _uuid.v4().substring(0, 8);

  Map<String, dynamic> toJson() => {
        'id': id,
        'category': category,
        'name': name,
        'role': role,
        'traits': traits,
        'backstory': backstory,
        'portraitPath': portraitPath,
        if (kokoroVoiceSid != null) 'kokoroVoiceSid': kokoroVoiceSid,
      };

  factory LoreEntry.fromJson(Map<String, dynamic> json) => LoreEntry(
        id: json['id'] as String?,
        category: json['category'] as String? ?? 'Character',
        name: json['name'] as String? ?? 'Unnamed',
        role: json['role'] as String? ?? '',
        traits: json['traits'] as String? ?? '',
        backstory: json['backstory'] as String? ?? '',
        portraitPath: json['portraitPath'] as String?,
        kokoroVoiceSid: (json['kokoroVoiceSid'] as num?)?.toInt(),
      );
}

/// A persisted location pin placed on a novel's interactive World Map.
/// A chronological story milestone in a novel's Plot Timeline.
class TimelineEvent {
  final String id;
  final String era;
  final String title;
  final String notes;

  TimelineEvent({
    String? id,
    required this.era,
    required this.title,
    this.notes = '',
  }) : id = id ?? _uuid.v4().substring(0, 8);

  Map<String, dynamic> toJson() => {
        'id': id,
        'era': era,
        'title': title,
        'notes': notes,
      };

  factory TimelineEvent.fromJson(Map<String, dynamic> json) => TimelineEvent(
        id: json['id'] as String?,
        era: json['era'] as String? ?? 'Milestone',
        title: json['title'] as String? ?? 'Event',
        notes: json['notes'] as String? ?? '',
      );
}

class WorldMapPin {
  final String id;
  final String name;
  final String notes;
  final double dx; // 0..1 normalized horizontal position
  final double dy; // 0..1 normalized vertical position

  WorldMapPin({
    String? id,
    required this.name,
    this.notes = '',
    required this.dx,
    required this.dy,
  }) : id = id ?? _uuid.v4();

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'notes': notes,
        'dx': dx,
        'dy': dy,
      };

  factory WorldMapPin.fromJson(Map<String, dynamic> json) => WorldMapPin(
        id: json['id'] as String?,
        name: json['name'] as String? ?? 'Location',
        notes: json['notes'] as String? ?? '',
        dx: ((json['dx'] as num?)?.toDouble() ?? 0.5).clamp(0.03, 0.97),
        dy: ((json['dy'] as num?)?.toDouble() ?? 0.5).clamp(0.03, 0.97),
      );
}

enum WritingProjectType {
  novel('Novel', 'Novels', 'Arc', 'Sub-Arc', 'Chapter', 'Unit'),
  poetry('Poetry', 'Poems', 'Collection', 'Section', 'Poem', 'Stanza'),
  shortStory('Short Story', 'Stories', 'Anthology', 'Act', 'Story', 'Scene'),
  screenplay('Screenplay', 'Scripts', 'Season', 'Episode', 'Scene', 'Beat'),
  journal('Journal & Essays', 'Journals', 'Volume', 'Topic', 'Entry', 'Note'),
  freeform('Freeform', 'Freeform', 'Part', 'Section', 'Page', 'Note');

  const WritingProjectType(
    this.label,
    this.pluralLabel,
    this.arcLabel,
    this.subArcLabel,
    this.chapterLabel,
    this.unitLabel,
  );

  int get distinctColorHex {
    switch (this) {
      case WritingProjectType.novel:
        return 0xFF818CF8; // Soft Indigo
      case WritingProjectType.poetry:
        return 0xFFF472B6; // Dusk Rose
      case WritingProjectType.shortStory:
        return 0xFF38BDF8; // Cyber Cyan
      case WritingProjectType.screenplay:
        return 0xFF10B981; // Emerald
      case WritingProjectType.journal:
        return 0xFFF59E0B; // Warm Amber
      case WritingProjectType.freeform:
        return 0xFF9BA8C7; // Platinum
    }
  }
  final String label;
  final String pluralLabel;
  final String arcLabel;
  final String subArcLabel;
  final String chapterLabel;
  final String unitLabel;

  String defaultLabelFor(NodeType type) {
    switch (type) {
      case NodeType.arc:
        return arcLabel;
      case NodeType.subArc:
        return subArcLabel;
      case NodeType.chapter:
        return chapterLabel;
      case NodeType.unit:
        return unitLabel;
    }
  }

  static WritingProjectType fromName(String? name) {
    return WritingProjectType.values.firstWhere(
      (e) => e.name == name,
      orElse: () => WritingProjectType.novel,
    );
  }
}

enum NodeType {
  arc('Arc', 0xFF6366F1),
  subArc('Sub-Arc', 0xFF14B8A6),
  chapter('Chapter', 0xFFD97706),
  unit('Unit', 0xFF9BA8C7);

  const NodeType(this.label, this.defaultColorValue);
  final String label;
  final int defaultColorValue;

  static NodeType fromName(String? name) {
    return NodeType.values.firstWhere(
      (e) => e.name == name,
      orElse: () => NodeType.unit,
    );
  }
}

enum WritingStatus {
  idea('Idea', 0xFF6B7280),
  outlining('Outlining', 0xFF3B82F6),
  drafting('Drafting', 0xFFD97706),
  revising('Revising', 0xFF8B5CF6),
  complete('Complete', 0xFF10B981);

  const WritingStatus(this.label, this.colorValue);
  final String label;
  final int colorValue;

  static WritingStatus fromName(String? name) {
    return WritingStatus.values.firstWhere(
      (e) => e.name == name,
      orElse: () => WritingStatus.drafting,
    );
  }
}

enum ScriptDirectionMode {
  auto('Auto'),
  ltr('LTR'),
  rtl('RTL');

  const ScriptDirectionMode(this.label);
  final String label;

  static ScriptDirectionMode fromName(String? name) {
    return ScriptDirectionMode.values.firstWhere(
      (e) => e.name == name,
      orElse: () => ScriptDirectionMode.auto,
    );
  }
}

/// Represents a styled range [start, end) inside a node's rich text document.
class StyleSpan {
  final int start;
  final int end;
  final bool bold;
  final bool italic;
  final bool underline;
  final bool strikethrough;
  final int headingLevel; // 0 = body, 1 = H1, 2 = H2, 3 = H3
  final int? highlightColorValue;
  final int? textColorValue;

  const StyleSpan({
    required this.start,
    required this.end,
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.strikethrough = false,
    this.headingLevel = 0,
    this.highlightColorValue,
    this.textColorValue,
  });

  bool get isEmptyStyle =>
      !bold &&
      !italic &&
      !underline &&
      !strikethrough &&
      headingLevel == 0 &&
      highlightColorValue == null &&
      textColorValue == null;

  bool hasSameStyle(StyleSpan other) =>
      bold == other.bold &&
      italic == other.italic &&
      underline == other.underline &&
      strikethrough == other.strikethrough &&
      headingLevel == other.headingLevel &&
      highlightColorValue == other.highlightColorValue &&
      textColorValue == other.textColorValue;

  StyleSpan copyWith({
    int? start,
    int? end,
    bool? bold,
    bool? italic,
    bool? underline,
    bool? strikethrough,
    int? headingLevel,
    int? highlightColorValue,
    bool clearHighlight = false,
    int? textColorValue,
    bool clearTextColor = false,
  }) {
    return StyleSpan(
      start: start ?? this.start,
      end: end ?? this.end,
      bold: bold ?? this.bold,
      italic: italic ?? this.italic,
      underline: underline ?? this.underline,
      strikethrough: strikethrough ?? this.strikethrough,
      headingLevel: headingLevel ?? this.headingLevel,
      highlightColorValue:
          clearHighlight ? null : (highlightColorValue ?? this.highlightColorValue),
      textColorValue:
          clearTextColor ? null : (textColorValue ?? this.textColorValue),
    );
  }

  Map<String, dynamic> toJson() => {
        'start': start,
        'end': end,
        'bold': bold,
        'italic': italic,
        'underline': underline,
        'strikethrough': strikethrough,
        'headingLevel': headingLevel,
        'highlightColorValue': highlightColorValue,
        'textColorValue': textColorValue,
      };

  factory StyleSpan.fromJson(Map<String, dynamic> json) => StyleSpan(
        start: (json['start'] as num?)?.toInt() ?? 0,
        end: (json['end'] as num?)?.toInt() ?? 0,
        bold: json['bold'] == true,
        italic: json['italic'] == true,
        underline: json['underline'] == true,
        strikethrough: json['strikethrough'] == true,
        headingLevel: (json['headingLevel'] as num?)?.toInt() ?? 0,
        highlightColorValue: (json['highlightColorValue'] as num?)?.toInt(),
        textColorValue: (json['textColorValue'] as num?)?.toInt(),
      );
}

/// Flexible recursive story page node with illustrations and draft snapshots.
class StoryNode {
  final String id;
  NodeType type;
  String title;
  String plainText;
  List<StyleSpan> spans;
  List<PageIllustration> illustrations;
  List<PageSnapshot> snapshots;
  String povCharacter;
  String setting;
  String notes;
  int targetWordCount;
  int accentColorValue;
  WritingStatus status;
  ScriptDirectionMode directionMode;
  String fontPreset; // 'system', 'serif', 'sans', 'mono'
  String titleFontPreset; // 'system', 'serif', 'sans', 'mono'
  bool titleItalic;
  bool titleBold;
  bool centerAligned;
  String? moodTrackId;
  String moodAmbient; // 'off', 'rain', 'vinyl'
  String storyBeat;
  String? voiceMemoPath;
  bool isExpanded;
  DateTime createdAt;
  DateTime updatedAt;
  List<StoryNode> children;

  StoryNode({
    String? id,
    required this.type,
    required this.title,
    this.plainText = '',
    List<StyleSpan>? spans,
    List<PageIllustration>? illustrations,
    List<PageSnapshot>? snapshots,
    this.povCharacter = '',
    this.setting = '',
    this.notes = '',
    this.targetWordCount = 1500,
    int? accentColorValue,
    this.status = WritingStatus.drafting,
    this.directionMode = ScriptDirectionMode.auto,
    this.fontPreset = 'system',
    this.titleFontPreset = 'system',
    this.titleItalic = false,
    this.titleBold = true,
    this.centerAligned = false,
    this.moodTrackId,
    this.moodAmbient = 'off',
    this.storyBeat = '',
    this.voiceMemoPath,
    this.isExpanded = true,
    DateTime? createdAt,
    DateTime? updatedAt,
    List<StoryNode>? children,
  })  : id = id ?? _uuid.v4(),
        spans = spans ?? <StyleSpan>[],
        illustrations = illustrations ?? <PageIllustration>[],
        snapshots = snapshots ?? <PageSnapshot>[],
        accentColorValue = accentColorValue ?? type.defaultColorValue,
        createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now(),
        children = children ?? <StoryNode>[];

  PageIllustration? illustrationById(String targetId) {
    for (final img in illustrations) {
      if (img.id == targetId) return img;
    }
    return null;
  }

  String? _cachedWordCountText;
  int _cachedWordCount = 0;

  /// Words directly inside this page (excluding inline [[IMG:...]] markers),
  /// memoized by string identity so UI rebuilds stay O(1) across 300+ units.
  int get ownWordCount {
    if (identical(_cachedWordCountText, plainText)) return _cachedWordCount;
    _cachedWordCountText = plainText;
    _cachedWordCount = countUnicodeWords(plainText);
    return _cachedWordCount;
  }

  /// Total words including this page and all nested sub-pages.
  int get totalWordCount =>
      ownWordCount + children.fold(0, (sum, child) => sum + child.totalWordCount);

  int countByType(NodeType target) {
    final self = type == target ? 1 : 0;
    return self + children.fold(0, (sum, child) => sum + child.countByType(target));
  }

  List<NodeType> get suggestedChildTypes {
    switch (type) {
      case NodeType.arc:
        return const [NodeType.subArc, NodeType.chapter, NodeType.unit, NodeType.arc];
      case NodeType.subArc:
        return const [NodeType.chapter, NodeType.unit, NodeType.subArc];
      case NodeType.chapter:
        return const [NodeType.unit, NodeType.chapter];
      case NodeType.unit:
        return const [NodeType.unit, NodeType.chapter];
    }
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.name,
        'title': title,
        'plainText': plainText,
        'spans': spans.map((s) => s.toJson()).toList(),
        'illustrations': illustrations.map((i) => i.toJson()).toList(),
        'snapshots': snapshots.map((s) => s.toJson()).toList(),
        'povCharacter': povCharacter,
        'setting': setting,
        'notes': notes,
        'targetWordCount': targetWordCount,
        'accentColorValue': accentColorValue,
        'status': status.name,
        'directionMode': directionMode.name,
        'fontPreset': fontPreset,
        'titleFontPreset': titleFontPreset,
        'titleItalic': titleItalic,
        'titleBold': titleBold,
        'centerAligned': centerAligned,
        'moodTrackId': moodTrackId,
        'moodAmbient': moodAmbient,
        'storyBeat': storyBeat,
        'voiceMemoPath': voiceMemoPath,
        'isExpanded': isExpanded,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'children': children.map((c) => c.toJson()).toList(),
      };

  factory StoryNode.fromJson(Map<String, dynamic> json) {
    final parsedType = NodeType.fromName(json['type'] as String?);
    return StoryNode(
      id: json['id'] as String?,
      type: parsedType,
      title: json['title'] as String? ?? 'Untitled ${parsedType.label}',
      plainText: json['plainText'] as String? ?? '',
      spans: (json['spans'] as List<dynamic>? ?? [])
          .map((e) => StyleSpan.fromJson(e as Map<String, dynamic>))
          .toList(),
      illustrations: (json['illustrations'] as List<dynamic>? ?? [])
          .map((e) => PageIllustration.fromJson(e as Map<String, dynamic>))
          .toList(),
      snapshots: (json['snapshots'] as List<dynamic>? ?? [])
          .map((e) => PageSnapshot.fromJson(e as Map<String, dynamic>))
          .toList(),
      povCharacter: json['povCharacter'] as String? ?? '',
      setting: json['setting'] as String? ?? '',
      notes: json['notes'] as String? ?? '',
      targetWordCount: (json['targetWordCount'] as num?)?.toInt() ?? 1500,
      accentColorValue:
          (json['accentColorValue'] as num?)?.toInt() ?? parsedType.defaultColorValue,
      status: WritingStatus.fromName(json['status'] as String?),
      directionMode: ScriptDirectionMode.fromName(json['directionMode'] as String?),
      fontPreset: json['fontPreset'] as String? ?? 'system',
      titleFontPreset: json['titleFontPreset'] as String? ?? 'system',
      titleItalic: json['titleItalic'] == true,
      titleBold: json['titleBold'] != false,
      centerAligned: json['centerAligned'] == true,
      moodTrackId: json['moodTrackId'] as String?,
      moodAmbient: json['moodAmbient'] as String? ?? 'off',
      storyBeat: json['storyBeat'] as String? ?? '',
      voiceMemoPath: json['voiceMemoPath'] as String?,
      isExpanded: json['isExpanded'] != false,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? ''),
      children: (json['children'] as List<dynamic>? ?? [])
          .map((e) => StoryNode.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

/// Root Level: A Novel Project with flexible hierarchy, Covers, Lore Bible,
/// World Map pins, and Daily Word Log for Writing Streaks.
class NovelProject {
  final String id;
  String title;
  String author;
  WritingProjectType projectType;
  bool isPinned;
  String genre;
  String synopsis;
  String authorsNote;
  int coverColorValue;
  String? frontCoverPath;
  String? backCoverPath;
  String backCoverBlurb;
  DateTime createdAt;
  DateTime updatedAt;
  Map<String, String> hierarchyLabels;
  String? worldMapImagePath;
  List<WorldMapPin> worldMapPins;
  List<LoreEntry> loreEntries;
  List<TimelineEvent> timelineEvents;
  int dailyWordGoal;
  Map<String, int> dailyWordLog; // 'YYYY-MM-DD' -> words added that day
  List<StoryNode> nodes;

  NovelProject({
    String? id,
    required this.title,
    this.author = '',
    this.projectType = WritingProjectType.novel,
    this.isPinned = false,
    this.genre = 'Fiction',
    this.synopsis = '',
    this.authorsNote = '',
    this.coverColorValue = 0xFF312E81,
    this.frontCoverPath,
    this.backCoverPath,
    this.backCoverBlurb = '',
    DateTime? createdAt,
    DateTime? updatedAt,
    Map<String, String>? hierarchyLabels,
    this.worldMapImagePath,
    List<WorldMapPin>? worldMapPins,
    List<LoreEntry>? loreEntries,
    List<TimelineEvent>? timelineEvents,
    this.dailyWordGoal = 500,
    Map<String, int>? dailyWordLog,
    List<StoryNode>? nodes,
  })  : id = id ?? _uuid.v4(),
        hierarchyLabels = hierarchyLabels ?? <String, String>{},
        worldMapPins = worldMapPins ?? <WorldMapPin>[],
        loreEntries = loreEntries ?? <LoreEntry>[],
        timelineEvents = timelineEvents ?? <TimelineEvent>[],
        dailyWordLog = dailyWordLog ?? <String, int>{},
        createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now(),
        nodes = nodes ?? <StoryNode>[];

  String labelForType(NodeType type) {
    final custom = hierarchyLabels[type.name]?.trim();
    if (custom != null && custom.isNotEmpty) return custom;
    return projectType.defaultLabelFor(type);
  }

  String shortTagForType(NodeType type) {
    final lbl = labelForType(type);
    if (lbl == 'Chapter') return 'CH';
    if (lbl == 'Sub-Arc') return 'SUB';
    return lbl.length <= 4 ? lbl.toUpperCase() : lbl.substring(0, 4).toUpperCase();
  }

  int get totalWordCount => nodes.fold(0, (sum, n) => sum + n.totalWordCount);
  int get totalArcs => nodes.fold(0, (sum, n) => sum + n.countByType(NodeType.arc));
  int get totalChapters =>
      nodes.fold(0, (sum, n) => sum + n.countByType(NodeType.chapter));
  int get totalUnits => nodes.fold(0, (sum, n) => sum + n.countByType(NodeType.unit));

  int get currentStreakDays {
    int streak = 0;
    var day = DateTime.now();
    for (int i = 0; i < 365; i++) {
      final key =
          '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
      if ((dailyWordLog[key] ?? 0) > 0) {
        streak++;
      } else if (i > 0) {
        break;
      }
      day = day.subtract(const Duration(days: 1));
    }
    return streak;
  }

  int get todayWords {
    final now = DateTime.now();
    final key =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    return dailyWordLog[key] ?? 0;
  }

  String toMarkdown() {
    final buffer = StringBuffer();
    buffer.writeln('# $title');
    if (author.isNotEmpty) buffer.writeln('**Author:** $author');
    if (genre.isNotEmpty) buffer.writeln('**Genre:** $genre');
    if (synopsis.isNotEmpty) {
      buffer.writeln();
      buffer.writeln('> $synopsis');
    }
    buffer.writeln();

    void writeNode(StoryNode node, int depth) {
      final hashes = '#' * (depth.clamp(2, 6));
      buffer.writeln('$hashes ${node.title}');
      if (node.plainText.trim().isNotEmpty) {
        buffer.writeln();
        final resolved = node.plainText.replaceAllMapped(inlineImageTokenRegex, (m) {
          final img = node.illustrationById(m.group(1) ?? '');
          if (img == null) return '';
          final cap = img.caption.isEmpty ? 'Illustration' : img.caption;
          return '\n![$cap](${img.imagePath})\n';
        });
        buffer.writeln(resolved);
        buffer.writeln();
      }
      for (final child in node.children) {
        writeNode(child, depth + 1);
      }
    }

    for (final node in nodes) {
      writeNode(node, 2);
    }
    if (backCoverBlurb.trim().isNotEmpty) {
      buffer.writeln('---');
      buffer.writeln();
      buffer.writeln('## Back Cover');
      buffer.writeln(backCoverBlurb.trim());
    }
    return buffer.toString();
  }

  String toPlainText() {
    final buffer = StringBuffer();
    buffer.writeln(title.toUpperCase());
    if (author.isNotEmpty) buffer.writeln('By $author');
    if (genre.isNotEmpty) buffer.writeln('Genre: $genre');
    buffer.writeln('=' * 40);
    buffer.writeln();

    void writeNode(StoryNode node) {
      buffer.writeln(node.title.toUpperCase());
      buffer.writeln('-' * (node.title.length.clamp(4, 36)));
      final cleaned = node.plainText.replaceAllMapped(inlineImageTokenRegex, (m) {
        final img = node.illustrationById(m.group(1) ?? '');
        if (img == null) return '';
        return img.caption.isEmpty
            ? '\n[Illustration]\n'
            : '\n[Illustration: ${img.caption}]\n';
      }).trim();
      if (cleaned.isNotEmpty) {
        buffer.writeln(cleaned);
        buffer.writeln();
      }
      for (final child in node.children) {
        writeNode(child);
      }
    }

    for (final node in nodes) {
      writeNode(node);
    }
    if (backCoverBlurb.trim().isNotEmpty) {
      buffer.writeln('=' * 40);
      buffer.writeln('BACK COVER');
      buffer.writeln(backCoverBlurb.trim());
    }
    return buffer.toString();
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'author': author,
        'projectType': projectType.name,
        'isPinned': isPinned,
        'genre': genre,
        'synopsis': synopsis,
        'authorsNote': authorsNote,
        'coverColorValue': coverColorValue,
        'frontCoverPath': frontCoverPath,
        'backCoverPath': backCoverPath,
        'backCoverBlurb': backCoverBlurb,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'hierarchyLabels': hierarchyLabels,
        'worldMapImagePath': worldMapImagePath,
        'worldMapPins': worldMapPins.map((p) => p.toJson()).toList(),
        'loreEntries': loreEntries.map((l) => l.toJson()).toList(),
        'timelineEvents': timelineEvents.map((t) => t.toJson()).toList(),
        'dailyWordGoal': dailyWordGoal,
        'dailyWordLog': dailyWordLog,
        'nodes': nodes.map((n) => n.toJson()).toList(),
      };

  factory NovelProject.fromJson(Map<String, dynamic> json) {
    final rawNodes = json['nodes'] as List<dynamic>?;
    final rawPins = json['worldMapPins'] as List<dynamic>?;
    final rawLore = json['loreEntries'] as List<dynamic>?;
    final rawLog = json['dailyWordLog'] as Map<String, dynamic>?;
    return NovelProject(
      id: json['id'] as String?,
      title: json['title'] as String? ?? 'Untitled Novel',
      author: json['author'] as String? ?? '',
      projectType: WritingProjectType.fromName(json['projectType'] as String?),
      isPinned: json['isPinned'] == true,
      genre: json['genre'] as String? ?? 'Fiction',
      synopsis: json['synopsis'] as String? ?? '',
      authorsNote: json['authorsNote'] as String? ?? '',
      coverColorValue: (json['coverColorValue'] as num?)?.toInt() ?? 0xFF312E81,
      frontCoverPath: json['frontCoverPath'] as String?,
      backCoverPath: json['backCoverPath'] as String?,
      backCoverBlurb: json['backCoverBlurb'] as String? ?? '',
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? ''),
      hierarchyLabels: (json['hierarchyLabels'] as Map<String, dynamic>?)
          ?.map((k, v) => MapEntry(k, v.toString())),
      worldMapImagePath: json['worldMapImagePath'] as String?,
      worldMapPins: (rawPins ?? [])
          .map((e) => WorldMapPin.fromJson(e as Map<String, dynamic>))
          .toList(),
      timelineEvents: (json['timelineEvents'] as List<dynamic>? ?? [])
          .map((e) => TimelineEvent.fromJson(e as Map<String, dynamic>))
          .toList(),
      loreEntries: (rawLore ?? [])
          .map((e) => LoreEntry.fromJson(e as Map<String, dynamic>))
          .toList(),
      dailyWordGoal: (json['dailyWordGoal'] as num?)?.toInt() ?? 500,
      dailyWordLog: rawLog?.map((k, v) => MapEntry(k, (v as num).toInt())),
      nodes: (rawNodes ?? [])
          .map((e) => StoryNode.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  static String encodeLibrary(List<NovelProject> novels) =>
      const JsonEncoder.withIndent('  ')
          .convert(novels.map((n) => n.toJson()).toList());

  static List<NovelProject> decodeLibrary(String rawJson) {
    final decoded = jsonDecode(rawJson) as List<dynamic>;
    return decoded
        .map((e) => NovelProject.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}

int countUnicodeWords(String text) {
  final trimmed = text.replaceAll(inlineImageTokenRegex, ' ').trim();
  if (trimmed.isEmpty) return 0;

  final cjkRegex = RegExp(r'[\u4E00-\u9FFF\u3040-\u30FF\uAC00-\uD7AF]');
  final cjkCount = cjkRegex.allMatches(trimmed).length;
  final withoutCjk = trimmed.replaceAll(cjkRegex, ' ').trim();
  if (withoutCjk.isEmpty) return cjkCount;

  final spaceWords = withoutCjk
      .split(RegExp(r'\s+'))
      .where((token) => token.isNotEmpty)
      .length;
  return cjkCount + spaceWords;
}

bool detectRtlText(String text) {
  final stripped = text.replaceAll(inlineImageTokenRegex, ' ');
  for (final rune in stripped.runes) {
    if ((rune >= 0x0590 && rune <= 0x08FF) ||
        (rune >= 0xFB50 && rune <= 0xFDFF) ||
        (rune >= 0xFE70 && rune <= 0xFEFF)) {
      return true;
    }
    if ((rune >= 0x0041 && rune <= 0x02AF) ||
        (rune >= 0x0370 && rune <= 0x052F) ||
        (rune >= 0x0900 && rune <= 0x0DFF) ||
        (rune >= 0x4E00 && rune <= 0x9FFF)) {
      return false;
    }
  }
  return false;
}


/// A recently deleted project or story page kept safely in Trash for 30 days.
class TrashItem {
  final String id;
  final String title;
  final bool isProject;
  final String? parentNovelId;
  final DateTime deletedAt;
  final Map<String, dynamic> payload;

  TrashItem({
    String? id,
    required this.title,
    required this.isProject,
    this.parentNovelId,
    DateTime? deletedAt,
    required this.payload,
  })  : id = id ?? _uuid.v4().substring(0, 8),
        deletedAt = deletedAt ?? DateTime.now();

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'isProject': isProject,
        'parentNovelId': parentNovelId,
        'deletedAt': deletedAt.toIso8601String(),
        'payload': payload,
      };

  factory TrashItem.fromJson(Map<String, dynamic> json) => TrashItem(
        id: json['id'] as String?,
        title: json['title'] as String? ?? 'Deleted Item',
        isProject: json['isProject'] == true,
        parentNovelId: json['parentNovelId'] as String?,
        deletedAt: DateTime.tryParse(json['deletedAt'] as String? ?? ''),
        payload: Map<String, dynamic>.from(json['payload'] as Map? ?? {}),
      );
}
