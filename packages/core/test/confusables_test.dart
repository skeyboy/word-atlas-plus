import 'dart:convert';

import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';

/// 全部为合成数据；线上 confusables.json 是未授权私有数据，不得入库。
ConfusableGroup _group(
  String id, {
  String cefr = '',
}) =>
    ConfusableGroup(
      id: id,
      words: [
        ConfusableWord(word: 'adapt', pos: 'v', zh: '适应', cefr: cefr),
        ConfusableWord(word: 'adopt', pos: 'v', zh: '采纳', cefr: cefr),
      ],
      core: 'adapt vs adopt',
      cefr: cefr,
      points: const <String>['adapt to', 'adopt a plan'],
      examples: const <ConfusableExample>[
        ConfusableExample(en: 'We adapt quickly.', zh: '我们很快适应。'),
      ],
      quizzes: const <ConfusableQuiz>[
        ConfusableQuiz(
          prompt: '___ to the new rule',
          options: <String>['adapt', 'adopt'],
          answer: '0',
          explanation: 'adapt to',
        ),
      ],
    );

void main() {
  group('Confusables 纯逻辑', () {
    test('drill key 为 conf:<id>，c>=3 视为通过', () {
      expect(confusableDrillKey('g1'), 'conf:g1');
      expect(confusablePassed(null), isFalse);
      expect(confusablePassed(DrillRecord(n: 1, c: 2, last: 0)), isFalse);
      expect(confusablePassed(DrillRecord(n: 2, c: 3, last: 0)), isTrue);
    });

    test('难度来自 cefr；缺失时不硬造', () {
      expect(confusableDifficulty(_group('a', cefr: 'A1')), 0);
      expect(confusableDifficulty(_group('a', cefr: 'B2')), 3);
      expect(confusableDifficulty(_group('a', cefr: '3')), 3);
      expect(confusableDifficulty(_group('a')), isNull);
      expect(confusableDifficulty(_group('a', cefr: 'unknown')), isNull);
    });

    test('筛选：全部 / 通过状态 / 难度，缺难度只在不限制难度时保留', () {
      final groups = <ConfusableGroup>[
        _group('g1', cefr: 'A2'),
        _group('g2', cefr: 'C1'),
        _group('g3'),
      ];
      final drills = <String, DrillRecord>{
        'conf:g1': DrillRecord(n: 1, c: 3, last: 0),
      };
      expect(
        filterConfusableGroups(groups).map((e) => e.id),
        <String>['g1', 'g2', 'g3'],
      );
      expect(
        filterConfusableGroups(
          groups,
          drills: drills,
          status: ConfusableStatusFilter.passed,
        ).map((e) => e.id),
        <String>['g1'],
      );
      expect(
        filterConfusableGroups(
          groups,
          drills: drills,
          status: ConfusableStatusFilter.pending,
        ).map((e) => e.id),
        <String>['g2', 'g3'],
      );
      expect(
        filterConfusableGroups(groups, cefrLevels: <int>{1}).map((e) => e.id),
        <String>['g1'],
      );
      expect(filterConfusableGroups(groups, cefrLevels: <int>{0}), isEmpty);
    });

    test('小测判定支持下标与文本', () {
      final quiz = _group('q').quizzes.single;
      expect(confusableCorrectIndex(quiz), 0);
      expect(judgeConfusableQuiz(quiz, 0), isTrue);
      expect(judgeConfusableQuiz(quiz, 'A'), isTrue);
      expect(judgeConfusableQuiz(quiz, 'adapt'), isTrue);
      expect(judgeConfusableQuiz(quiz, 1), isFalse);
      expect(judgeConfusableQuiz(quiz, 'adopt'), isFalse);
      final textual = ConfusableQuiz(
        options: const <String>['affect', 'effect'],
        answer: 'effect',
      );
      expect(judgeConfusableQuiz(textual, 1), isTrue);
      expect(judgeConfusableQuiz(textual, 'effect'), isTrue);
    });

    test('组 JSON 往返保留词组、例句与小测', () {
      final group = _group('r1', cefr: 'B1');
      final decoded =
          jsonDecode(jsonEncode(group.toJson())) as Map<String, dynamic>;
      final restored = ConfusableGroup.fromJson(decoded);
      expect(restored, group);
      expect(restored.words, hasLength(2));
      expect(restored.examples, hasLength(1));
      expect(restored.quizzes, hasLength(1));
    });
  });

  group('专项 drill 记录', () {
    test('mergeDrillRecord 累加轮次与答对数，保留 {n,c,last}', () {
      final first = mergeDrillRecord(null, correct: 3, total: 3, now: 100);
      expect(first, DrillRecord(n: 1, c: 3, last: 100));
      final second = mergeDrillRecord(first, correct: 2, total: 4, now: 200);
      expect(second, DrillRecord(n: 2, c: 5, last: 200));
      final clamped = mergeDrillRecord(second, correct: 9, total: 2, now: 300);
      expect(clamped.c, 7);
      expect(
        withDrillRecord(<String, DrillRecord>{'keep': first}, 'para:w', second),
        <String, DrillRecord>{'keep': first, 'para:w': second},
      );
    });
  });
}
