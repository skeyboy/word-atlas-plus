import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';

Progress _progress({Map<String, DayStat> days = const {}, Set<String> seen = const {}}) {
  final cards = {
    for (final id in seen) id: const CardState(due: 0, seen: 1),
  };
  return Progress(cards: cards, days: days);
}

List<WordRef> _refs(List<int> cefrs) => [
      for (var i = 0; i < cefrs.length; i++)
        WordRef(
          id: 'w$i',
          word: 'word$i',
          zh: '释义$i',
          ipa: '',
          cefr: cefrs[i],
          topic: 0,
          media: 0,
          order: i,
        ),
    ];

AppSettings _settings({
  String examDate = '',
  double band = 6.5,
  int dailyNew = 10,
  bool planAuto = false,
  int startLevel = 0,
}) =>
    AppSettings(
      examDate: examDate,
      targetBand: band,
      dailyNew: dailyNew,
      planAuto: planAuto,
      startLevel: startLevel,
    );

DateTime _d(String iso) {
  final p = DateTime.parse(iso);
  return DateTime(p.year, p.month, p.day);
}

void main() {
  group('computeExamPlan', () {
    test('无考试日期 → none，effectiveDaily 取 settings.dailyNew', () {
      final plan = computeExamPlan(
        refs: _refs([2, 3]),
        progress: _progress(),
        settings: _settings(),
        today: _d('2026-06-01'),
      );
      expect(plan.status, ExamPlanStatus.none);
      expect(plan.left, isNull);
      expect(plan.effectiveDaily, 10);
    });

    test('examDate 非法字符串按未设置处理 → none', () {
      final plan = computeExamPlan(
        refs: _refs([2]),
        progress: _progress(),
        settings: _settings(examDate: 'not-a-date'),
        today: _d('2026-06-01'),
      );
      expect(plan.status, ExamPlanStatus.none);
      expect(plan.left, isNull);
    });

    test('考试日期已过 → passed', () {
      final plan = computeExamPlan(
        refs: _refs([2]),
        progress: _progress(),
        settings: _settings(examDate: '2026-05-31'),
        today: _d('2026-06-01'),
      );
      expect(plan.status, ExamPlanStatus.passed);
      expect(plan.left, -1);
      expect(plan.effectiveDaily, 10);
    });

    test('left == 0 → today', () {
      final plan = computeExamPlan(
        refs: _refs([2]),
        progress: _progress(),
        settings: _settings(examDate: '2026-06-01'),
        today: _d('2026-06-01'),
      );
      expect(plan.status, ExamPlanStatus.today);
      expect(plan.left, 0);
    });

    test('范围内词全部学完 → done，daily 为 0', () {
      // targetBand 6.5 → top=3，startLevel 0 → scope = cefr 0..3 共 4 词。
      final refs = _refs([0, 1, 2, 3, 4, 5]);
      final plan = computeExamPlan(
        refs: refs,
        progress: _progress(seen: {'w0', 'w1', 'w2', 'w3'}),
        settings: _settings(examDate: '2026-08-01', band: 6.5),
        today: _d('2026-06-01'),
      );
      expect(plan.status, ExamPlanStatus.done);
      expect(plan.unseen, 0);
      expect(plan.daily, 0);
    });

    test('left 不足 7 天（learnDays == 0）→ sprint', () {
      // left = 5，reserve = 5，learnDays = 0。
      final plan = computeExamPlan(
        refs: _refs([2, 2]),
        progress: _progress(seen: {'w0'}),
        settings: _settings(examDate: '2026-06-06'),
        today: _d('2026-06-01'),
      );
      expect(plan.left, 5);
      expect(plan.learnDays, 0);
      expect(plan.status, ExamPlanStatus.sprint);
    });

    test('need > 60 → behind（unseen 极多、天数少）', () {
      // 61 个未学词，left = 30，reserve = 7，learnDays = 23，
      // need = ceil(61/23) = 3 → 不超 60…… 改为 learnDays = 1：left = 8。
      final refs = _refs(List.filled(65, 2));
      final plan = computeExamPlan(
        refs: refs,
        progress: _progress(seen: {'w0', 'w1', 'w2', 'w3'}),
        settings: _settings(examDate: '2026-06-09'),
        today: _d('2026-06-01'),
      );
      // left = 8，reserve = 7，learnDays = 1，need = 61 > 60。
      expect(plan.learnDays, 1);
      expect(plan.status, ExamPlanStatus.behind);
    });

    test('近 7 天有活动但日均低于 daily*0.6 → behind', () {
      // 14 词未学，left = 20，reserve = 7，learnDays = 13，need = ceil(14/13) = 2，
      // clamp 后 daily = 5，5*0.6 = 3，近 7 天日均 1 < 3。
      final refs = _refs(List.filled(14, 2));
      final days = <String, DayStat>{
        for (var i = 1; i <= 6; i++)
          '2026-05-${25 + i}'.padLeft(10, '0'): const DayStat(n: 1, r: 2, c: 1, t: 10),
      };
      final plan = computeExamPlan(
        refs: refs,
        progress: _progress(days: days),
        settings: _settings(examDate: '2026-06-21'),
        today: _d('2026-06-01'),
      );
      expect(plan.status, ExamPlanStatus.behind);
    });

    test('正常进度 → ontrack，effectiveDaily 等于 plan.daily', () {
      // 20 词未学，left = 30，learnDays = 23，need = ceil(20/23) = 1 → clamp 5。
      final refs = _refs(List.filled(20, 2));
      final plan = computeExamPlan(
        refs: refs,
        progress: _progress(),
        settings: _settings(examDate: '2026-07-01', dailyNew: 10, planAuto: true),
        today: _d('2026-06-01'),
      );
      expect(plan.status, ExamPlanStatus.ontrack);
      expect(plan.unseen, 20);
      expect(plan.learnDays, 23);
      expect(plan.daily, 5);
      expect(plan.effectiveDaily, 5);
    });

    test('daily clamp 下限 5、上限 60', () {
      // 下限：need=1 → 5（上一用例已覆盖）。
      // 上限：30 未学、learnDays = 1 → need = 30 → 30；再加大到 need > 60 会变 behind，
      // 恰好 60：31 个未学、learnDays = 1 → need = 31？不对——用 60 个未学、learnDays = 1。
      final refs = _refs(List.filled(60, 2));
      final plan = computeExamPlan(
        refs: refs,
        progress: _progress(),
        settings: _settings(examDate: '2026-06-09'),
        today: _d('2026-06-01'),
      );
      expect(plan.daily, 60);
      expect(plan.status, ExamPlanStatus.ontrack);
    });

    test('doneToday 计入 need，scope 由 startLevel 与目标分决定', () {
      // startLevel = 4（C1），band 8 → top 5：scope = cefr 4..5。
      final refs = _refs([1, 2, 4, 4, 5]);
      final days = {'2026-06-01': const DayStat(n: 3, r: 0, c: 0, t: 5)};
      final plan = computeExamPlan(
        refs: refs,
        progress: _progress(seen: {'w2'}, days: days),
        settings: _settings(examDate: '2026-06-09', band: 8, startLevel: 4),
        today: _d('2026-06-01'),
      );
      // scope = 3（w2/w3/w4），seen = 1，unseen = 2，doneToday = 3，
      // left = 8，learnDays = 1，need = ceil(5/1) = 5。
      expect(plan.unseen, 2);
      expect(plan.daily, 5);
    });

    test('自动计划关闭时 effectiveDaily 取 settings.dailyNew', () {
      final refs = _refs(List.filled(10, 2));
      final planOff = computeExamPlan(
        refs: refs,
        progress: _progress(),
        settings:
            AppSettings(examDate: '2026-07-01', targetBand: 6.5, dailyNew: 12, planAuto: false),
        today: _d('2026-06-01'),
      );
      expect(planOff.status, ExamPlanStatus.ontrack);
      expect(planOff.effectiveDaily, 12);
    });

    test('planAuto 开启且 passed → effectiveDaily 回落 settings.dailyNew', () {
      final plan = computeExamPlan(
        refs: _refs([2]),
        progress: _progress(),
        settings: AppSettings(
          examDate: '2026-05-01',
          targetBand: 6.5,
          dailyNew: 8,
          planAuto: true,
        ),
        today: _d('2026-06-01'),
      );
      expect(plan.status, ExamPlanStatus.passed);
      expect(plan.effectiveDaily, 8);
    });
  });
}
