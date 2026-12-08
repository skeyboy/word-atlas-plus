import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_reading/src/reading_controller.dart';
import 'package:word_atlas_feature_reading/src/reading_offline_download.dart';
import 'package:word_atlas_network/network.dart';

import 'reading_offline_fixture.dart';

/// 进程级离线下载协调器 ReadingOfflineDownload 的行为测试。
///
/// 覆盖：
/// - 下载脱离页面生命周期：容器无监听（页面销毁）时下载继续，
///   状态可随时查询（进度 + 最终结果）；
/// - 同批幂等：正在跑时重按不并发重复下载；
/// - 生命周期：paused 不取消下载；resumed 续传失败篇目、跳过已落盘篇目；
/// - 失败语义：单篇失败不中断整批，失败不记成永久状态。
void main() {
  // WidgetsBindingObserver 注册 / 生命周期派发需要 binding。
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temp;
  late _FakeReadingSource source;
  late ReadingOfflineManager manager;
  late ProviderContainer container;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('reading-offline-download-');
    source = _FakeReadingSource(
      gatedIds: const <String>{'a3', 'a4'},
    );
    manager = ReadingOfflineManager(
      ReadingAssetCache(
        (path) async => detailBytes(idFromPath(path)),
        cacheDirectory: () async => temp,
      ),
      source,
    );
    container = ProviderContainer(overrides: [
      readingOfflineManagerProvider.overrideWithValue(manager),
    ]);
    addTearDown(container.dispose);
    addTearDown(() {
      if (temp.existsSync()) temp.deleteSync(recursive: true);
    });
  });

  ReadingOfflineDownload notifier() =>
      container.read(readingOfflineDownloadProvider.notifier);

  ReadingOfflineDownloadState state() =>
      container.read(readingOfflineDownloadProvider);

  File fileFor(String id) => File(
        '${temp.path}${Platform.pathSeparator}reading'
        '${Platform.pathSeparator}$id.json',
      );

  int callCount(String id) =>
      source.calls.where((c) => c == id).length;

  /// 轮询等待条件成立（避免固定 sleep 的 flaky）。
  Future<void> waitUntil(bool Function() cond,
      {Duration timeout = const Duration(seconds: 5)}) async {
    final deadline = DateTime.now().add(timeout);
    while (!cond()) {
      if (DateTime.now().isAfter(deadline)) fail('等待条件超时');
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  Future<void> waitUntilCached(List<String> ids) =>
      waitUntil(() => ids.every((id) => fileFor(id).existsSync()));

  test('批量下载：进度推进、全部落盘，结束后结果可查询（无需任何页面监听）',
      () async {
    const ids = <String>['a1', 'a2'];

    // 模拟页面发起后立刻销毁：容器自始至终没有监听下载器之外的 provider，
    // keepAlive 的下载器状态依旧可查询。
    await notifier().start(ids);

    final st = state();
    expect(st.progress, isNull, reason: '轮已结束，progress 应清空');
    expect(st.lastResult, isNotNull, reason: '最终结果必须是可查询状态');
    expect(st.lastResult!.success, isTrue);
    expect(st.lastResult!.succeeded, ids);
    expect(await manager.cachedIds(), ids);

    // 已完成批次再次发起：全部磁盘命中，不重复发在线请求。
    final callsBefore = List.of(source.calls);
    await notifier().start(ids);
    expect(source.calls, callsBefore, reason: '已落盘篇目不应重复下载');
  });

  test('页面切走（容器无监听）下载继续；重进可查询进行中进度；同批重按幂等',
      () async {
    const ids = <String>['a1', 'a2', 'a3', 'a4'];

    unawaited(notifier().start(ids));
    // 前 2 篇落盘（慢门控只挡 a3/a4，模拟慢速网络）。
    await waitUntilCached(const <String>['a1', 'a2']);
    // 落盘与 _done 自增之间隔着一个事件循环窗口，CI 慢机器会放大该窗口：
    // 断进度前直接等同一数据源的计数，避免读到「文件已落盘但 progress 未更新」。
    await waitUntil(() => (state().progress?.$1 ?? 0) >= 2);

    // —— 模拟页面销毁后重新进入：无任何监听重建，直接订阅状态。——
    final st = state();
    expect(st.progress, isNotNull, reason: '重新进入页面应能读到进行中的下载');
    expect(st.progress!.$2, 4);
    expect(st.progress!.$1, greaterThanOrEqualTo(2));

    // 用户重按「下载离线包」：同批正在跑，应幂等复用，不重复下载。
    unawaited(notifier().start(ids));
    // 给合并判定留出事件循环轮次，然后确认没有对 a3/a4 发起第二次请求。
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(callCount('a3'), 1, reason: 'a3 正在下载，重按不应并发重复发起');
    expect(callCount('a4'), lessThanOrEqualTo(1),
        reason: 'a4 尚未出队或已在队列，重按不应使其重复入队');

    // 放行剩余文章，下载继续并在页面外完成。
    source.openAll();
    await waitUntilCached(ids);
    await waitUntil(() => state().progress == null);

    final done = state();
    expect(done.lastResult!.success, isTrue);
    expect(done.lastResult!.succeeded, ids);
    expect(callCount('a3'), 1);
    expect(callCount('a4'), 1);
  });

  test('handleAppLifecycleStateChanged(paused) 后下载不被取消、继续完成',
      () async {
    const ids = <String>['a1', 'a2', 'a3', 'a4'];

    // build 先执行，注册 WidgetsBindingObserver。
    notifier();
    unawaited(notifier().start(ids));
    await waitUntilCached(const <String>['a1', 'a2']);

    // 应用切后台：不得主动取消下载。
    WidgetsBinding.instance
        .handleAppLifecycleStateChanged(AppLifecycleState.paused);
    expect(state().progress, isNotNull, reason: '切后台不应取消下载');

    source.openAll();
    await waitUntilCached(ids);
    await waitUntil(() => state().progress == null);
    expect(state().lastResult!.success, isTrue,
        reason: '切后台后下载应继续完成（Android isolate 存活）');
  });

  test('resumed 后自动续传：失败篇目重试成功，已落盘篇目不重复请求',
      () async {
    // b1 不在门控集中，让整轮在无人工放行的情况下自然跑完。
    const ids = <String>['a1', 'a2', 'b1'];
    source.failIds.add('a2');

    await notifier().start(ids);
    var st = state();
    expect(st.lastResult!.failed, <String>['a2']);
    expect(st.lastResult!.errors['a2'], isNotNull);
    expect(fileFor('a1').existsSync(), isTrue);
    expect(fileFor('b1').existsSync(), isTrue);

    final a1Calls = callCount('a1');
    final b1Calls = callCount('b1');
    source.failIds.remove('a2');

    // 切后台再回前台：resumed 触发续传，仅重试失败篇目。
    WidgetsBinding.instance
        .handleAppLifecycleStateChanged(AppLifecycleState.paused);
    WidgetsBinding.instance
        .handleAppLifecycleStateChanged(AppLifecycleState.resumed);

    await waitUntil(() => fileFor('a2').existsSync());
    await waitUntil(() => state().progress == null);

    st = state();
    expect(st.lastResult!.success, isTrue, reason: '失败篇目应被续传重试');
    expect(callCount('a1'), a1Calls, reason: '已落盘篇目不应重复下载');
    expect(callCount('b1'), b1Calls, reason: '已落盘篇目不应重复下载');
    expect(callCount('a2'), 2, reason: '失败篇目恰好重试一次');
  });

  test('iOS 挂起场景：resumed 时进行中的轮把已失败篇目重新入队重试',
      () async {
    const ids = <String>['a1', 'a2', 'a3', 'a4'];
    source.failIds.add('a2');

    notifier();
    unawaited(notifier().start(ids));
    // 轮进行中回到前台：失败篇目应被并入当前轮重试。
    await waitUntil(() => callCount('a3') == 1);

    // 轮进行中回到前台：失败篇目应被并入当前轮重试。
    WidgetsBinding.instance
        .handleAppLifecycleStateChanged(AppLifecycleState.paused);
    WidgetsBinding.instance
        .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    source.failIds.remove('a2');
    source.openAll();

    await waitUntilCached(ids);
    await waitUntil(() => state().progress == null);

    final st = state();
    expect(st.lastResult!.success, isTrue, reason: 'a2 重试后应成功');
    expect(callCount('a2'), 2, reason: '失败篇目在续传中恰好重试一次');
  });

  test('单篇失败不中断整批，失败原因与成功集合均可查询', () async {
    // c1 / c2 不在门控集中，整轮自然跑完。
    source.failIds.add('c1');

    await notifier().start(const <String>['c1', 'c2']);

    final st = state();
    expect(st.progress, isNull);
    expect(st.lastResult!.succeeded, <String>['c2']);
    expect(st.lastResult!.failed, <String>['c1']);
    expect(st.lastResult!.errors['c1'], isNotNull);
    expect(await manager.cachedIds(), <String>['c2']);
  });
}

/// 假数据源：[gatedIds] 中 id 的 [loadReading] 在 [openAll] 前挂起
/// （门控 completer 构造时预建，openAll 后发起的调用直接放行）；
/// [failIds] 中的 id 每次调用都失败，直到被移除（模拟网络恢复）。
/// 记录每次 [loadReading] 调用供断言。
class _FakeReadingSource implements ReadingSource {
  _FakeReadingSource({this.gatedIds = const <String>{}}) {
    for (final id in gatedIds) {
      gates[id] = Completer<void>();
    }
  }

  final Set<String> gatedIds;
  final Map<String, Completer<void>> gates = <String, Completer<void>>{};
  final Set<String> failIds = <String>{};
  final List<String> calls = <String>[];

  @override
  Future<List<ReadingMeta>> loadReadingIndex() async => const <ReadingMeta>[];

  @override
  Future<ReadingDetail> loadReading(String id) async {
    calls.add(id);
    final gate = gates[id];
    if (gate != null && !gate.isCompleted) await gate.future;
    if (failIds.contains(id)) {
      throw const ReadingLoadException('网络不可用');
    }
    return detail(id);
  }

  void openAll() {
    for (final gate in gates.values) {
      if (!gate.isCompleted) gate.complete();
    }
  }
}
