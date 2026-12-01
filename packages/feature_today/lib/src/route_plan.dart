import 'package:word_atlas_core/core.dart';

/// 路线站点数：CEFR A1–C2 共 6 档，序号 0–5 与 [WordRef.cefr] 一致。
const int levelCount = 6;

const List<String> _defaultLabels = ['A1', 'A2', 'B1', 'B2', 'C1', 'C2'];

/// 单个级别的双进度（seen / mastered）。纯数据，便于单测。
class LevelStat {
  const LevelStat({
    required this.level,
    required this.label,
    required this.total,
    required this.seen,
    required this.mastered,
  });

  /// 0–5，对应 A1–C2。
  final int level;

  /// 级别标签（A1…C2），取图鉴 `AtlasInfo.cefr`。
  final String label;

  /// 该级别的词条总数。
  final int total;

  /// 已学：Progress.cards 中存在该词条。
  final int seen;

  /// 已掌握：见 [isMasteredCard]。
  final int mastered;
}

/// 掌握判定与图鉴保持一致：`FsrsScheduler.isMastered`（复习态且稳定度达阈值）。
bool isMasteredCard(CardState? card) =>
    card != null &&
    card.st == FsrsScheduler.stateReview &&
    card.s >= FsrsScheduler.masteredStability;

/// 固定输出 6 档（缺失补 0），按 level 升序。
///
/// [cefrLabels] 为序号 → 标签（来自 `AtlasInfo.cefr` 的下标映射），
/// 缺失时回退到内置 A1–C2，避免空标签。
List<LevelStat> buildLevelStats({
  required List<WordRef> refs,
  required Map<String, CardState> cards,
  required Map<int, String> cefrLabels,
}) {
  final totals = List<int>.filled(levelCount, 0);
  final seen = List<int>.filled(levelCount, 0);
  final mastered = List<int>.filled(levelCount, 0);

  for (final ref in refs) {
    final level = ref.cefr;
    if (level < 0 || level >= levelCount) continue;
    totals[level]++;
    final card = cards[ref.id];
    if (card == null) continue;
    seen[level]++;
    if (isMasteredCard(card)) mastered[level]++;
  }

  return [
    for (var level = 0; level < levelCount; level++)
      LevelStat(
        level: level,
        label: cefrLabels[level] ?? _defaultLabels[level],
        total: totals[level],
        seen: seen[level],
        mastered: mastered[level],
      ),
  ];
}

/// `AtlasInfo.cefr`（序号即级别）转成 [buildLevelStats] 需要的映射。
Map<int, String> cefrLabelsOf(List<String> cefr) => {
  for (var i = 0; i < cefr.length && i < levelCount; i++) i: cefr[i],
};

/// 起点站：`AppSettings.startLevel` 收敛到 0–5。
int currentLevelOf(AppSettings settings) =>
    settings.startLevel.clamp(0, levelCount - 1);

/// 站点进度：已掌握 / 总数；空级别记为 0。
double progressOf(LevelStat stat) =>
    stat.total == 0 ? 0 : (stat.mastered / stat.total).clamp(0.0, 1.0);
