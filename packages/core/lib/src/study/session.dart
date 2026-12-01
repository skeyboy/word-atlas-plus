import 'dart:math';

import '../domain/atlas.dart';
import '../domain/progress.dart';
import '../fsrs/fsrs.dart';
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

  /// 沿学习路径取接下来的未学新词，不到数量则从 0 级补齐。
  List<String> nextNew(Progress p, AppSettings s, int count) {
    final out = <String>[];
    void pass(int from) {
      for (final w in refs) {
        if (out.length >= count) return;
        if (w.cefr < from || p.cards.containsKey(w.id) || out.contains(w.id)) continue;
        out.add(w.id);
      }
    }

    pass(s.startLevel);
    if (out.length < count) pass(0);
    return out;
  }

  /// 今日计划：复习词 + 新词 + 预估分钟数。
  ({List<String> due, List<String> fresh, int minutes}) todayPlan(
    Progress p,
    AppSettings s, {
    DateTime? now,
  }) {
    final due = dueIds(p, now: now).where((id) => byId.containsKey(id)).toList();
    final newLeft = max(0, s.dailyNew - newToday(p, now: now));
    final fresh = nextNew(p, s, newLeft);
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
  ActiveSession buildSession(
    Progress p,
    AppSettings s, {
    List<String>? ids,
    bool reviewOnly = false,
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
