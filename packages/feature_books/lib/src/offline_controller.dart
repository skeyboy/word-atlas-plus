import 'dart:io';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_network/network.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

part 'offline_controller.g.dart';

/// 整书离线包管理器（W3）：由宿主 DI 提供，未注册时为 null（入口隐藏）。
@riverpod
BookOfflineManager? bookOfflineManager(Ref ref) =>
    appLocator.isRegistered<BookOfflineManager>()
        ? appLocator<BookOfflineManager>()
        : null;

/// 书架封面：优先磁盘缓存，离线也能显示；失败返回 null（回退网络 / 占位）。
@riverpod
Future<File?> bookCoverFile(Ref ref, String bookId, {bool thumb = true}) async {
  final manager = ref.watch(bookOfflineManagerProvider);
  if (manager == null) return null;
  return manager.assets.cover(bookId, thumb: thumb);
}

/// 整书离线包状态（已预生成时为 ready）。
@riverpod
Future<BookOfflineStatus> bookOfflineStatus(Ref ref, String bookId) async {
  final manager = ref.watch(bookOfflineManagerProvider);
  if (manager == null) return BookOfflineStatus.notReady;
  return manager.status(bookId);
}

/// 整书离线包覆盖三态（W5）：在「已就绪 / 未下载」之间增加「部分缓存」。
enum OfflinePackPhase { notDownloaded, partial, ready }

/// 面向 UI 的离线包状态；[label] 可直接用于角标 / 缓存面板。
class OfflinePackState {
  const OfflinePackState(this.phase, {this.cached = 0, this.total = 0});

  final OfflinePackPhase phase;
  final int cached;
  final int total;

  bool get needsRepair => phase == OfflinePackPhase.partial;

  String get label => switch (phase) {
        OfflinePackPhase.ready => '已就绪',
        OfflinePackPhase.partial => '部分缓存（$cached/$total 章）',
        OfflinePackPhase.notDownloaded => '未下载',
      };

  static OfflinePackState fromCoverage(BookOfflineCoverage coverage) {
    if (!coverage.marked) {
      return const OfflinePackState(OfflinePackPhase.notDownloaded);
    }
    final phase = coverage.complete
        ? OfflinePackPhase.ready
        : OfflinePackPhase.partial;
    return OfflinePackState(
      phase,
      cached: coverage.cachedCount,
      total: coverage.totalChapters,
    );
  }
}

/// UI 层本地化标签（[label] 为纯逻辑中文基线，供单测与无 locale 场景）。
extension OfflinePackStateI18n on OfflinePackState {
  String get i18nLabel => switch (phase) {
        OfflinePackPhase.ready => t.books.offlineReady,
        OfflinePackPhase.partial => t.books.offlinePartial
            .replaceAll('{cached}', '$cached')
            .replaceAll('{total}', '$total'),
        OfflinePackPhase.notDownloaded => t.books.offlineNotDownloaded,
      };
}

/// 离线包真实覆盖度（标记 + 按书磁盘章节），供 UI 与测试直接读取。
@riverpod
Future<BookOfflineCoverage> bookOfflineCoverage(Ref ref, String bookId) async {
  final manager = ref.watch(bookOfflineManagerProvider);
  if (manager == null) return BookOfflineCoverage.empty;
  return manager.offlineCoverage(bookId);
}

/// 三态离线包状态：书卡角标与设置缓存面板共用。
@riverpod
Future<OfflinePackState> offlinePackState(Ref ref, String bookId) async {
  final coverage = await ref.watch(bookOfflineCoverageProvider(bookId).future);
  return OfflinePackState.fromCoverage(coverage);
}

/// 缓存面板展示的离线专用容量说明（X3，内联中文过渡，待 i18n 回填）。
///
/// 数值与 network/storage 的离线容量基线保持一致；宿主注入扩容回调后，
/// 下载整书离线包时会自动把磁盘 LRU 扩容到该量级。
String offlineCapacityCaption() =>
    '离线专用容量：最多 ${BookOfflineManager.offlinePackDiskLimitChapters} 章 / '
    '${BookOfflineManager.offlinePackDiskLimitBytes ~/ (1024 * 1024)} MiB'
    '（下载整书离线包时自动扩容）';

/// UI 层本地化容量说明（纯逻辑 [offlineCapacityCaption] 保留中文基线供单测）。
String offlineCapacityCaptionI18n() => t.books.offlineCapacityCaption
    .replaceAll('{chapters}', '${BookOfflineManager.offlinePackDiskLimitChapters}')
    .replaceAll(
      '{mib}',
      '${BookOfflineManager.offlinePackDiskLimitBytes ~/ (1024 * 1024)}',
    );

/// 续传 / 下载失败时给 UI 的明确提示（X3，纯逻辑便于单测）。
///
/// 容量不足返回专项文案（而非笼统的「检查网络」），其余失败返回 null
/// 让调用方沿用既有网络失败提示。
String? offlineFailureHint(BookOfflineResult? result) {
  if (result == null || result.success) return null;
  final error = result.error;
  if (error is BooksOfflineCapacityException) return error.hint;
  return null;
}

