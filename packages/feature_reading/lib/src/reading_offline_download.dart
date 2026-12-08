import 'dart:async';
import 'dart:collection';

import 'package:flutter/widgets.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:word_atlas_network/network.dart';

import 'reading_controller.dart';

part 'reading_offline_download.g.dart';

/// 离线批量下载的可查询状态。住在进程级下载器里，不随页面销毁：
/// 页面（autoDispose controller）只订阅这里，切走再回来进度仍在。
class ReadingOfflineDownloadState {
  const ReadingOfflineDownloadState({this.progress, this.lastResult});

  /// 进行中的批量进度 (done, total)；null 表示当前没有下载在跑。
  final (int, int)? progress;

  /// 最近一次完成的批量结果（含失败原因）。这是可查询的最终状态而非
  /// 一次性事件：下载结束后进入页面的用户仍能读到失败篇数。
  final ReadingOfflinePackResult? lastResult;

  bool get running => progress != null;

  int get failedCount => lastResult?.failed.length ?? 0;
}

/// Reading 离线包批量下载协调器（进程级单例）。
///
/// 为什么是 keepAlive 而不是 `ref.keepAlive()` 局部补丁：下载是长任务，
/// 状态（进度 / 已完成集合 / 最近结果 / 失败原因）必须脱离页面生命周期，
/// 与 `MeActions` 那类一次性异步写操作不同。页面销毁只影响 autoDispose
/// 的 [ReadingController]，本下载器的轮转循环与状态不受影响。
///
/// 幂等：同一批正在跑时再次 [start] 会复用当前轮——未处理的篇目并入
/// 队列，已处理（含正在处理）的篇目不重跑，绝不并发重复下载同一篇。
///
/// 平台后台限制（如实说明）：Android 上应用切后台后 Dart isolate 通常
/// 继续运行，下载不中断；iOS 切后台后应用会在有限时间内被系统挂起，
/// 进行中的请求会失败、下载暂停，长时间后台无法保证完成。因此本协调器
/// 刻意做到：paused 时不取消、不暂停任何请求；resumed 时自动续传
/// （[resumeAfterForeground]）：进行中的轮继续泵队列，上一轮 / 本轮
/// 失败的篇目幂等重试，已落盘的篇目经磁盘存在性检查跳过。不引入
/// Android 前台服务（media-playback 类型不适用于下载）与 iOS
/// `beginBackgroundTask`——跨平台的兜底策略就是回到前台续传。
@Riverpod(keepAlive: true)
class ReadingOfflineDownload extends _$ReadingOfflineDownload
    with WidgetsBindingObserver {
  /// 当前轮待处理队列（保持发起顺序）。
  final Queue<String> _queue = Queue<String>();

  /// [_queue] 的 O(1) 镜像，用于幂等去重。
  final Set<String> _pending = <String>{};

  /// 当前轮已被取出处理过的篇目（含成功 / 失败 / 正在处理）。
  final Set<String> _attempted = <String>{};

  final List<String> _succeeded = <String>[];
  final List<String> _failed = <String>[];
  final Map<String, String> _errors = <String, String>{};
  var _bytes = 0;
  var _done = 0;
  var _total = 0;
  var _pumping = false;
  var _observing = false;

  @override
  ReadingOfflineDownloadState build() {
    // 进程级生命周期观察：keepAlive 保证注册一次即常驻；
    // ref.onDispose 保证极端情况下（容器销毁）观察者成对注销。
    if (!_observing) {
      _observing = true;
      WidgetsBinding.instance.addObserver(this);
      ref.onDispose(() {
        WidgetsBinding.instance.removeObserver(this);
        _observing = false;
      });
    }
    return const ReadingOfflineDownloadState();
  }

  ReadingOfflineManager? get _manager {
    // provider 已销毁（容器 teardown / 页面级重建）后不得再触碰 ref：
    // 后台泵可能在 dispose 之后才走到这里，直接 read 会抛
    // 「Cannot use the Ref ... after it has been disposed」。
    if (!ref.mounted) return null;
    return ref.read(readingOfflineManagerProvider);
  }

  /// 发起（或并入）一次批量下载。
  ///
  /// - 当前轮正在跑：未处理的篇目并入队列，已处理的不再重跑（幂等复用），
  ///   同批重按不会并发重复下载；
  /// - 空闲：开启新一轮。已落盘篇目处理时经磁盘存在性检查跳过，
  ///   因此空闲时重按等价于「补齐缺篇 + 重试失败篇」。
  Future<void> start(List<String> ids) async {
    final manager = _manager;
    if (manager == null) return;
    final unique = <String>{...ids};
    if (unique.isEmpty) return;

    if (_pumping) {
      if (_merge(unique)) _publish();
      return;
    }

    // 新一轮。
    _resetRun();
    _merge(unique);
    // 整批一次性抬高磁盘 LRU 上限，避免逐篇写入淘汰同批刚下好的文章。
    manager.cache.ensureOfflinePackCapacity(articles: _total);
    _publish();
    await _pump();
  }

  /// WidgetsBindingObserver：paused 不做任何事（不取消、不暂停下载），
  /// resumed 自动续传未完成篇目。
  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    if (lifecycle == AppLifecycleState.resumed) {
      resumeAfterForeground();
    }
  }

  /// 回到前台的幂等续传：
  /// - 轮还在跑（iOS 挂起后进程内存仍在）：队列自然继续，把本轮已失败
  ///   的篇目重新入队重试（失败不记成永久状态）；
  /// - 上一轮已结束且存在失败篇目：仅对失败篇目开新一轮。
  /// 两种情况都先经磁盘存在性检查，已落盘的篇目不会重复下载。
  Future<void> resumeAfterForeground() async {
    final manager = _manager;
    if (manager == null) return;
    if (_pumping) {
      if (_merge(_failed.toSet(), allowRetry: true)) _publish();
      return;
    }
    if (_failed.isEmpty) return;
    final retry = _failed.toList(growable: false);
    _resetRun();
    _merge(retry);
    manager.cache.ensureOfflinePackCapacity(articles: _total);
    _publish();
    await _pump();
  }

  // —— 内部实现 ——

  /// 把篇目并入当前轮；返回是否真的新增了待处理项。
  ///
  /// [allowRetry] 为 true 时，本轮已处理过的篇目允许重新入队（后台续传
  /// 重试失败篇）；否则已处理篇目直接跳过（同批幂等复用）。
  bool _merge(Iterable<String> ids, {bool allowRetry = false}) {
    var changed = false;
    for (final id in ids) {
      if (_pending.contains(id)) continue;
      final attempted = _attempted.contains(id);
      if (attempted && !allowRetry) continue;
      _queue.addLast(id);
      _pending.add(id);
      _total++;
      changed = true;
    }
    return changed;
  }

  Future<void> _pump() async {
    if (_pumping) return;
    _pumping = true;
    try {
      // dispose 后立即停泵：队列里剩余篇目不再处理，避免在失效 ref 上继续。
      while (_queue.isNotEmpty && ref.mounted) {
        final id = _queue.removeFirst();
        _pending.remove(id);
        _attempted.add(id);
        await _processOne(id);
        _done++;
        _publish();
      }
    } finally {
      _pumping = false;
      if (_queue.isNotEmpty && ref.mounted) {
        // 泵空期间又有新篇目并入：继续本轮。
        unawaited(_pump());
      } else {
        // 轮结束：写入可查询的最终结果（非一次性事件）。
        if (ref.mounted) {
          state = ReadingOfflineDownloadState(
            lastResult: ReadingOfflinePackResult(
              succeeded: List.of(_succeeded),
              failed: List.of(_failed),
              bytes: _bytes,
              errors: Map.of(_errors),
            ),
          );
        }
      }
    }
  }

  Future<void> _processOne(String id) async {
    final manager = _manager;
    try {
      if (manager == null) {
        _recordFailure(id, '离线包管理器未注册');
        return;
      }
      final error = await manager.ensureOfflineArticle(id);
      if (error != null) {
        _recordFailure(id, error);
        return;
      }
      _succeeded.add(id);
      // 重试成功：清除该篇的失败记录，不把失败记成永久状态。
      if (_failed.remove(id)) {
        _errors.remove(id);
      }
      _bytes += await manager.cache.bytesOf(id);
    } on Object catch (e) {
      _recordFailure(id, '$e');
    }
  }

  void _recordFailure(String id, String error) {
    if (!_failed.contains(id)) _failed.add(id);
    _errors[id] = error;
  }

  void _resetRun() {
    _queue.clear();
    _pending.clear();
    _attempted.clear();
    _succeeded.clear();
    _failed.clear();
    _errors.clear();
    _bytes = 0;
    _done = 0;
    _total = 0;
  }

  void _publish() {
    if (!ref.mounted) return;
    state = ReadingOfflineDownloadState(
      progress: (_done, _total),
      lastResult: state.lastResult,
    );
  }
}
