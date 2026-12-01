import 'package:word_atlas_core/core.dart';

/// 缺省级别标签（`AtlasInfo.cefr` 缺失时回退），与 route_plan.dart 同一套。
const List<String> _defaultLabels = ['A1', 'A2', 'B1', 'B2', 'C1', 'C2'];

/// 学习偏好选项：纯数据，供弹层渲染与单测。
///
/// [label] 为显示名（本地化由调用方传入，本层不依赖 slang）；
/// [enabled] 为 false 时 UI 禁选；[note] 为辅助说明（如「当前」「自动计划接管起点」）。
class LearningPrefsOption<T> {
  const LearningPrefsOption({
    required this.value,
    required this.label,
    this.enabled = true,
    this.note,
  });

  final T value;
  final String label;
  final bool enabled;
  final String? note;

  /// 当前值命中该选项（route/startLevel 用）。
  bool isCurrent(T current) => value == current;
}

/// 起点级别六档（0–5）。
///
/// [current] 为 `AppSettings.startLevel`（收敛前的原值即可，选项按 0–5 生成后
/// 与 clamp 后的值比较）；命中档标 [currentNote]。
/// [planAuto] 开启时，低于 [planAutoFrom]（考试计划起点）的档位禁用并标
/// [planAutoNote]，说明自动计划接管起点、不可下调。
List<LearningPrefsOption<int>> startLevelOptions({
  required int current,
  required Map<int, String> cefrLabels,
  required String currentNote,
  bool planAuto = false,
  int? planAutoFrom,
  String? planAutoNote,
}) {
  final currentClamped = current.clamp(0, 5).toInt();
  return [
    for (var level = 0; level < 6; level++)
      LearningPrefsOption(
        value: level,
        label: cefrLabels[level] ?? _defaultLabels[level],
        enabled: !(planAuto && planAutoFrom != null && level < planAutoFrom),
        note: level == currentClamped
            ? currentNote
            : (planAuto && planAutoFrom != null && level < planAutoFrom)
                ? planAutoNote
                : null,
      ),
  ];
}

/// 路线两项：sequential 按难度顺序 / topic 按话题成组。
List<LearningPrefsOption<String>> routeOptions({
  required String sequentialLabel,
  required String topicLabel,
}) => [
      LearningPrefsOption(value: 'sequential', label: sequentialLabel),
      LearningPrefsOption(value: 'topic', label: topicLabel),
    ];

/// 话题选项：首项「不限话题」（value ''），其余按 `AtlasInfo.topics` 顺序。
///
/// 话题显示名取 `topics[i][1]`，缺失时回退 `topics[i][0]`（与 topic_tiles 同口径）；
/// [current] 命中的项标 [currentNote]。
List<LearningPrefsOption<String>> topicOptions({
  required List<List<String>> topics,
  required String current,
  required String anyLabel,
  required String currentNote,
}) => [
      LearningPrefsOption(
        value: '',
        label: anyLabel,
        note: current.isEmpty ? currentNote : null,
      ),
      for (var i = 0; i < topics.length; i++)
        LearningPrefsOption(
          value: '$i',
          label: _topicLabel(topics[i]),
          enabled: true,
          note: current == '$i' ? currentNote : null,
        ),
    ];

/// `[key, 显示名]` 取显示名；缺失时回退 key，绝不返回空串给 UI。
String _topicLabel(List<String> topic) {
  if (topic.length > 1 && topic[1].isNotEmpty) return topic[1];
  return topic.isEmpty ? '' : topic[0];
}

/// 把弹层草稿写回设置（纯函数，便于单测）。
///
/// - [startLevel] clamp 到 0–5；
/// - 路线不是 `topic` 时忽略 [routeTopic] 并强制 `routeTopic` 清空（''）；
/// - 其余字段不受影响（copyWith 只动传入项）。
AppSettings applyLearningPrefs(
  AppSettings s, {
  int? startLevel,
  String? route,
  String? routeTopic,
}) {
  var next = s;
  if (startLevel != null) {
    next = next.copyWith(startLevel: startLevel.clamp(0, 5).toInt());
  }
  if (route != null) next = next.copyWith(route: route);
  final effectiveRoute = next.route;
  if (effectiveRoute != 'topic') {
    next = next.copyWith(routeTopic: '');
  } else if (routeTopic != null) {
    next = next.copyWith(routeTopic: routeTopic);
  }
  return next;
}