/// 批量清理离线包并收缩缓存的结果（Y2，纯逻辑便于单测）。
class OfflinePackCleanupResult {
  const OfflinePackCleanupResult({
    required this.ids,
    required this.deleted,
    required this.total,
    required this.capacityReleased,
    this.failures = const <String, String>{},
  });

  /// 本次处理过的书籍 ID（供 UI 逐本刷新角标）。
  final List<String> ids;

  /// 成功删除的书籍数。
  final int deleted;

  /// 清理前已打包的书籍总数。
  final int total;

  /// 容量回落回调是否成功（未注入回调视为 true）。
  final bool capacityReleased;

  /// 删除失败的书籍 → 原因。
  final Map<String, String> failures;

  bool get success =>
      failures.isEmpty && deleted == total && capacityReleased;
}

/// 逐本删除全部离线包，最后统一通知宿主释放扩容容量（Y2）。
///
/// 单本删除传 [deleteOfflinePack(releaseCapacity: false)]，避免在删除中途
/// 过早收紧 LRU 而淘汰其它书的章节；全部删除后只调用一次容量回落。
Future<OfflinePackCleanupResult> clearAllOfflinePacks(
  BookOfflineManager manager, {
  String deleteFailedReason = '删除失败',
}) async {
  final ids = await manager.packagedBookIds();
  final failures = <String, String>{};
  for (final id in ids) {
    final result = await manager.deleteOfflinePack(id, releaseCapacity: false);
    if (!result.success) {
      failures[id] = result.reason ?? deleteFailedReason;
    }
  }
  final released = await manager.releaseOfflineCapacity();
  return OfflinePackCleanupResult(
    ids: ids,
    deleted: ids.length - failures.length,
    total: ids.length,
    capacityReleased: released,
    failures: failures,
  );
}

/// 清理结果的 UI 提示（纯逻辑中文基线，供单测）；成功返回 null。
String? offlineCleanupHint(OfflinePackCleanupResult result) {
  if (result.success) return null;
  if (result.failures.isNotEmpty) {
    return '清理离线包失败：${result.failures.values.first}';
  }
  if (!result.capacityReleased) return '缓存容量回落失败，请重试';
  return null;
}

/// UI 层本地化清理提示（纯逻辑 [offlineCleanupHint] 保留中文基线供单测）。
String? offlineCleanupHintI18n(OfflinePackCleanupResult result) {
  if (result.success) return null;
  if (result.failures.isNotEmpty) {
    return t.books.offlineCleanupFailedWithReason
        .replaceAll('{reason}', result.failures.values.first);
  }
  if (!result.capacityReleased) return t.books.offlineCapacityReleaseFailed;
  return null;
}

/// 清理入口可见性：闸门关闭、管理器缺失或无已打包书籍时隐藏（纯函数便于单测）。
bool offlineCleanupEntryVisible({
  required bool remoteEnabled,
  required bool managerAvailable,
  required int packagedCount,
}) =>
    remoteEnabled && managerAvailable && packagedCount > 0;

/// 单本书离线包的下载状态：进行中进度与最近一次结果。
class OfflinePackUi {
  const OfflinePackUi({this.progress, this.result});

  /// (done, total)；null 表示未在下载。
  final (int, int)? progress;

  final BookOfflineResult? result;

  bool get running => progress != null;
}

/// 离线包入口可见性：授权闸门关闭或管理器未注册时隐藏（纯函数，便于单测）。
bool offlineEntryVisible({
  required bool remoteEnabled,
  required bool managerAvailable,
}) =>
    remoteEnabled && managerAvailable;

/// 发起整书离线包预生成 / 续传：成功后刷新状态，失败保留 error 供 UI 提示。
@riverpod
class OfflinePackDownloader extends _$OfflinePackDownloader {
  @override
  OfflinePackUi build(String bookId) {
    // 下载期间允许无界面监听（如后台发起），避免中途被回收。
    ref.keepAlive();
    return const OfflinePackUi();
  }

  Future<void> download(Book book, {bool repair = false}) async {
    final manager = ref.read(bookOfflineManagerProvider);
    if (manager == null || state.running) return;
    state = const OfflinePackUi(progress: (0, 0));
    void report(int done, int total) {
      if (ref.mounted) state = OfflinePackUi(progress: (done, total));
    }

    final result = repair
        ? await manager.refreshOfflinePack(
            bookId,
            book: book,
            onProgress: report,
          )
        : await manager.prepare(book, onProgress: report);
    if (!ref.mounted) return;
    if (result.success) {
      ref.invalidate(bookOfflineStatusProvider(bookId));
      ref.invalidate(bookOfflineCoverageProvider(bookId));
      ref.invalidate(offlinePackStateProvider(bookId));
    }
    state = OfflinePackUi(result: result);
  }

  /// 「部分缓存」状态下的修复 / 续传入口，进度与首次下载一致。
  Future<void> repair(Book book) => download(book, repair: true);
}
