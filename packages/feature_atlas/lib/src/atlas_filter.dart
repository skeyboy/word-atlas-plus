import 'package:word_atlas_core/core.dart';

/// 纯函数：按级别、话题、搜索词过滤词表。
/// 不依赖 Flutter/Riverpod，可被纯 dart 测试直接覆盖。
List<WordRef> filterWordRefs({
  required List<WordRef> refs,
  required AtlasInfo info,
  required String query,
  String? level,
  String? topic,
}) {
  final trimmed = query.trim();
  final q = trimmed.toLowerCase();
  return refs.where((r) {
    if (level != null && info.cefr[r.cefr] != level) return false;
    if (topic != null && info.topics[r.topic][0] != topic) return false;
    if (q.isEmpty) return true;
    return r.word.toLowerCase().contains(q) || r.zh.contains(trimmed);
  }).toList(growable: false);
}
