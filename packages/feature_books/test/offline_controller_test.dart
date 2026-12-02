import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_books/src/offline_controller.dart';
import 'package:word_atlas_network/network.dart';
import 'package:word_atlas_storage/storage.dart';

Chapter _chapter(String book, int n) => Chapter(
      book: book,
      n: n,
      label: 'Chapter $n',
      labelZh: '第 $n 章',
      paras: const <Paragraph>[],
    );

Book _book(String id, int chapters) => Book(
      id: id,
      title: 'T',
      titleZh: '书',
      author: 'A',
      authorZh: '作者',
      year: 2000,
      accent: 'uk',
      level: 'B1',
      chapterCount: chapters,
      cover: 'books/$id/cover-480.webp',
      coverSmall: 'books/$id/cover-480.webp',
      chapters: [
        for (var i = 1; i <= chapters; i++)
          ChapterMeta(
            n: i,
            label: 'Chapter $i',
            labelZh: '第 $i 章',
            words: 100,
            minutes: 5,
            audio: false,
          ),
      ],
      firstLine: 'x',
      firstLineZh: 'x',
      blurbZh: '',
      tone: 'warm',
    );

/// 可断网的假数据源。
class _FakeSource implements BooksSource {
  _FakeSource();

  bool online = true;
  int chapterLoads = 0;

  @override
  Future<BooksIndex> loadIndex() async => const BooksIndex(books: <Book>[]);

  @override
  Future<Chapter> loadChapter(String bookId, int chapter) async {
    chapterLoads++;
    if (!online) throw StateError('offline');
    return _chapter(bookId, chapter);
  }

  @override
  Future<void> prefetch(String bookId, int chapter) async {}

  @override
  Future<BooksCacheInfo> cacheInfo() async => BooksCacheInfo.empty;

  @override
  Future<void> clearCache() async {}

  @override
  String coverUrl(String bookId, {bool thumb = false}) => 'cover://$bookId';

  @override
  String? audioUrl(String bookId, int chapter, String pid, {bool zh = false}) =>
      null;
}

