import 'dart:math';

import '../domain/atlas.dart';
import '../domain/progress.dart';
import '../fsrs/fsrs.dart';
import 'exam_plan.dart';
import 'text_util.dart';

/// 学习会话生成器（纯 Dart，参照参考项目 store/session.ts）。
///
/// 提供今日计划、按词状态与媒体位选题型、干扰项筛选、评分换算。
/// feature_today / feature_learn / feature_practice 均复用本服务，保证规则一致。
class StudySessionService {
  StudySessionService(this.refs, {FsrsScheduler? fsrs})
      : byId = {for (final r in refs) r.id: r},
        fsrs = fsrs ?? FsrsScheduler();

  final List<WordRef> refs;
  final Map<String, WordRef> byId;
  final FsrsScheduler fsrs;

  String dayKey(DateTime now) =>
      '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

  /// 到期复习词 id（按 due 升序）。
  List<String> dueIds(Progress p, {DateTime? now}) {
    final ms = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final entries = p.cards.entries.where((e) => e.value.due <= ms).toList();
    entries.sort((a, b) => a.value.due.compareTo(b.value.due));
    return entries.map((e) => e.key).toList();
  }

  /// 今日已学新词数。
  int newToday(Progress p, {DateTime? now}) => p.days[dayKey(now ?? DateTime.now())]?.n ?? 0;

  /// 话题筛选索引：`route == 'topic'` 且 `routeTopic` 是合法下标时生效。
  ///
  /// `AppSettings.routeTopic` 存的是 `AtlasInfo.topics` 的下标字符串
  /// （与 `WordRef.topic` 同一套索引），非法值按「不限话题」处理。
  int? topicFilter(AppSettings s) {
    if (s.route != 'topic') return null;
    final idx = int.tryParse(s.routeTopic);
    if (idx == null || idx < 0) return null;
    return idx;
  }

  /// 沿学习路径取接下来的未学新词，不到数量则从 0 级补齐。
  ///
  /// 「按话题成组」路线下，先把所选话题的词取完；话题内不足时再回落到
  /// 全局路径，避免一批新词凑不够让学生空转。
  List<String> nextNew(Progress p, AppSettings s, int count) {
    final out = <String>[];
    final topic = topicFilter(s);
    void pass(int from, int? onlyTopic) {
      for (final w in refs) {
        if (out.length >= count) return;
        if (w.cefr < from || p.cards.containsKey(w.id) || out.contains(w.id)) continue;
        if (onlyTopic != null && w.topic != onlyTopic) continue;
        out.add(w.id);
      }
    }

    if (topic != null) {
      pass(s.startLevel, topic);
      if (out.length < count) pass(0, topic);
    }
    pass(s.startLevel, null);
    if (out.length < count) pass(0, null);
    return out;
  }

  /// 考试计划（自动计划未开启时仍返回结果，由调用方决定是否采用）。
  ExamPlan examPlan(Progress p, AppSettings s, {DateTime? now}) => computeExamPlan(
        refs: refs,
        progress: p,
        settings: s,
        today: now ?? DateTime.now(),
      );

  /// 自动计划生效时的今日新词额度；未开启时返回 `settings.dailyNew`。
  int effectiveDailyNew(Progress p, AppSettings s, {DateTime? now}) {
    final plan = examPlan(p, s, now: now);
    return plan.autoActive ? plan.daily : s.dailyNew;
  }

  /// 自动计划生效时，从「起点 ~ 目标分对应 CEFR」范围内取未学新词。
  List<String> _scopeNew(Progress p, AppSettings s, int count, int top) {
    final out = <String>[];
    final from = s.startLevel.clamp(0, 5).toInt();
    final topic = topicFilter(s);
    for (final w in refs) {
      if (out.length >= count) break;
      if (w.cefr < from || w.cefr > top) continue;
      if (p.cards.containsKey(w.id)) continue;
      if (topic != null && w.topic != topic) continue;
      out.add(w.id);
    }
    if (out.length < count) {
      // 范围内词不够（例如已接近学完）时回落到普通路径，避免今日计划空转。
      for (final id in nextNew(p, s, count)) {
        if (out.length >= count) break;
        if (!out.contains(id)) out.add(id);
      }
    }
    return out;
  }

  /// 今日计划：复习词 + 新词 + 预估分钟数。
  ///
  /// 新词额度：自动计划接管时用反推出的 `daily`，否则用 `settings.dailyNew`；
  /// 取词范围也随计划切换（自动计划按 CEFR 目标区间，普通模式按学习路径）。
  ({List<String> due, List<String> fresh, int minutes}) todayPlan(
    Progress p,
    AppSettings s, {
    DateTime? now,
  }) {
    final at = now ?? DateTime.now();
    final due = dueIds(p, now: at).where((id) => byId.containsKey(id)).toList();
    final plan = examPlan(p, s, now: at);
    final cap = plan.autoActive ? plan.daily : s.dailyNew;
    final newLeft = max(0, cap - newToday(p, now: at));
    final fresh = plan.autoActive
        ? _scopeNew(p, s, newLeft, examTargetLevel(s.targetBand))
        : nextNew(p, s, newLeft);
    final minutes = max(1, (due.length * 0.25 + fresh.length * 0.9).round());
    return (due: due, fresh: fresh, minutes: minutes);
  }

