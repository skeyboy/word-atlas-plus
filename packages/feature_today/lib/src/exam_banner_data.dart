import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'exam_banner_logic.dart';
import 'today_controller.dart';

/// 全量词表：Today 的路线面板与考试横幅共用。
///
/// `AtlasSource.loadWordRefs` 内部已缓存索引，这里再用 provider 缓存解析结果，
/// 避免两个区块重复请求；页面下拉刷新时随 [progressStreamProvider] 之外的数据失效。
final wordRefsProvider = FutureProvider<List<WordRef>>(
  (ref) => ref.watch(atlasSourceProvider).loadWordRefs(),
);

/// 考试计划：范围内词表 × 当前进度 × 设置，按今天反推每日新词。
///
/// 依赖 `progressStreamProvider` / `appSettingsProvider`，两者失效时自动重算；
/// 加载失败时横幅按「不显示」处理，不影响 Today 其它区块。
final examPlanDataProvider = FutureProvider<ExamPlan>((ref) async {
  final refs = await ref.watch(wordRefsProvider.future);
  final progress = ref.watch(progressStreamProvider).value ?? const Progress();
  final settings = ref.watch(appSettingsProvider);
  final now = DateTime.now();
  return computeExamPlan(
    refs: refs,
    progress: progress,
    settings: settings,
    today: DateTime(now.year, now.month, now.day),
  );
});

/// 复习范围进度：`seen / scope`。
///
/// core 的 [ExamPlan] 只暴露 `unseen`，这里按同一范围口径统计总数与已学，
/// 供横幅进度条使用。
class ExamScope {
  const ExamScope({required this.seen, required this.scope});

  final int seen;
  final int scope;
}

final examScopeProvider = FutureProvider<ExamScope>((ref) async {
  final refs = await ref.watch(wordRefsProvider.future);
  final progress = ref.watch(progressStreamProvider).value ?? const Progress();
  final settings = ref.watch(appSettingsProvider);
  final from = settings.startLevel.clamp(0, 5).toInt();
  final top = examDisplayLevel(settings.targetBand);
  var scope = 0;
  var seen = 0;
  for (final word in refs) {
    if (word.cefr < from || word.cefr > top) continue;
    scope++;
    if (progress.cards.containsKey(word.id)) seen++;
  }
  return ExamScope(seen: seen, scope: scope);
});

/// 写回考试相关设置并刷新所有派生数据。
///
/// `progressStream` 是一次性 Stream，`appSettings` 依赖的是普通 Provider，
/// 写入后必须手动失效；`todayController` 直接读取 store，也要一并刷新。
Future<void> persistExamSettings(WidgetRef ref, AppSettings settings) async {
  final store = ref.read(progressStoreProvider);
  await store.saveSettings(settings);
  ref.invalidate(progressStreamProvider);
  ref.invalidate(appSettingsProvider);
  ref.invalidate(todayControllerProvider);
}
