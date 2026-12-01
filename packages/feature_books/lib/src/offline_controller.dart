import 'dart:io';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:word_atlas_core/core.dart';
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

/// 发起整书离线包预生成：成功后刷新状态，失败保留 error 供 UI 提示。
@riverpod
class OfflinePackDownloader extends _$OfflinePackDownloader {
  @override
  OfflinePackUi build(String bookId) {
    // 下载期间允许无界面监听（如后台发起），避免中途被回收。
    ref.keepAlive();
    return const OfflinePackUi();
  }

  Future<void> download(Book book) async {
    final manager = ref.read(bookOfflineManagerProvider);
    if (manager == null || state.running) return;
    state = const OfflinePackUi(progress: (0, 0));
    final result = await manager.prepare(
      book,
      onProgress: (done, total) {
        if (ref.mounted) state = OfflinePackUi(progress: (done, total));
      },
    );
    if (!ref.mounted) return;
    if (result.success) {
      ref.invalidate(bookOfflineStatusProvider(bookId));
    }
    state = OfflinePackUi(result: result);
  }
}
