import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_reading/src/reading_quiz_logic.dart';
import 'package:word_atlas_feature_reading/src/reading_recommend.dart';

ReadingQuiz quiz(String statement, QuizAnswer answer, String why) =>
    ReadingQuiz(statement: statement, answer: answer, why: why);

void main() {
  group('结果分档', () {
    test('全对 / 过半 / 不到半数三档', () {
      expect(readingQuizTier(3, 3), ReadingQuizTier.all);
      expect(readingQuizTier(2, 3), ReadingQuizTier.most);
      expect(readingQuizTier(1, 3), ReadingQuizTier.few);
      expect(readingQuizTier(0, 3), ReadingQuizTier.few);
    });

    test('恰好半数不算过半；空题与超额答对也不崩', () {
      expect(readingQuizTier(1, 2), ReadingQuizTier.few);
      expect(readingQuizTier(0, 0), ReadingQuizTier.few);
      expect(readingQuizTier(9, 3), ReadingQuizTier.all);
    });
  });

  group('有效题过滤与计分', () {
    final quizzes = <ReadingQuiz>[
      quiz('A', QuizAnswer.t, 'whyA'),
      quiz('  ', QuizAnswer.f, 'whyBad'),
      quiz('B', QuizAnswer.f, 'whyB'),
      quiz('C', QuizAnswer.ng, '  '),
      quiz('D', QuizAnswer.ng, 'whyD'),
    ];

    test('无效题干或解析被过滤，仅保留有效题', () {
      final valid = quizQuestions(quizzes);
      expect(valid.map((q) => q.statement), ['A', 'B', 'D']);
      expect(valid.map((q) => q.answer), [
        QuizAnswer.t,
        QuizAnswer.f,
        QuizAnswer.ng,
      ]);
    });

    test('未答完不算完成；答完后按有效题下标计分', () {
      expect(quizRoundComplete(quizzes, const {0: QuizAnswer.t}), isFalse);
      expect(quizRoundComplete(quizzes, {0: QuizAnswer.t, 1: QuizAnswer.f}), isFalse);
      expect(quizCorrectCount(quizzes, {0: QuizAnswer.t, 1: QuizAnswer.t}), 1);

      final answers = <int, QuizAnswer>{
        0: QuizAnswer.t,
        1: QuizAnswer.f,
        2: QuizAnswer.ng,
      };
      expect(quizRoundComplete(quizzes, answers), isTrue);
      expect(quizCorrectCount(quizzes, answers), 3);
    });

    test('结果含总题数、答对数与全对标记；未答完返回 null', () {
      final partial = buildQuizResult(
        articleId: 'r1',
        quizzes: quizzes,
        answers: const {0: QuizAnswer.t},
        at: 100,
      );
      expect(partial, isNull);

      final result = buildQuizResult(
        articleId: 'r1',
        quizzes: quizzes,
        answers: const {0: QuizAnswer.t, 1: QuizAnswer.f, 2: QuizAnswer.ng},
        at: 123,
      );
      expect(result, isNotNull);
      expect(result!.articleId, 'r1');
      expect(result.total, 3);
      expect(result.correct, 3);
      expect(result.allCorrect, isTrue);
      expect(result.at, 123);

      final low = buildQuizResult(
        articleId: 'r1',
        quizzes: quizzes,
        answers: const {0: QuizAnswer.f, 1: QuizAnswer.t, 2: QuizAnswer.t},
        at: 456,
      );
      expect(low!.correct, 0);
      expect(low.allCorrect, isFalse);
      expect(readingQuizTier(low.correct, low.total), ReadingQuizTier.few);
    });
  });

  group('练习记录', () {
    test('只写 read:<id> 键，n+1 / c+correct / last 更新', () {
      const before = <String, DrillRecord>{
        'read:r1': DrillRecord(n: 1, c: 1, last: 10),
        'other': DrillRecord(n: 7, c: 2, last: 11),
      };
      final after = applyReadingDrill(before, 'r1', correct: 1, at: 999);

      expect(readingDrillKey('r1'), 'read:r1');
      expect(after[readingDrillKey('r1')],
          const DrillRecord(n: 2, c: 2, last: 999));
      expect(after['other'], before['other']);
      expect(after.keys, unorderedEquals(['read:r1', 'other']));
    });

    test('第一次练习从 0 起算，重练再次 +1', () {
      final first = applyReadingDrill(const {}, 'r2', correct: 1, at: 100);
      expect(first[readingDrillKey('r2')],
          const DrillRecord(n: 1, c: 1, last: 100));

      final second = applyReadingDrill(first, 'r2', correct: 0, at: 200);
      expect(second[readingDrillKey('r2')],
          const DrillRecord(n: 2, c: 1, last: 200));
    });

    test('纯函数不写入 cards / days / mistakes', () {
      final progress = const Progress(
        cards: {'w1': CardState(due: 1, seen: 1)},
        days: {'2026-12-02': DayStat(n: 1, c: 1, t: 2)},
        mistakes: const ['w1'],
      );
      final drills = applyReadingDrill(
        progress.drills,
        'r3',
        correct: 1,
        at: 300,
      );
      final updated = progress.copyWith(drills: drills);

      expect(updated.cards, progress.cards);
      expect(updated.days, progress.days);
      expect(updated.mistakes, progress.mistakes);
      expect(updated.drills.keys, unorderedEquals([readingDrillKey('r3')]));
    });
  });

  group('反馈文案', () {
    test('答对只替换 {why}；答错替换 {answer} 与 {why}', () {
      final q = quiz('A', QuizAnswer.t, ' 原文在此 ');
      expect(
        quizFeedbackText(
          picked: QuizAnswer.t,
          quiz: q,
          answerLabel: '正确（TRUE）',
          rightTemplate: '答对了。{why}',
          wrongTemplate: '正确答案：{answer}。{why}',
        ),
        '答对了。原文在此',
      );
      expect(
        quizFeedbackText(
          picked: QuizAnswer.f,
          quiz: q,
          answerLabel: '正确（TRUE）',
          rightTemplate: '答对了。{why}',
          wrongTemplate: '正确答案：{answer}。{why}',
        ),
        '正确答案：正确（TRUE）。原文在此',
      );
    });
  });
}
