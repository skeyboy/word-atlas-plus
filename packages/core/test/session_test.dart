import 'dart:convert';

import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';

WordRef ref(String id, String word, String zh, {int cefr = 4, int media = 0, int order = 0}) =>
    WordRef(id: id, word: word, zh: zh, ipa: '', cefr: cefr, topic: 0, media: media, order: order);

void main() {
  final refs = [
    ref('apple', 'apple', 'n. 苹果', media: MediaFlag.img, order: 0),
    ref('banana', 'banana', 'n. 香蕉', media: MediaFlag.img | MediaFlag.uk, order: 1),
    ref('cherry', 'cherry', 'n. 樱桃', media: MediaFlag.us, order: 2),
    ref('date', 'date', 'n. 日期', order: 3),
    ref('elder', 'elder', 'adj. 年长的', order: 4),
    ref('fig', 'fig', 'n. 无花果', media: MediaFlag.img, order: 5),
    ref('grape', 'grape', 'n. 葡萄', media: MediaFlag.img | MediaFlag.uk, order: 6),
    ref('honey', 'honey', 'n. 蜂蜜', media: MediaFlag.uk, order: 7),
  ];

  final service = StudySessionService(refs);
  final now = DateTime(2026, 1, 1, 9);
  final progress = Progress();
  const settings = AppSettings();

  group('题型选择', () {
    test('有图新词大概率出图片题，无图新词不出图片题', () {
      final withImg = service.quizKind(refs[0], null, settings, 42);
      final noImg = service.quizKind(refs[3], null, settings, 42);
      expect(withImg, anyOf(QuizKind.picture, QuizKind.meaning, QuizKind.listen));
      expect(noImg, isNot(QuizKind.picture));
    });

    test('高稳定度且开启拼写时优先拼写题', () {
      final card = service.fsrs.review(null, Rating.good, now);
      final mature = card.copyWith(s: 6, st: FsrsScheduler.stateReview);
      expect(service.quizKind(refs[3], mature, settings, 1), QuizKind.spell);
    });
  });

  group('干扰项', () {
    test('返回 4 个选项、含正确答案且互不重复', () {
      for (var seed = 0; seed < 20; seed++) {
        final options = service.distractors(refs[0], QuizKind.meaning, seed);
        expect(options.length, 4);
        expect(options.contains('apple'), isTrue);
        expect(options.toSet().length, options.length);
      }
    });

    test('听音/图片题的干扰项不与答案释义重叠', () {
      final options = service.distractors(refs[0], QuizKind.listen, 7);
      final words = options.map((id) => service.byId[id]!.word).toList();
      expect(words, hasLength(4));
      final answerSenses = senses(refs[0].zh);
      for (final id in options.where((id) => id != 'apple')) {
        expect(senses(service.byId[id]!.zh).intersection(answerSenses), isEmpty);
      }
    });
  });

  group('今日计划与会话', () {
    test('按 startLevel 优先取新词，dailyNew 限制数量', () {
      final plan = service.todayPlan(progress, settings.copyWith(dailyNew: 3, startLevel: 4));
      expect(plan.fresh.length, 3);
      expect(plan.fresh, ['apple', 'banana', 'cherry']);
      final plan2 = service.todayPlan(progress, settings.copyWith(dailyNew: 3, startLevel: 5));
      expect(plan2.fresh.length, 3);
    });

    test('到期词按 due 排序进入复习队列', () {
      final p = progress.copyWith(cards: {
        'apple': service.fsrs.newCard(now).copyWith(due: now.subtract(const Duration(days: 1)).millisecondsSinceEpoch),
        'banana': service.fsrs.newCard(now).copyWith(due: now.subtract(const Duration(hours: 2)).millisecondsSinceEpoch),
      });
      expect(service.dueIds(p, now: now), ['apple', 'banana']);
    });

    test('会话：复习先于新词，新词成组 intro+quiz', () {
      final p = progress.copyWith(cards: {
        'apple': service.fsrs.newCard(now).copyWith(due: now.subtract(const Duration(days: 1)).millisecondsSinceEpoch),
      });
      final session = service.buildSession(p, settings.copyWith(dailyNew: 4), now: now);
      expect(session.reviewIds, ['apple']);
      expect(session.newIds, ['banana', 'cherry', 'date', 'elder']);
      expect(session.steps.first.map(intro: (_) => false, quiz: (_) => true), isTrue);
      // 复习在最前
      expect(session.steps.first.map(intro: (i) => i.id, quiz: (q) => q.id), 'apple');
      // 新词组：5 个 intro + 5 个 quiz？不——dailyNew=4，仅 4 个新词一组
      expect(session.steps.whereType<StudyIntro>().length, 4);
      expect(session.steps.whereType<StudyQuiz>().length, 5);
    });

    test('仅指定 ids 时按是否已学划分复习与新词', () {
      final p = progress.copyWith(cards: {'apple': service.fsrs.newCard(now)});
      final session = service.buildSession(p, settings, ids: ['apple', 'banana', 'grape'], now: now);
      expect(session.reviewIds, ['apple']);
      expect(session.newIds, ['banana', 'grape']);
    });
  });

  group('progressExempt（practice 语义）', () {
    test('默认会话不豁免进度，显式传入时标记豁免', () {
      final normal = service.buildSession(progress, settings, now: now);
      expect(normal.progressExempt, isFalse);
      final p = progress.copyWith(cards: {'apple': service.fsrs.newCard(now)});
      final exempt = service.buildSession(
        p,
        settings,
        ids: ['apple'],
        reviewOnly: true,
        progressExempt: true,
        now: now,
      );
      expect(exempt.progressExempt, isTrue);
      // 豁免只影响记账语义，不改变会话内容本身。
      expect(exempt.reviewIds, ['apple']);
      expect(exempt.newIds, isEmpty);
    });

    test('ActiveSession JSON 往返保留 progressExempt', () {
      final session = service.buildSession(progress, settings, progressExempt: true, now: now);
      final decoded = ActiveSession.fromJson(
        (jsonDecode(jsonEncode(session.toJson())) as Map<String, dynamic>),
      );
      expect(decoded, session);
      expect(decoded.progressExempt, isTrue);
    });
  });

  group('评分与统计', () {
    test('答错一律 Again，提示降为 Hard', () {
      expect(service.gradeFor(QuizKind.meaning, correct: false, ms: 1000), Rating.again);
      expect(service.gradeFor(QuizKind.meaning, correct: true, ms: 1000, hinted: true), Rating.hard);
      expect(service.gradeFor(QuizKind.meaning, correct: true, ms: 1000), Rating.good);
      expect(service.gradeFor(QuizKind.meaning, correct: true, ms: 12000), Rating.hard);
      expect(service.gradeFor(QuizKind.spell, correct: true, ms: 5000), Rating.easy);
    });

    test('统计正确率', () {
      final session = ActiveSession(
        id: 's1',
        started: 0,
        steps: const [],
        index: 0,
        graded: const {'a': Rating.good, 'b': Rating.again, 'c': Rating.easy},
      );
      final stats = service.sessionStats(session);
      expect(stats.total, 3);
      expect(stats.correct, 2);
      expect(stats.accuracy, 67);
    });
  });
}
