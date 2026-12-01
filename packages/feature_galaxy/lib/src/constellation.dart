/// 话题星座判定纯逻辑层（GAL-04）。
///
/// 不依赖 Flutter（GalaxyState 经 galaxy_controller 引入 ui_kit，
/// 在 `dart test` 下不可用），故以 [ConstellationStar] 摘要解耦：
/// Flutter 侧由 constellation_panel.dart 负责从 GalaxyState 转换。
library;

/// 点亮阈值：话题内已学词占比 ≥ 80% 即点亮星座。
const double kConstellationLitThreshold = 0.8;

/// 一个话题星座的点亮统计。
class Constellation {
  const Constellation({
    required this.topic,
    required this.name,
    required this.total,
    required this.learned,
  });

  /// 话题索引（对应 GalaxyState.topics 下标）。
  final int topic;

  /// 展示名；话题名缺失时为 `#<topic>`。
  final String name;

  /// 该话题星数（词数）。
  final int total;

  /// 已学星数（status != Dust）。
  final int learned;

  /// 是否点亮：有词且已学比例达到阈值。
  bool get lit => total > 0 && learned / total >= kConstellationLitThreshold;

  /// 进度千分比（0..1000），四舍五入。
  int get progressPermille =>
      total == 0 ? 0 : (learned * 1000 / total).round();

  /// 进度百分比（0..100），四舍五入。
  int get progressPercent =>
      total == 0 ? 0 : (learned * 100 / total).round();
}

/// 星点摘要：所属话题 + 是否已学（与 StarStatus 解耦，Dust 即未学）。
class ConstellationStar {
  const ConstellationStar({required this.topic, required this.learned});

  final int topic;

  /// `status != StarStatus.dust`。
  final bool learned;
}

/// 按话题聚合星点为星座列表。
///
/// - 命名：`topic` 在 [topicNames] 范围内用其展示名，否则 `#<topic>`；
/// - 只保留 total > 0 的话题；
/// - 排序：已学比例降序 → total 降序 → topic 索引升序（保证稳定）。
List<Constellation> buildConstellations({
  required List<ConstellationStar> stars,
  List<String> topicNames = const [],
}) {
  final totals = <int, int>{};
  final learned = <int, int>{};
  for (final s in stars) {
    totals[s.topic] = (totals[s.topic] ?? 0) + 1;
    if (s.learned) learned[s.topic] = (learned[s.topic] ?? 0) + 1;
  }
  final result = <Constellation>[];
  for (final topic in totals.keys) {
    final total = totals[topic]!;
    if (total <= 0) continue;
    result.add(Constellation(
      topic: topic,
      name: constellationNameOf(topicNames: topicNames, topic: topic),
      total: total,
      learned: learned[topic] ?? 0,
    ));
  }
  result.sort((a, b) {
    final ra = a.total == 0 ? 0.0 : a.learned / a.total;
    final rb = b.total == 0 ? 0.0 : b.learned / b.total;
    if (ra != rb) return rb.compareTo(ra);
    if (a.total != b.total) return b.total.compareTo(a.total);
    return a.topic.compareTo(b.topic);
  });
  return result;
}

/// 点亮星座数量。
int litCountOf(List<Constellation> constellations) =>
    constellations.where((c) => c.lit).length;

/// 话题展示名：越界 / 缺失时退化为 `#<topic>`。
String constellationNameOf({
  required List<String> topicNames,
  required int topic,
}) {
  if (topic < 0 || topic >= topicNames.length) return '#$topic';
  final name = topicNames[topic];
  return name.isEmpty ? '#$topic' : name;
}
