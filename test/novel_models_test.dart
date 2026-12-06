import 'package:flutter_test/flutter_test.dart';
import 'package:novelcraft/models/novel_models.dart';

void main() {
  group('NovelCraft Flexible Hierarchy & Multi-Script Tests', () {
    test('Counts Unicode words across Latin, Devanagari, Odia, Arabic, and Japanese', () {
      expect(countUnicodeWords('Hello world from NovelCraft'), 4);
      expect(countUnicodeWords('कहानी का नया अध्याय'), 4);
      expect(countUnicodeWords('ପ୍ରତ୍ୟେକ ଗଳ୍ପର ଆରମ୍ଭ'), 3);
      expect(countUnicodeWords('كل فصل يفتح باباً جديداً'), 5);
      expect(countUnicodeWords('物語の章'), 4);
    });

    test('Detects RTL scripts accurately', () {
      expect(detectRtlText('مرحبا بالعالم'), isTrue);
      expect(detectRtlText('Hello World'), isFalse);
      expect(detectRtlText('ପ୍ରତ୍ୟେକ ଗଳ୍ପର'), isFalse);
    });

    test('Supports flexible nesting: Arc -> Chapter directly & Sub-Arc -> Unit directly', () {
      final novel = NovelProject(
        title: 'Flexible Story',
        nodes: [
          StoryNode(
            type: NodeType.arc,
            title: 'Arc 1',
            children: [
              // Chapter directly under Arc (skipping Sub-Arc)
              StoryNode(
                type: NodeType.chapter,
                title: 'Chapter 1 (Direct under Arc)',
                plainText: 'Four words right here',
              ),
              StoryNode(
                type: NodeType.subArc,
                title: 'Sub-Arc 1.1',
                children: [
                  // Unit directly under Sub-Arc (skipping Chapter)
                  StoryNode(
                    type: NodeType.unit,
                    title: 'Unit A (Direct under Sub-Arc)',
                    plainText: 'Bold and italic text',
                    spans: const [
                      StyleSpan(start: 0, end: 4, bold: true),
                      StyleSpan(start: 9, end: 15, italic: true),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ],
      );

      final encoded = NovelProject.encodeLibrary([novel]);
      final decoded = NovelProject.decodeLibrary(encoded);

      expect(decoded.length, 1);
      expect(decoded.first.totalArcs, 1);
      expect(decoded.first.totalChapters, 1);
      expect(decoded.first.totalUnits, 1);
      expect(decoded.first.totalWordCount, 8);
      expect(decoded.first.nodes.first.children.first.type, NodeType.chapter);
      expect(decoded.first.nodes.first.children[1].children.first.type, NodeType.unit);
    });
  });
}
