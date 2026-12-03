import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:injectable/injectable.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_network/network.dart';
import 'package:word_atlas_storage/storage.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'settings/backup_version.dart';

part 'me_controller.g.dart';

/// 「我的」页统计快照：由进度一次性推导，UI 直接展示。
class MeStats {
  const MeStats({
    required this.learned,
    required this.mastered,
    required this.streak,
    required this.activeDays,
    required this.reviews,
    required this.accuracy,
    required this.minutes,
    required this.forecast,
    required this.days,
  });

  /// 已学过的词总数。
  final int learned;

  /// 已掌握（FSRS 判定）的词数。
  final int mastered;

  /// 连续学习天数（今天未学则从昨天起算，避免当天清零）。
  final int streak;

  /// 有学习记录的天数。
  final int activeDays;

  /// 总复习次数（days.r 之和）。
  final int reviews;

  /// 总正确率（days.c / days.r，无记录时为 0）。
  final double accuracy;

  /// 总学习分钟（days.t 之和）。
  final int minutes;

  /// 未来 7 天到期复习数量。
  final List<int> forecast;

  /// 每日统计（热力图数据源），key 为 `yyyy-MM-dd`。
  final Map<String, DayStat> days;

  static String _dayKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  factory MeStats.of(Progress progress, FsrsScheduler scheduler) {
    final cards = progress.cards.values.toList();
    final days = progress.days;
    bool active(String key) {
      final s = days[key];
      return s != null && s.n + s.r > 0;
    }

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    var cursor = active(_dayKey(today))
        ? today
        : today.subtract(const Duration(days: 1));
    var streak = 0;
    while (active(_dayKey(cursor))) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }

    // 用 Duration 逐日递增，避免手动拼年月日的跨月错误。
    final forecast = List.generate(7, (i) {
      final start = today.add(Duration(days: i)).millisecondsSinceEpoch;
      final end = today.add(Duration(days: i + 1)).millisecondsSinceEpoch;
      return cards.where((c) => c.due >= start && c.due < end).length;
    });

    final reviews = days.values.fold<int>(0, (a, s) => a + s.r);
    final correct = days.values.fold<int>(0, (a, s) => a + s.c);
    final minutes = days.values.fold<int>(0, (a, s) => a + s.t);

    return MeStats(
      learned: cards.length,
      mastered: cards.where(scheduler.isMastered).length,
      streak: streak,
      activeDays: days.length,
      reviews: reviews,
      accuracy: reviews == 0 ? 0 : correct / reviews,
      minutes: minutes,
      forecast: forecast,
      days: days,
    );
  }
}

/// 统计数据源：跟随进度流刷新。
@riverpod
MeStats meStats(Ref ref) {
  final progress = ref.watch(progressStreamProvider).value ?? const Progress();
  final scheduler = ref.watch(fsrsSchedulerProvider);
  return MeStats.of(progress, scheduler);
}

