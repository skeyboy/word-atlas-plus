import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';

WordRef _w(String id, {int cefr = 2, int topic = 0}) => WordRef(
      id: id,
      word: id,
      zh: '释义$id',
      ipa: '',
      cefr: cefr,
      topic: topic,
      media: 1,
      order: 0,
    );

StudySessionService _service() => StudySessionService([
      _w('a1', cefr: 1, topic: 0),
      _w('b1', cefr: 2, topic: 1),
      _w('b2', cefr: 2, topic: 0),
      _w('c1', cefr: 3, topic: 1),
      _w('c2', cefr: 3, topic: 0),
      _w('d1', cefr: 4, topic: 1),
      _w('z1', cefr: 5, topic: 0),
    ]);

AppSettings _settings({
  int startLevel = 0,
  int dailyNew = 2,
  String route = 'sequential',
  String routeTopic = '',
  bool planAuto = false,
  String examDate = '',
  double targetBand = 6,
}) =>
    AppSettings(
      startLevel: startLevel,
      dailyNew: dailyNew,
      route: route,
      routeTopic: routeTopic,
      planAuto: planAuto,
      examDate: examDate,
      targetBand: targetBand,
    );

String _iso(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

void main() {
  final today = DateTime(2026, 12, 1);

  group('学习路线', () {
    test('默认按路径顺序取新词', () {
      final s = _service();
      expect(s.nextNew(const Progress(), _settings(), 3), ['a1', 'b1', 'b2']);
    });

    test('话题路线只取所选话题的词', () {
      final s = _service();
      final ids = s.nextNew(
        const Progress(),
        _settings(route: 'topic', routeTopic: '1'),
        2,
      );
      expect(ids, ['b1', 'c1']);
    });

    test('话题词不足时先取完话题，再回落到全局路径', () {
      final s = _service();
      final ids = s.nextNew(
        const Progress(),
        _settings(route: 'topic', routeTopic: '1'),
        4,
      );
      // 话题 1 的词：b1 / c1 / d1，取完后才用全局路径补 a1。
      expect(ids, ['b1', 'c1', 'd1', 'a1']);
    });

    test('话题下标非法时按不限话题处理', () {
      final s = _service();
      final ids = s.nextNew(
        const Progress(),
        _settings(route: 'topic', routeTopic: 'education'),
        2,
      );
      expect(ids, ['a1', 'b1']);
    });
  });

  group('自动计划接管新词额度', () {
    test('未开启自动计划时按 settings.dailyNew', () {
      final s = _service();
      final plan = s.todayPlan(const Progress(), _settings(dailyNew: 2), now: today);
      expect(plan.fresh, hasLength(2));
      expect(s.effectiveDailyNew(const Progress(), _settings(dailyNew: 2), now: today), 2);
    });

    test('开启自动计划时改用反推的每日新词数', () {
      final s = _service();
      final settings = _settings(
        dailyNew: 2,
        planAuto: true,
        examDate: _iso(today.add(const Duration(days: 28))),
      );
      // 起点 0、目标 6 分 → CEFR 上限 3；范围内 6 个词全未学。
      // left=28, reserve=7, learnDays=21 → need=ceil(6/21)=1 → clamp 到 5。
      final plan = s.todayPlan(const Progress(), settings, now: today);
      expect(s.effectiveDailyNew(const Progress(), settings, now: today), 5);
      expect(plan.fresh, hasLength(5));
      for (final id in plan.fresh) {
        expect(s.byId[id]!.cefr, lessThanOrEqualTo(3));
      }
    });

    test('范围内词数不足时回落补齐，不返回空计划', () {
      final s = _service();
      final settings = _settings(
        dailyNew: 2,
        startLevel: 3,
        planAuto: true,
        examDate: _iso(today.add(const Duration(days: 28))),
      );
      // 起点 3、目标 6 分 → 范围 3..3，只有 c1/c2 两个，额度 5 → 回落补齐。
      final plan = s.todayPlan(const Progress(), settings, now: today);
      expect(plan.fresh, hasLength(5));
      expect(plan.fresh.take(2).toList(), ['c1', 'c2']);
    });

    test('考试日期已过时回落固定额度', () {
      final s = _service();
      final settings = _settings(
        dailyNew: 2,
        planAuto: true,
        examDate: _iso(today.subtract(const Duration(days: 3))),
      );
      expect(s.effectiveDailyNew(const Progress(), settings, now: today), 2);
      expect(s.todayPlan(const Progress(), settings, now: today).fresh, hasLength(2));
    });

    test('已学过的词不再进入计划', () {
      final s = _service();
      final progress = Progress(
        cards: const {
          'a1': CardState(due: 0, seen: 1),
          'b1': CardState(due: 0, seen: 1),
        },
      );
      expect(s.nextNew(progress, _settings(), 3), ['b2', 'c1', 'c2']);
    });
  });
}
