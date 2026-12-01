import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_today/src/route_plan.dart';

WordRef _ref(String id, {int cefr = 0}) => WordRef(
      id: id,
      word: id,
      zh: '$id 的释义',
      ipa: 'ipa',
      cefr: cefr,
      topic: 0,
      media: 1,
      order: 0,
    );

CardState _card({int st = 0, double s = 0}) =>
    CardState(due: 0, seen: 1, st: st, s: s);

const _labels = {
  0: 'A1',
  1: 'A2',
  2: 'B1',
  3: 'B2',
  4: 'C1',
  5: 'C2',
};

void main() {
  group('buildLevelStats', () {
    test('固定输出 6 档、升序、缺失级别补零', () {
      final stats = buildLevelStats(
        refs: [_ref('a', cefr: 0), _ref('b', cefr: 0), _ref('c', cefr: 3)],
        cards: const {},
        cefrLabels: _labels,
      );

      expect(stats, hasLength(levelCount));
      expect(stats.map((e) => e.level), [0, 1, 2, 3, 4, 5]);
      expect(stats.map((e) => e.label), ['A1', 'A2', 'B1', 'B2', 'C1', 'C2']);
      expect(stats[0].total, 2);
      expect(stats[3].total, 1);
      for (final empty in [1, 2, 4, 5]) {
        expect(stats[empty].total, 0);
        expect(stats[empty].seen, 0);
        expect(stats[empty].mastered, 0);
      }
    });

    test('cefr 标签缺失时回退内置 A1–C2', () {
      final stats = buildLevelStats(
        refs: [_ref('a', cefr: 2)],
        cards: const {},
        cefrLabels: const {},
      );
      expect(stats[2].label, 'B1');
    });

    test('seen 只统计 Progress.cards 中存在的词条', () {
      final stats = buildLevelStats(
        refs: [_ref('a', cefr: 1), _ref('b', cefr: 1), _ref('c', cefr: 1)],
        cards: {'a': _card(), 'c': _card(st: 1, s: 5)},
        cefrLabels: _labels,
      );
      expect(stats[1].total, 3);
      expect(stats[1].seen, 2);
      expect(stats[1].mastered, 0);
    });

    test('cards 里的词条 id 不在 refs 中时忽略', () {
      final stats = buildLevelStats(
        refs: [_ref('a', cefr: 0)],
        cards: {'ghost': _card(st: 2, s: 100)},
        cefrLabels: _labels,
      );
      expect(stats[0].total, 1);
      expect(stats[0].seen, 0);
      expect(stats[0].mastered, 0);
    });

    test('mastered 边界：st=2 且 s>=21 才算掌握', () {
      final stats = buildLevelStats(
        refs: [
          _ref('exact', cefr: 4),
          _ref('below', cefr: 4),
          _ref('wrongState', cefr: 4),
        ],
        cards: {
          'exact': _card(st: 2, s: 21),
          'below': _card(st: 2, s: 20.9),
          'wrongState': _card(st: 1, s: 30),
        },
        cefrLabels: _labels,
      );
      expect(stats[4].total, 3);
      expect(stats[4].seen, 3);
      expect(stats[4].mastered, 1);
    });

    test('空 refs 输出 6 档全零', () {
      final stats = buildLevelStats(
        refs: const [],
        cards: const {},
        cefrLabels: _labels,
      );
      expect(stats.map((e) => e.total), [0, 0, 0, 0, 0, 0]);
      expect(stats.map((e) => e.seen), [0, 0, 0, 0, 0, 0]);
      expect(stats.map((e) => e.mastered), [0, 0, 0, 0, 0, 0]);
    });
  });

  group('progressOf', () {
    test('total=0 时返回 0，避免除零', () {
      const stat = LevelStat(
        level: 0,
        label: 'A1',
        total: 0,
        seen: 0,
        mastered: 0,
      );
      expect(progressOf(stat), 0);
    });

    test('掌握比例', () {
      const stat = LevelStat(
        level: 2,
        label: 'B1',
        total: 4,
        seen: 4,
        mastered: 3,
      );
      expect(progressOf(stat), closeTo(0.75, 1e-9));
    });
  });

  group('currentLevelOf', () {
    test('startLevel 收敛到 0–5', () {
      expect(currentLevelOf(const AppSettings(startLevel: 3)), 3);
      expect(currentLevelOf(const AppSettings(startLevel: 9)), 5);
      expect(currentLevelOf(const AppSettings(startLevel: -2)), 0);
    });
  });
}
