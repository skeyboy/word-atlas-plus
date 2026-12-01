import 'package:word_atlas_core/core.dart';

/// 线上 Practice 的四种选词范围（practice-reading.md §1.2）。
enum PracticeScope { recent, mistakes, saved, path }

/// `path` 范围取学习路线前 400 个词（与线上一致）。
const int kPracticePathLimit = 400;

/// 线上默认范围：有学习记录时用 `recent`，否则用 `path`。
PracticeScope defaultPracticeScope(Progress progress) =>
    progress.cards.isEmpty ? PracticeScope.path : PracticeScope.recent;

/// 按线上口径生成候选词 id 池。
///
/// - `recent`：`progress.cards` 按 `last` 降序；
/// - `mistakes`：`progress.mistakes`；
/// - `saved`：`progress.bookmarks`；
/// - `path`：词库中 `cefr >= startLevel` 的词按 `order` 升序取前 [kPracticePathLimit] 个。
///
/// 所有 id 都必须存在于当前词库（对应线上 `atlas.byId.has(id)`），
/// 且过滤空词条；结果去重并保持来源顺序。
List<String> practicePoolIds({
  required Iterable<WordRef> refs,
  required Progress progress,
  required int startLevel,
  required PracticeScope scope,
}) {
  final valid = refs.where((r) => r.word.isNotEmpty).toList();
  final known = {for (final r in valid) r.id};
  final ids = <String>[];
  final seen = <String>{};

  void add(String id) {
    if (known.contains(id) && seen.add(id)) ids.add(id);
  }

  switch (scope) {
    case PracticeScope.recent:
      final cards = progress.cards.entries.toList()
        ..sort((a, b) => (b.value.last ?? 0).compareTo(a.value.last ?? 0));
      for (final e in cards) {
        if (ids.length >= kPracticePathLimit) break;
        add(e.key);
      }
    case PracticeScope.mistakes:
      for (final id in progress.mistakes) {
        add(id);
      }
    case PracticeScope.saved:
      for (final id in progress.bookmarks) {
        add(id);
      }
    case PracticeScope.path:
      final from = startLevel.clamp(0, 5);
      final ordered = [...valid]..sort((a, b) => a.order.compareTo(b.order));
      for (final r in ordered) {
        if (r.cefr < from) continue;
        add(r.id);
        if (ids.length >= kPracticePathLimit) break;
      }
  }
  return ids;
}

/// 用给定种子洗牌后取前 [count] 个（线上 `se(pool, seed)` 的等价实现）。
List<String> pickPracticeIds(List<String> pool, int seed, int count) {
  if (count <= 0 || pool.isEmpty) return const <String>[];
  final shuffled = [...pool];
  shuffle(shuffled, seed);
  return shuffled.take(count).toList();
}