  /// 依据词状态、图片位与稳定度确定题型（hash 保证同一 salt 结果稳定）。
  QuizKind quizKind(WordRef ref, CardState? card, AppSettings s, int salt) {
    final hasImg = (ref.media & MediaFlag.img) != 0;
    final roll = hashSeed(ref.id + salt.toString()) % 100;
    if (card == null || card.s < 2) {
      if (hasImg && roll < 45) return QuizKind.picture;
      return roll < 80 ? QuizKind.meaning : QuizKind.listen;
    }
    if (s.spell && (card.s >= 4 || roll < 35)) {
      return roll < 75 ? QuizKind.spell : hasImg ? QuizKind.picture : QuizKind.listen;
    }
    return roll < 50 ? QuizKind.listen : hasImg ? QuizKind.picture : QuizKind.meaning;
  }

  /// 干扰项：同级别、拼写/长度相近、释义不重叠的 3 个词，与答案一起洗牌。
  /// 返回词 id 列表（4 个，答案 id 位于其中随机位置）。
  List<String> distractors(WordRef ref, QuizKind kind, int seed) {
    final target = normalize(ref.word);
    final refSenses = senses(ref.zh);
    final scored = <(int score, WordRef word)>[];
    final start = max(0, ref.order - 400);

    for (var i = start; i < min(refs.length, ref.order + 400); i++) {
      final w = refs[i];
      if (w.id == ref.id || normalize(w.word) == target) continue;
      if (senses(w.zh).any(refSenses.contains)) continue;
      var score = hashSeed(w.id + seed.toString()) % 100;
      if (kind == QuizKind.listen || kind == QuizKind.picture) {
        if (w.word.isNotEmpty && target.isNotEmpty && w.word[0].toLowerCase() == target[0]) {
          score += 120;
        }
        score += max(0, 60 - (w.word.length - target.length).abs() * 20);
      } else {
        if (w.cefr == ref.cefr) score += 40;
        if (w.zh.split(' ').first == ref.zh.split(' ').first) score += 60;
      }
      scored.add((score, w));
    }
    scored.sort((a, b) => b.$1.compareTo(a.$1));

    final seen = <String>{};
    final picks = <String>[];
    for (final entry in scored) {
      final w = entry.$2;
      final keys = kind == QuizKind.meaning ? senses(w.zh) : {normalize(w.word)};
      if (keys.any(seen.contains)) continue;
      keys.forEach(seen.add);
      picks.add(w.id);
      if (picks.length == 3) break;
    }
    final options = [ref.id, ...picks];
    shuffle(options, seed);
    return options;
  }

  /// 构建会话：复习优先，新词每 5 个一组（先 intro 再乱序 quiz）。
  ///
  /// [progressExempt] 为 true 时（错词重练等 practice 语义），会话照常进行
  /// （答题、换题型 retry、完成页），但由调用方在评分链路跳过 FSRS 卡片调度
  /// 与 `DayStat.r/c/n` 记账，仅累计学习时长。
  ActiveSession buildSession(
    Progress p,
    AppSettings s, {
    List<String>? ids,
    bool reviewOnly = false,
    bool progressExempt = false,
    DateTime? now,
  }) {
    final seed = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final plan = todayPlan(p, s, now: now);
    final reviewIds = ids != null
        ? ids.where((id) => p.cards.containsKey(id)).toList()
        : plan.due.take(120).toList();
    final newIds = ids != null
        ? ids.where((id) => !p.cards.containsKey(id)).toList()
        : reviewOnly
            ? <String>[]
            : plan.fresh;

    final steps = <StudyStep>[];
    StudyStep quiz(String id, int salt) {
      final ref = byId[id];
      if (ref == null) {
        return StudyStep.quiz(id: id, kind: QuizKind.meaning, options: [id]);
      }
      final kind = quizKind(ref, p.cards[id], s, seed + salt);
      return StudyStep.quiz(
        id: id,
        kind: kind,
        options: kind == QuizKind.spell ? const <String>[] : distractors(ref, kind, seed + salt),
      );
    }

    for (var i = 0; i < reviewIds.length; i++) {
      steps.add(quiz(reviewIds[i], i));
    }
    for (var g = 0; g < newIds.length; g += 5) {
      final group = newIds.skip(g).take(5).toList();
      for (final id in group) {
        steps.add(StudyStep.intro(id));
      }
      final shuffled = List<String>.from(group);
      shuffle(shuffled, seed + g);
      for (var i = 0; i < shuffled.length; i++) {
        steps.add(quiz(shuffled[i], 1000 + g + i));
      }
    }

    return ActiveSession(
      id: 's$seed',
      started: seed,
      steps: steps,
      index: 0,
      newIds: newIds,
      reviewIds: reviewIds,
      progressExempt: progressExempt,
    );
  }

  /// 由题型、正确性、用时与是否提示换算评分。
  int gradeFor(QuizKind kind, {required bool correct, required int ms, bool hinted = false}) {
    if (!correct) return Rating.again;
    if (hinted) return Rating.hard;
    final slow = kind == QuizKind.spell ? 20000 : 9000;
    final fast = kind == QuizKind.spell ? 6000 : 2500;
    if (ms > slow) return Rating.hard;
    if (ms < fast && kind == QuizKind.spell) return Rating.easy;
    return Rating.good;
  }

  /// 会话统计。
  ({int total, int correct, int accuracy}) sessionStats(ActiveSession session) {
    final graded = session.graded.values.toList();
    final correct = graded.where((g) => g != Rating.again).length;
    return (
      total: graded.length,
      correct: correct,
      accuracy: graded.isEmpty ? 0 : (correct * 100 / graded.length).round(),
    );
  }
}