/// 考试计划：词库范围 × 当前进度 × 设置反推每日新词。
/// 手写 provider（避免 codegen）；词库词表来自 AtlasSource，进度/设置变化时自动重算。
final examPlanProvider = FutureProvider<ExamPlan>((ref) async {
  final refs = await ref.watch(atlasSourceProvider).loadWordRefs();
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

/// 设置页写入操作：通过 ProgressStore 端口持久化，并刷新相关 provider。
@riverpod
class MeActions extends _$MeActions {
  @override
  ProgressReadOnlyReason build() {
    // 全仓多以 ref.read(notifier) 发起异步写入；保活避免跨帧 await 后
    // 被 autoDispose 回收，导致 _refresh() 抛 UnmountedRefException。
    ref.keepAlive();
    return _readOnlyGuard()?.progressReadOnlyReason ?? ProgressReadOnlyReason.none;
  }

  Future<void> setAccent(String v) => _update((s) => s.copyWith(accent: v));
  Future<void> setTheme(String v) => _update((s) => s.copyWith(theme: v));
  Future<void> setDailyNew(int v) => _update((s) => s.copyWith(dailyNew: v));
  Future<void> setRetention(double v) => _update((s) => s.copyWith(retention: v));
  Future<void> setAmbience(String v) => _update((s) => s.copyWith(ambience: v));
  Future<void> setAmbienceVolume(double v) =>
      _update((s) => s.copyWith(ambienceVolume: v));
  Future<void> setSfx(bool v) => _update((s) => s.copyWith(sfx: v));
  Future<void> setSpell(bool v) => _update((s) => s.copyWith(spell: v));
  Future<void> setAutoplay(bool v) => _update((s) => s.copyWith(autoplay: v));
  Future<void> setExamDate(String v) => _update((s) => s.copyWith(examDate: v));
  Future<void> setTargetBand(double v) => _update((s) => s.copyWith(targetBand: v));
  Future<void> setPlanAuto(bool v) => _update((s) => s.copyWith(planAuto: v));

  // ME-05/06/07 新增设置项 setter（写回 AppSettings 并触发重算）。
  Future<void> setStartLevel(int v) =>
      _update((s) => s.copyWith(startLevel: v.clamp(0, 5)));
  Future<void> setRoute(String v) => _update((s) => s.copyWith(route: v));
  Future<void> setRouteTopic(String v) => _update((s) => s.copyWith(routeTopic: v));
  Future<void> setRecall(bool v) => _update((s) => s.copyWith(recall: v));
  Future<void> setWordFont(String v) => _update((s) => s.copyWith(wordFont: v));
  Future<void> setIllus(String v) => _update((s) => s.copyWith(illus: v));
  Future<void> setLocale(String v) => _update((s) => s.copyWith(locale: v));
  Future<void> setSplash(bool v) => _update((s) => s.copyWith(splash: v));

  /// 切换词库：返回 true 表示切换成功。
  ///
  /// 切到私有词库前先校验本地词库是否可用（空/非法则不写设置）；
  /// 成功后切换进度存储的 dataset 键，并让数据源与统计 provider 重建。
  Future<bool> setDataset(String v) async {
    final store = ref.read(progressStoreProvider);
    if (isPrivateDataset(v)) {
      final raw = await appLocator<WordbookStore>().read();
      final book = raw == null ? null : AtlasWordbook.tryParse(raw);
      if (book == null) return false;
    }
    await store.saveSettings(store.settings.copyWith(dataset: v));
    await appLocator<LocalProgressStore>()
        .switchDataset(progressDatasetId(v));
    if (isPrivateDataset(v)) {
      await appLocator<LocalAtlasSource>().invalidate();
    }
    _refresh();
    ref.invalidate(examPlanProvider);
    return true;
  }

  Future<void> setOnboarded(bool v) => _update((s) => s.copyWith(onboarded: v));

  Future<void> _update(AppSettings Function(AppSettings) patch) async {
    final store = ref.read(progressStoreProvider);
    await store.saveSettings(patch(store.settings));
    _refresh();
  }

  /// progressStream 是一次性 Stream，写入后必须手动 invalidate 才能反映最新数据。
  void _refresh() {
    ref.invalidate(progressStreamProvider);
    ref.invalidate(appSettingsProvider);
    ref.invalidate(fsrsSchedulerProvider);
    final reason =
        _readOnlyGuard()?.progressReadOnlyReason ?? ProgressReadOnlyReason.none;
    if (state != reason) state = reason;
  }

  /// 清除全部学习进度（设置保留）。
  Future<void> reset() async {
    final store = ref.read(progressStoreProvider);
    await store.clear();
    _refresh();
  }

  /// 当前进度是否处于只读保护，以及原因。
  ///
  /// 仅当存储实现具备 [ProgressReadOnlyGuard] 能力时才有意义；未实现方视为
  /// 可正常读写。UI 依据它展示「由更新版本写入」等提示与覆盖入口。
  ProgressReadOnlyReason get progressReadOnlyReason =>
      _readOnlyGuard()?.progressReadOnlyReason ?? ProgressReadOnlyReason.none;

  /// 用户显式确认「放弃原进度、以当前版本覆盖」后调用。
  ///
  /// 只解除保护标志，不写盘；真正的落盘交给后续 save，避免在这里猜测
  /// 一份空进度就把用户数据抹掉。
  Future<void> discardReadOnly() async {
    await _readOnlyGuard()?.discardReadOnlyProgress();
    _refresh();
  }

  /// 探测存储是否具备只读保护能力。
  ///
  /// [ProgressReadOnlyGuard] 与 [ProgressStore] 是两条独立的接口，Dart 不会
  /// 因 `is` 检查把 `ProgressStore` 提升成该类型，因此显式转换一次。
  ProgressReadOnlyGuard? _readOnlyGuard() {
    final store = ref.read(progressStoreProvider);
    return store is ProgressReadOnlyGuard ? store as ProgressReadOnlyGuard : null;
  }

  /// 导入备份并持久化（进度与设置都落盘）。
  ///
  /// 返回值：>0 为单库导入的词卡数；-1 为结构非法或导入失败；
  /// -2 为分组备份导入成功（词库数由 `importedDatasetCount()` 提供）；
  /// -3 = 备份由更新版本写入，未导入（`backupVersionStatus` 判定
  /// `unsupportedNewer` 时短路，避免调用方绕过 UI 把当前进度降级覆盖）。
  Future<int> importBackup(String json) async {
    final kind = _backupKind(json);
    if (kind == 0) return -1;
    if (backupVersionStatus(json) ==
        ProgressVersionStatus.unsupportedNewer) {
      return -3;
    }
    final store = appLocator<LocalProgressStore>();
    if (!await store.importAndSave(json)) return -1;
    await store.saveSettings(store.settings);
    if (kind == 2) {
      // 分组备份可能整体换掉本地词库，数据源需要重新加载。
      await appLocator<LocalAtlasSource>().invalidate();
    }
    _refresh();
    return kind == 2 ? -2 : store.progress.cards.length;
  }

  /// 导出私有词库模板（3 条示例），成功返回 true；用户取消保存返回 false。
  Future<bool> exportTemplate() async {
    try {
      return await appLocator<BackupFilePicker>()
          .saveJson(wordbookTemplate(), 'wordbook-template.json');
    } catch (_) {
      return false;
    }
  }

  /// 0=非法，1=单库备份，2=分组备份。
  int _backupKind(String json) {
    try {
      final root = jsonDecode(json) as Map<String, dynamic>;
      final progresses = root['progresses'];
      if (progresses != null) {
        if (progresses is! Map<String, dynamic> || progresses.isEmpty) {
          return 0;
        }
        for (final value in progresses.values) {
          if (value is! Map<String, dynamic>) return 0;
          Progress.fromJson(value);
        }
        return _validSettings(root['settings']) ? 2 : 0;
      }
      final p = root['progress'];
      if (p is! Map<String, dynamic>) return 0;
      Progress.fromJson(p);
      return _validSettings(root['settings']) ? 1 : 0;
    } catch (_) {
      return 0;
    }
  }

  /// 校验备份里的设置段：缺省视为合法，存在则必须可解析。
  bool _validSettings(Object? raw) {
    if (raw == null) return true;
    if (raw is! Map<String, dynamic>) return false;
    AppSettings.fromJson(raw);
    return true;
  }
}

/// 文件选择/保存由宿主注入（移动端与桌面端实现不同）。
abstract interface class BackupFilePicker {
  Future<String?> pickJson();

  /// 返回 false 表示用户取消了保存（例如桌面保存对话框点「取消」），
  /// 调用方不应提示「已保存」。
  Future<bool> saveJson(String content, String name);
}

@LazySingleton(as: BackupFilePicker)
class NoopFilePicker implements BackupFilePicker {
  @override
  Future<String?> pickJson() async => null;

  @override
  Future<bool> saveJson(String content, String name) async => false;
}