void main() {
  late Directory temp;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('fb-offline-test-');
  });

  tearDown(() {
    if (temp.existsSync()) temp.deleteSync(recursive: true);
  });

  ProviderContainer containerWith(BookOfflineManager? manager) =>
      ProviderContainer(
        overrides: [
          bookOfflineManagerProvider.overrideWith((ref) => manager),
        ],
      );

  BookOfflineManager buildManager(_FakeSource source) => BookOfflineManager(
        source,
        BooksAssetCache(
          (path) async => path.contains('cover') ? <int>[1, 2] : <int>[],
          cacheDirectory: () async => temp,
        ),
        cacheDirectory: () async => temp,
      );

  test('offlineEntryVisible：闸门关闭或管理器缺失时隐藏入口', () {
    expect(
      offlineEntryVisible(remoteEnabled: true, managerAvailable: true),
      isTrue,
    );
    expect(
      offlineEntryVisible(remoteEnabled: false, managerAvailable: true),
      isFalse,
      reason: 'release 内部分发构建应隐藏离线包入口',
    );
    expect(
      offlineEntryVisible(remoteEnabled: true, managerAvailable: false),
      isFalse,
      reason: '宿主未注册管理器时应隐藏离线包入口',
    );
  });

  test('未注册管理器：封面为 null、离线状态未就绪', () async {
    final container = containerWith(null);
    addTearDown(container.dispose);

    expect(await container.read(bookCoverFileProvider('b1').future), isNull);
    final status = await container.read(bookOfflineStatusProvider('b1').future);
    expect(status.ready, isFalse);
  });

  test('已注册管理器：封面下载落盘可读', () async {
    final container = containerWith(buildManager(_FakeSource()));
    addTearDown(container.dispose);

    final file = await container.read(bookCoverFileProvider('b1').future);
    expect(file, isNotNull);
    expect(file!.existsSync(), isTrue);
  });

  test('下载成功：状态变为就绪，进度归零', () async {
    final source = _FakeSource();
    final container = containerWith(buildManager(source));
    addTearDown(container.dispose);

    final notifier = container.read(
      offlinePackDownloaderProvider('b1').notifier,
    );
    await notifier.download(_book('b1', 3));

    expect(source.chapterLoads, 3);
    final status = await container.read(bookOfflineStatusProvider('b1').future);
    expect(status.ready, isTrue);
    expect(status.chapters, 3);
    expect(
      container.read(offlinePackDownloaderProvider('b1')).progress,
      isNull,
      reason: '下载结束后进度应清空',
    );
    final result =
        container.read(offlinePackDownloaderProvider('b1')).result;
    expect(result?.success, isTrue);
  });

  test('OfflinePackState：三态标签与修复判定', () {
    final ready = OfflinePackState.fromCoverage(
      const BookOfflineCoverage(
        marked: true,
        cachedChapters: <int>[1, 2],
        totalChapters: 2,
        complete: true,
      ),
    );
    expect(ready.phase, OfflinePackPhase.ready);
    expect(ready.label, '已就绪');
    expect(ready.needsRepair, isFalse);

    final partial = OfflinePackState.fromCoverage(
      const BookOfflineCoverage(
        marked: true,
        cachedChapters: <int>[2, 3],
        totalChapters: 3,
        complete: false,
      ),
    );
    expect(partial.phase, OfflinePackPhase.partial);
    expect(partial.label, '部分缓存（2/3 章）');
    expect(partial.needsRepair, isTrue);

    final absent = OfflinePackState.fromCoverage(BookOfflineCoverage.empty);
    expect(absent.phase, OfflinePackPhase.notDownloaded);
    expect(absent.label, '未下载');
  });

  test('未注册管理器：离线状态为未下载', () async {
    final container = containerWith(null);
    addTearDown(container.dispose);

    final state = await container.read(offlinePackStateProvider('b1').future);
    expect(state.phase, OfflinePackPhase.notDownloaded);
  });

  test('章节丢失后状态为部分缓存，repair 续传后恢复已就绪', () async {
    final source = _FakeSource();
    final cached = CachedBooksSource(
      source,
      cacheDirectory: () async => temp,
      memoryLimit: 1,
      diskLimitChapters: 12,
    );
    final manager = BookOfflineManager(
      cached,
      BooksAssetCache(
        (path) async => <int>[1],
        cacheDirectory: () async => temp,
      ),
      cacheDirectory: () async => temp,
    );
    final container = containerWith(manager);
    addTearDown(container.dispose);
    final book = _book('b1', 3);

    await manager.prepare(book);
    File(
      '${temp.path}${Platform.pathSeparator}books-cache'
      '${Platform.pathSeparator}b1${Platform.pathSeparator}ch-1.json',
    ).deleteSync();
    var state = await container.read(offlinePackStateProvider('b1').future);
    expect(state.phase, OfflinePackPhase.partial);
    expect(state.label, '部分缓存（2/3 章）');

    final progress = <int>[];
    container.listen(offlinePackDownloaderProvider('b1'), (_, next) {
      if (next.progress != null) progress.add(next.progress!.$1);
    });
    await container
        .read(offlinePackDownloaderProvider('b1').notifier)
        .repair(book);

    expect(
      container.read(offlinePackDownloaderProvider('b1')).result?.success,
      isTrue,
    );
    expect(progress, isNotEmpty);
    state = await container.read(offlinePackStateProvider('b1').future);
    expect(state.phase, OfflinePackPhase.ready);
  });

  test('网络失败：repair 返回失败且状态保持部分缓存', () async {
    final source = _FakeSource();
    final cached = CachedBooksSource(
      source,
      cacheDirectory: () async => temp,
      memoryLimit: 1,
      diskLimitChapters: 2,
    );
    final manager = BookOfflineManager(
      cached,
      BooksAssetCache(
        (path) async => <int>[1],
        cacheDirectory: () async => temp,
      ),
      cacheDirectory: () async => temp,
    );
    final container = containerWith(manager);
    addTearDown(container.dispose);
    final book = _book('b1', 3);
    await manager.prepare(book);

    source.online = false;
    await container
        .read(offlinePackDownloaderProvider('b1').notifier)
        .repair(book);

    final result = container.read(offlinePackDownloaderProvider('b1')).result;
    expect(result?.success, isFalse);
    expect(result?.error, isNotNull);
    final state = await container.read(offlinePackStateProvider('b1').future);
    expect(state.phase, OfflinePackPhase.partial);
  });

  test('X3：offlineCapacityCaption 展示离线专用容量基线', () {
    final caption = offlineCapacityCaption();
    expect(caption, contains('64 章'));
    expect(caption, contains('24 MiB'));
    expect(caption, contains('自动扩容'));
  });

  test('X3：offlineFailureHint 容量不足给专项提示，其他失败保持 null', () {
    final capacity = BookOfflineResult.failure(
      done: 2,
      total: 3,
      error: const BooksOfflineCapacityException(required: 3, available: 2),
    );
    expect(offlineFailureHint(capacity), contains('最多 2 章，本书 3 章'));
    expect(
      offlineFailureHint(BookOfflineResult.failure(done: 0, total: 3, error: StateError('offline'))),
      isNull,
    );
    expect(offlineFailureHint(BookOfflineResult.success(done: 3, total: 3)), isNull);
    expect(offlineFailureHint(null), isNull);
  });

  test('网络失败：下载结果为失败且状态未就绪', () async {
    final container = containerWith(buildManager(_FakeSource()..online = false));
    addTearDown(container.dispose);

    await container
        .read(offlinePackDownloaderProvider('b1').notifier)
        .download(_book('b1', 3));

    final result =
        container.read(offlinePackDownloaderProvider('b1')).result;
    expect(result?.success, isFalse);
    final status = await container.read(bookOfflineStatusProvider('b1').future);
    expect(status.ready, isFalse);
  });

  test('Y2 offlineCleanupEntryVisible：闸门/管理器/已打包数任一不满足即隐藏', () {
    expect(
      offlineCleanupEntryVisible(
        remoteEnabled: true,
        managerAvailable: true,
        packagedCount: 1,
      ),
      isTrue,
    );
    expect(
      offlineCleanupEntryVisible(
        remoteEnabled: false,
        managerAvailable: true,
        packagedCount: 1,
      ),
      isFalse,
    );
    expect(
      offlineCleanupEntryVisible(
        remoteEnabled: true,
        managerAvailable: false,
        packagedCount: 1,
      ),
      isFalse,
    );
    expect(
      offlineCleanupEntryVisible(
        remoteEnabled: true,
        managerAvailable: true,
        packagedCount: 0,
      ),
      isFalse,
    );
  });

  test('Y2 clearAllOfflinePacks：逐本删除、只回落一次容量，角标恢复未下载', () async {
    final cached = CachedBooksSource(
      _FakeSource(),
      cacheDirectory: () async => temp,
      memoryLimit: 1,
      diskLimitChapters: 2,
      diskLimitBytes: 1024,
    );
    var releases = 0;
    final manager = BookOfflineManager(
      cached,
      BooksAssetCache(
        (path) async => <int>[1],
        cacheDirectory: () async => temp,
      ),
      cacheDirectory: () async => temp,
      configureCapacity: (chapters, bytes) async {
        cached.ensureOfflinePackCapacity(chapters: chapters);
      },
      releaseOfflineCapacity: () async {
        releases++;
        await cached.restoreDefaultCapacity(deleteOverflow: true);
      },
    );
    expect((await manager.prepare(_book('b1', 3))).success, isTrue);
    expect((await manager.prepare(_book('b2', 3))).success, isTrue);
    final container = containerWith(manager);
    addTearDown(container.dispose);
    expect(
      (await container.read(offlinePackStateProvider('b1').future)).phase,
      OfflinePackPhase.ready,
    );
    expect(cached.diskLimitChapters, 64);

    final result = await clearAllOfflinePacks(manager);
    expect(result.success, isTrue);
    expect(result.total, 2);
    expect(result.deleted, 2);
    expect(result.ids, <String>['b1', 'b2']);
    expect(releases, 1, reason: '批量删除只回落一次容量');
    expect(cached.diskLimitChapters, 2);
    expect(cached.diskLimitBytes, 1024);
    expect(await manager.packagedBookIds(), isEmpty);
    expect(offlineCleanupHint(result), isNull);

    // 模拟 UI 清理后的 provider 刷新：角标回到 notDownloaded。
    for (final id in result.ids) {
      container.invalidate(offlinePackStateProvider(id));
    }
    expect(
      (await container.read(offlinePackStateProvider('b1').future)).phase,
      OfflinePackPhase.notDownloaded,
    );
    expect(
      (await container.read(offlinePackStateProvider('b2').future)).phase,
      OfflinePackPhase.notDownloaded,
    );
  });

  test('Y2 offlineCleanupHint：删除失败与容量回落失败给出内联文案', () {
    final failed = OfflinePackCleanupResult(
      ids: const <String>['b1'],
      deleted: 0,
      total: 1,
      capacityReleased: true,
      failures: const <String, String>{
        'b1': '删除离线包标记失败：file in use',
      },
    );
    expect(offlineCleanupHint(failed), contains('删除离线包标记失败'));

    final notReleased = OfflinePackCleanupResult(
      ids: const <String>[],
      deleted: 0,
      total: 0,
      capacityReleased: false,
    );
    expect(offlineCleanupHint(notReleased), contains('容量回落失败'));
  });
}
