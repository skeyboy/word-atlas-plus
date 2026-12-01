import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_atlas/src/atlas_filter.dart';

AtlasInfo _info() => const AtlasInfo(
      id: 'open',
      name: 'Open',
      count: 4,
      examples: 0,
      illustrated: 0,
      chunk: 100,
      topics: [
        ['thinking', '思考'],
        ['life', '生活'],
      ],
      cefr: ['A1', 'B1'],
    );

List<WordRef> _refs() => [
      const WordRef(
        id: 'w1', word: 'Apple', zh: '苹果', ipa: '',
        cefr: 0, topic: 1, media: 0, order: 0,
      ),
      const WordRef(
        id: 'w2', word: 'Consider', zh: '考虑', ipa: '',
        cefr: 1, topic: 0, media: 0, order: 1,
      ),
      const WordRef(
        id: 'w3', word: 'banana', zh: '香蕉', ipa: '',
        cefr: 0, topic: 0, media: 0, order: 2,
      ),
      const WordRef(
        id: 'w4', word: 'cat', zh: '小猫', ipa: '',
        cefr: 1, topic: 1, media: 0, order: 3,
      ),
    ];

List<WordRef> _filter({
  String query = '',
  String? level,
  String? topic,
}) =>
    filterWordRefs(
      refs: _refs(),
      info: _info(),
      query: query,
      level: level,
      topic: topic,
    );

void main() {
  group('filterWordRefs', () {
    test('无筛选返回全部，顺序保持', () {
      final result = _filter();
      expect(result.length, 4);
      expect(result.map((r) => r.id), ['w1', 'w2', 'w3', 'w4']);
    });

    test('按级别过滤（cefr 索引映射到 info.cefr 标签）', () {
      expect(_filter(level: 'A1').map((r) => r.id), ['w1', 'w3']);
      expect(_filter(level: 'B1').map((r) => r.id), ['w2', 'w4']);
      expect(_filter(level: 'C1'), isEmpty);
    });

    test('按话题过滤（topic 索引映射到 info.topics 键）', () {
      expect(_filter(topic: 'thinking').map((r) => r.id), ['w2', 'w3']);
      expect(_filter(topic: 'life').map((r) => r.id), ['w1', 'w4']);
      expect(_filter(topic: 'food'), isEmpty);
    });

    test('搜索单词不区分大小写', () {
      expect(_filter(query: 'apple').map((r) => r.id), ['w1']);
      expect(_filter(query: 'APPLE').map((r) => r.id), ['w1']);
      expect(_filter(query: 'con').map((r) => r.id), ['w2']);
    });

    test('搜索中文释义', () {
      expect(_filter(query: '苹果').map((r) => r.id), ['w1']);
      expect(_filter(query: '小猫').map((r) => r.id), ['w4']);
    });

    test('首尾空白被忽略', () {
      expect(_filter(query: '  cat  ').map((r) => r.id), ['w4']);
    });

    test('组合筛选取交集', () {
      // B1 + thinking → 只有 w2
      expect(_filter(level: 'B1', topic: 'thinking').map((r) => r.id), ['w2']);
      // A1 + thinking → 只有 w3
      expect(_filter(level: 'A1', topic: 'thinking').map((r) => r.id), ['w3']);
      // 组合 + 搜索词进一步收窄
      expect(_filter(level: 'A1', query: 'b').map((r) => r.id), ['w3']);
      expect(_filter(level: 'A1', query: 'cat'), isEmpty);
    });

    test('无命中返回空列表', () {
      expect(_filter(query: 'zzz'), isEmpty);
    });
  });
}
