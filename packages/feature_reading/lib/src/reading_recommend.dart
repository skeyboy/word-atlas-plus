import 'package:word_atlas_core/core.dart';

/// 短文阅读的纯逻辑：筛选、排序、推荐与答题有效性。
///
/// 与线上 `reading-IRo1RKUe.js` 的 `pickNext` / `rank` 语义保持一致；
/// 不依赖 Flutter，便于单测。

/// 五档正文字号倍率，对应 `AppSettings.readingFontIndex`。
const List<double> readingFontScales = <double>[0.9, 1.0, 1.1, 1.22, 1.36];

/// 每页展示的短文数量。
const int readingPageSize = 12;

/// `progress.drills` 中短文练习的键前缀。
const String readingDrillPrefix = 'read:';

String readingDrillKey(String id) => '$readingDrillPrefix$id';

bool isReadingPracticed(Map<String, DrillRecord> reads, String id) =>
    (reads[readingDrillKey(id)]?.n ?? 0) > 0;

int practicedReadingCount(
  Iterable<ReadingMeta> items,
  Map<String, DrillRecord> reads,
) =>
    items.where((item) => isReadingPracticed(reads, item.id)).length;

/// 当前文章已学重点词数量（仅 `progress.cards` 中有记录才算已学）。
int learnedWordCount(ReadingMeta meta, Set<String> learned) =>
    meta.ids.toSet().intersection(learned).length;

/// 按「已学词数 desc → 已练习 desc → 最小词序 asc → 原顺序 asc」排序。
List<ReadingMeta> rankReadings(
  Iterable<ReadingMeta> items,
  Set<String> learned,
  Map<String, DrillRecord> reads,
  int Function(String id) order,
) {
  final entries = items.toList().asMap().entries;
  final ranked = entries.map((entry) {
    final item = entry.value;
    final minOrder = item.ids
        .map(order)
        .where((value) => value >= 0)
        .fold<int>(1 << 31, (a, b) => a < b ? a : b);
    return (
      item: item,
      index: entry.key,
      learned: learnedWordCount(item, learned),
      practiced: isReadingPracticed(reads, item.id) ? 1 : 0,
      order: minOrder,
    );
  }).toList();
  ranked.sort((a, b) {
    final byLearned = b.learned.compareTo(a.learned);
    if (byLearned != 0) return byLearned;
    final byPracticed = b.practiced.compareTo(a.practiced);
    if (byPracticed != 0) return byPracticed;
    final byOrder = a.order.compareTo(b.order);
    if (byOrder != 0) return byOrder;
    return a.index.compareTo(b.index);
  });
  return ranked.map((entry) => entry.item).toList();
}

/// CEFR 筛选；[cefr] 为 null 时返回全部。
List<ReadingMeta> filterReadings(
  Iterable<ReadingMeta> items,
  int? cefr,
) =>
    cefr == null ? items.toList() : items.where((item) => item.cefr == cefr).toList();

/// 分页截取：从 0 到 [visibleCount]，不少于一页。
List<ReadingMeta> visibleReadings(
  Iterable<ReadingMeta> items,
  int visibleCount,
) {
  final list = items.toList();
  if (list.length <= readingPageSize) return list;
  return list.sublist(0, visibleCount.clamp(readingPageSize, list.length));
}

/// 下一篇推荐：排除当前 → 未读优先 → 排序第一；全部已读时取最久未练的一篇。
ReadingMeta? pickNextReading(
  Iterable<ReadingMeta> items, {
  required String? currentId,
  required Set<String> learned,
  required Map<String, DrillRecord> reads,
  required int Function(String id) order,
}) {
  final candidates = items.where((item) => item.id != currentId).toList();
  if (candidates.isEmpty) return null;
  final unpracticed = candidates
      .where((item) => !isReadingPracticed(reads, item.id))
      .toList();
  if (unpracticed.isNotEmpty) {
    return rankReadings(unpracticed, learned, reads, order).first;
  }
  final ordered = candidates.toList()
    ..sort((a, b) {
      final aLast = reads[readingDrillKey(a.id)]?.last ?? 0;
      final bLast = reads[readingDrillKey(b.id)]?.last ?? 0;
      return aLast.compareTo(bLast);
    });
  return ordered.first;
}

/// 无 id 进入书房时的推荐排序（不排除任何文章）。
ReadingMeta? pickBestReading(
  Iterable<ReadingMeta> items, {
  required Set<String> learned,
  required Map<String, DrillRecord> reads,
  required int Function(String id) order,
}) {
  final ranked = rankReadings(items, learned, reads, order);
  return ranked.isEmpty ? null : ranked.first;
}

/// 线上 silently drops 无效题：题干/解析必须是字符串，答案必须是 T/F/NG。
bool isValidQuiz(ReadingQuiz quiz) =>
    quiz.statement.trim().isNotEmpty && quiz.why.trim().isNotEmpty;

List<ReadingQuiz> validQuizzes(Iterable<ReadingQuiz> quizzes) =>
    quizzes.where(isValidQuiz).toList();
