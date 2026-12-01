import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_today/src/route_plan.dart';
import 'package:word_atlas_feature_today/src/topic_tiles.dart';

AtlasInfo _info({List<List<String>>? topics}) => AtlasInfo(
      id: 'open',
      name: 'Open',
      count: 6,
      examples: 0,
      illustrated: 0,
      chunk: 100,
      topics: topics ??
          const [
            ['thinking', '思考'],
            ['life', '生活'],
            ['nature', '自然'],
          ],
      cefr: const ['A1', 'B1'],
    );

WordRef _ref(String id, {int topic = 0}) => WordRef(
      id: id,
      word: id,
      zh: '$id 的释义',
      ipa: 'ipa',
      cefr: 0,
      topic: topic,
      media: 1,
      order: 0,
    );

CardState _card({int st = 0, double s = 0}) =>
    CardState(due: 0, seen: 1, st: st, s: s);

void main() {
  group('topicTiles', () {
    test('多话题分别统计 total / seen / mastered', () {
      final tiles = topicTiles(
        info: _info(),
        refs: [
          _ref('a', topic: 0),
          _ref('b', topic: 0),
          _ref('c', topic: 1),
        ],
        cards: {
          'a': _card(),
          'b': _card(st: 2, s: 30),
          'c': _card(st: 2, s: 25),
        },
      );

      expect(tiles, hasLength(3));
      expect(tiles[0].total, 2);
      expect(tiles[0].seen, 2);
      expect(tiles[0].mastered, 1);
      expect(tiles[1].total, 1);
      expect(tiles[1].seen, 1);
      expect(tiles[1].mastered, 1);
      expect(tiles[2].total, 0);
      expect(tiles[2].seen, 0);
      expect(tiles[2].mastered, 0);
    });

    test('无任何进度时 seen / mastered 全 0，total 照常统计', () {
      final tiles = topicTiles(
        info: _info(),
        refs: [_ref('a', topic: 0), _ref('b', topic: 2)],
        cards: const {},
      );
      expect(tiles.map((e) => e.total), [1, 0, 1]);
      expect(tiles.map((e) => e.seen), [0, 0, 0]);
      expect(tiles.map((e) => e.mastered), [0, 0, 0]);
    });

    test('空 refs 输出全部话题且计数为 0', () {
      final tiles = topicTiles(
        info: _info(),
        refs: const [],
        cards: {'ghost': _card(st: 2, s: 99)},
      );
      expect(tiles.map((e) => e.key), ['thinking', 'life', 'nature']);
      expect(tiles.every((e) => e.total == 0 && e.seen == 0), isTrue);
      expect(tiles.every((e) => e.mastered == 0), isTrue);
    });

    test('topics 为空时不崩且返回空列表', () {
      final tiles = topicTiles(
        info: _info(topics: const []),
        refs: [_ref('a', topic: 0)],
        cards: {'a': _card()},
      );
      expect(tiles, isEmpty);
    });

    test('topic 越界的词条被忽略，不错位到其它话题', () {
      final tiles = topicTiles(
        info: _info(),
        refs: [
          _ref('ok', topic: 1),
          _ref('negative', topic: -1),
          _ref('overflow', topic: 9),
        ],
        cards: {
          'ok': _card(),
          'negative': _card(),
          'overflow': _card(),
        },
      );
      expect(tiles.map((e) => e.total), [0, 1, 0]);
      expect(tiles.map((e) => e.seen), [0, 1, 0]);
    });

    test('mastered 判定与 route_plan 的 isMasteredCard 同口径', () {
      final exact = _card(st: 2, s: 21);
      final below = _card(st: 2, s: 20.9);
      final wrongState = _card(st: 1, s: 30);
      final tiles = topicTiles(
        info: _info(),
        refs: [
          _ref('exact', topic: 0),
          _ref('below', topic: 0),
          _ref('wrongState', topic: 0),
        ],
        cards: {'exact': exact, 'below': below, 'wrongState': wrongState},
      );
      expect(tiles[0].mastered, 1);
      expect(
        tiles[0].mastered,
        [exact, below, wrongState].where(isMasteredCard).length,
      );
    });

    test('顺序、index、key、label 与 info.topics 一致', () {
      final info = _info();
      final tiles = topicTiles(info: info, refs: const [], cards: const {});
      expect(tiles.map((e) => e.index), [0, 1, 2]);
      expect(tiles.map((e) => e.key), info.topics.map((e) => e[0]));
      expect(tiles.map((e) => e.label), info.topics.map((e) => e[1]));
    });

    test('显示名缺失时回退 key，不出现空标签', () {
      final tiles = topicTiles(
        info: _info(topics: const [
          ['thinking'],
          ['life', ''],
        ]),
        refs: const [],
        cards: const {},
      );
      expect(tiles[0].label, 'thinking');
      expect(tiles[1].label, 'life');
    });
  });
}
