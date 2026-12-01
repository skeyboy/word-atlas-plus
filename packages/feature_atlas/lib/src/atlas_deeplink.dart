/// 深链 `?topic=` 的取值校验（纯函数，便于单测）。
///
/// [topics] 为 `AtlasInfo.topics`：每项 `[key, 显示名]`。只有 key 存在且与
/// 当前话题 [current] 不同才返回目标 key，避免无效深链清空筛选或重复应用。
String? deepLinkTopic({
  required List<List<String>> topics,
  required String? key,
  required String? current,
}) {
  final target = key?.trim() ?? '';
  if (target.isEmpty || target == current) return null;
  for (final topic in topics) {
    if (topic.isNotEmpty && topic[0] == target) return target;
  }
  return null;
}
