import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_reading/src/reading_parser.dart';

void main() {
  group('parseReadingTokens', () {
    test('普通文本原样返回单个 token', () {
      final tokens = parseReadingTokens('A quiet morning.');
      expect(tokens, hasLength(1));
      expect(tokens.single, isA<ReadingTokenText>());
      expect((tokens.single as ReadingTokenText).text, 'A quiet morning.');
    });

    test('一个标记拆成 文本 / 词 / 文本 三段', () {
      final tokens = parseReadingTokens('She was [[born|born]] in 1920.');
      expect(tokens, hasLength(3));
      expect(tokens[0], isA<ReadingTokenText>());
      expect((tokens[0] as ReadingTokenText).text, 'She was ');
      final word = tokens[1] as ReadingTokenWord;
      expect(word.id, 'born');
      expect(word.text, 'born');
      expect((tokens[2] as ReadingTokenText).text, ' in 1920.');
    });

    test('相邻标记与句首标记都能正确解析', () {
      final tokens = parseReadingTokens('[[library|Books]] [[thursday|Thursday]]');
      expect(tokens.whereType<ReadingTokenWord>().map((t) => t.id), [
        'library',
        'thursday',
      ]);
      expect(tokens.first, isA<ReadingTokenWord>());
    });

    test('未闭合/非法标记保留为普通文本', () {
      final tokens = parseReadingTokens('Before [[broken| after');
      expect(tokens, hasLength(1));
      expect((tokens.single as ReadingTokenText).text, 'Before [[broken| after');
    });
  });

  group('readingPlainText / readingMinutes', () {
    test('标记被还原为显示文本', () {
      expect(
        readingPlainText('He kept six books in her [[bedroom|bedroom]], on a shelf.'),
        'He kept six books in her bedroom, on a shelf.',
      );
    });

    test('分钟数至少为 1 且按 150 词/分钟估算', () {
      expect(readingMinutes(const ['']), 1);
      expect(readingMinutes(List.filled(10, 'word')), 1);
      expect(readingMinutes(List.filled(300, 'word')), 2);
    });
  });
}
