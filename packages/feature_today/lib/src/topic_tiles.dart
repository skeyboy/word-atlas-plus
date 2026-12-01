import 'package:word_atlas_core/core.dart';

import 'route_plan.dart';

/// 单个话题的双进度（seen / mastered）。纯数据，便于单测。
class TopicTileStat {
  const TopicTileStat({
    required this.index,
    required this.key,
    required this.label,
    required this.total,
    required this.seen,
    required this.mastered,
  });

  /// 话题下标，与 [WordRef.topic] 一致。
  final int index;

  /// 话题键（`AtlasInfo.topics[i][0]`），用于图鉴深链。
  final String key;

  /// 话题显示名（`AtlasInfo.topics[i][1]`），缺失时回退 [key]。
  final String label;

  /// 该话题的词条总数。
  final int total;

  /// 已学：Progress.cards 中存在该词条。
  final int seen;

  /// 已掌握：见 [isMasteredCard]，与路线面板同口径。
  final int mastered;
}

/// 按 `AtlasInfo.topics` 顺序逐话题统计（空话题也输出，total 为 0）。
///
/// `refs` 中 topic 越界（负数或超出 topics 长度）的词条忽略，
/// 避免脏索引导致计数错位。
List<TopicTileStat> topicTiles({
  required AtlasInfo info,
  required List<WordRef> refs,
  required Map<String, CardState> cards,
}) {
  final count = info.topics.length;
  final totals = List<int>.filled(count, 0);
  final seen = List<int>.filled(count, 0);
  final mastered = List<int>.filled(count, 0);

  for (final ref in refs) {
    final index = ref.topic;
    if (index < 0 || index >= count) continue;
    totals[index]++;
    final card = cards[ref.id];
    if (card == null) continue;
    seen[index]++;
    if (isMasteredCard(card)) mastered[index]++;
  }

  return [
    for (var i = 0; i < count; i++)
      TopicTileStat(
        index: i,
        key: info.topics[i].isEmpty ? '' : info.topics[i][0],
        label: _labelOf(info.topics[i]),
        total: totals[i],
        seen: seen[i],
        mastered: mastered[i],
      ),
  ];
}

/// `[key, 显示名]` 取显示名；缺失时回退 key，绝不返回空串给 UI。
String _labelOf(List<String> topic) {
  if (topic.length > 1 && topic[1].isNotEmpty) return topic[1];
  return topic.isEmpty ? '' : topic[0];
}
