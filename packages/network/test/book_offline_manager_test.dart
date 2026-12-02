import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_network/src/impl/book_offline_manager.dart';
import 'package:word_atlas_network/src/impl/books_asset_cache.dart';
import 'package:word_atlas_storage/src/books_cache.dart';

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
      cover: 'books/$id/cover.webp',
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
            plate: i == 1 ? 'books/$id/plates/1.webp' : null,
          ),
      ],
      firstLine: 'x',
      firstLineZh: 'x',
      blurbZh: '',
      tone: 'warm',
    );

/// 可断网、可记录调用次数的假数据源。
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

/// 只暴露磁盘章节容量（鸭子类型）的假源，用于验证容量不足快速失败。
class _FakeSourceWithCapacity extends _FakeSource {
  _FakeSourceWithCapacity(this.diskLimitChapters);

  final int diskLimitChapters;
}

void main() {
  late Directory temp;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('book-offline-test-');
  });

  tearDown(() {
    if (temp.existsSync()) temp.deleteSync(recursive: true);
  });

  Directory cacheRoot() =>
      Directory('${temp.path}${Platform.pathSeparator}books-cache');

  BookOfflineManager buildManager(
    BooksSource source, {
    Future<List<int>> Function(String path)? fetch,
    Future<void> Function()? releaseOfflineCapacity,
  }) =>
      BookOfflineManager(
        source,
        BooksAssetCache(
          fetch ??
              (path) async => switch (path) {
                    _ => <int>[1, 2],
                  },
          cacheDirectory: () async => temp,
        ),
        cacheDirectory: () async => temp,
        releaseOfflineCapacity: releaseOfflineCapacity,
      );

  test('全部成功：写离线标记，status 变为就绪', () async {
    final source = _FakeSource();
    final manager = buildManager(source);

    expect(await manager.status('b1').then((s) => s.ready), isFalse);

    final result = await manager.prepare(_book('b1', 3));
    expect(result.success, isTrue);
    expect(result.done, 3);
    expect(source.chapterLoads, 3);

    final status = await manager.status('b1');
    expect(status.ready, isTrue);
    expect(status.chapters, 3);
    expect(status.assets, 3, reason: '2 封面 + 1 插画');
    expect(status.at, isNotNull);
  });

  test('进度回调逐章上报', () async {
    final manager = buildManager(_FakeSource());
    final progress = <int>[];
    await manager.prepare(_book('b1', 3), onProgress: (d, t) => progress.add(d));
    expect(progress, <int>[1, 2, 3]);
  });

  test('章节下载失败：返回失败且不写标记', () async {
    final source = _FakeSource()..online = false;
    final manager = buildManager(source);

    final result = await manager.prepare(_book('b1', 3));
    expect(result.success, isFalse);
    expect(result.error, isNotNull);
    expect(
      await manager.status('b1').then((s) => s.ready),
      isFalse,
      reason: '失败不应写离线标记',
    );
  });

  test('资产下载失败：返回失败且不写标记', () async {
    final manager = buildManager(
      _FakeSource(),
      fetch: (path) async {
        // ignore: avoid_print
        print('FETCH $path');
        if (path.endsWith('plates/1.webp')) throw StateError('404');
        return <int>[1];
      },
    );

    final result = await manager.prepare(_book('b1', 2));
    // ignore: avoid_print
    print('DBG success=${result.success} error=${result.error}');
    expect(result.success, isFalse);
    expect(result.error, isA<BooksOfflineAssetException>());
    expect(await manager.status('b1').then((s) => s.ready), isFalse);
  });

  test('非法 bookId 不写标记、状态恒为未就绪', () async {
    final manager = buildManager(_FakeSource());
    expect(await manager.status('../evil').then((s) => s.ready), isFalse);
    expect(cacheRoot().existsSync(), isFalse, reason: '非法 id 不应创建目录');
  });

  BookOfflineManager buildCachedManager(
    CachedBooksSource cached, {
    Future<List<int>> Function(String path)? fetch,
  }) =>
      BookOfflineManager(
        cached,
        BooksAssetCache(
          fetch ?? (path) async => <int>[1, 2],
          cacheDirectory: () async => temp,
        ),
        cacheDirectory: () async => temp,
      );

  test('offlineCoverage：整书完整落盘时为 complete', () async {
    final inner = _FakeSource();
    final cached = CachedBooksSource(
      inner,
      cacheDirectory: () async => temp,
      memoryLimit: 1,
      diskLimitChapters: 12,
    );
    final manager = buildCachedManager(cached);
    await manager.prepare(_book('b1', 3));

    final coverage = await manager.offlineCoverage('b1');
    expect(coverage.marked, isTrue);
    expect(coverage.cachedChapters, <int>[1, 2, 3]);
    expect(coverage.totalChapters, 3);
    expect(coverage.complete, isTrue);
    expect(coverage.partial, isFalse);
  });

  test('offlineCoverage：LRU 淘汰后标记仍在但覆盖不完整', () async {
    final cached = CachedBooksSource(
      _FakeSource(),
      cacheDirectory: () async => temp,
      memoryLimit: 1,
      diskLimitChapters: 2,
    );
    final manager = buildCachedManager(cached);
    await manager.prepare(_book('b1', 3));

    final coverage = await manager.offlineCoverage('b1');
    expect(coverage.marked, isTrue);
    expect(coverage.cachedChapters, <int>[2, 3]);
    expect(coverage.totalChapters, 3);
    expect(coverage.complete, isFalse);
    expect(coverage.partial, isTrue);

    final unmarked = await manager.offlineCoverage('b9');
    expect(unmarked.marked, isFalse);
    expect(unmarked.complete, isFalse);
  });

  test('refreshOfflinePack：补回缺失章节与缺失资产并恢复完整标记', () async {
    final inner = _FakeSource();
    final cached = CachedBooksSource(
      inner,
      cacheDirectory: () async => temp,
      memoryLimit: 4,
      diskLimitChapters: 12,
    );
    final manager = buildCachedManager(cached);
    final book = _book('b1', 3);
    await manager.prepare(book);

    // 模拟部分章节 / 资产丢失（容量足够时修复应恢复完整）。
    File(
      '${cacheRoot().path}${Platform.pathSeparator}b1'
      '${Platform.pathSeparator}ch-1.json',
    ).deleteSync();
    expect((await manager.offlineCoverage('b1')).partial, isTrue);

    // 模拟资产丢失：删掉封面文件，修复时应重新下载。
    final cover = File(
      '${cacheRoot().path}${Platform.pathSeparator}assets'
      '${Platform.pathSeparator}books${Platform.pathSeparator}b1'
      '${Platform.pathSeparator}cover-480.webp',
    );
    if (cover.existsSync()) cover.deleteSync();

    final progress = <int>[];
    final result = await manager.refreshOfflinePack(
      'b1',
      book: book,
      onProgress: (done, total) => progress.add(done),
    );
    expect(result.success, isTrue, reason: '${result.error}');
    expect(result.done, 3);
    expect(progress, <int>[1, 2, 3]);
    expect((await manager.offlineCoverage('b1')).complete, isTrue);
    expect(cover.existsSync(), isTrue);
  });

  test('refreshOfflinePack：断网时返回失败结果而不抛异常', () async {
    final inner = _FakeSource();
    final cached = CachedBooksSource(
      inner,
      cacheDirectory: () async => temp,
      memoryLimit: 1,
      diskLimitChapters: 2,
    );
    final manager = buildCachedManager(cached);
    await manager.prepare(_book('b1', 3));
    expect((await manager.offlineCoverage('b1')).partial, isTrue);

    inner.online = false;
    final result = await manager.refreshOfflinePack('b1');
    expect(result.success, isFalse);
    expect(result.error, isNotNull);
    expect((await manager.offlineCoverage('b1')).complete, isFalse);
  });

  test('refreshOfflinePack：旧格式标记（无 assetPaths）仍可修复', () async {
    final cached = CachedBooksSource(
      _FakeSource(),
      cacheDirectory: () async => temp,
      memoryLimit: 1,
      diskLimitChapters: 12,
    );
    final manager = buildCachedManager(cached);
    final book = _book('b1', 3);
    await manager.prepare(book);
    File(
      '${cacheRoot().path}${Platform.pathSeparator}b1'
      '${Platform.pathSeparator}ch-1.json',
    ).deleteSync();

    // 覆写为 W3 旧标记格式。
    final marker = File(
      '${cacheRoot().path}${Platform.pathSeparator}offline'
      '${Platform.pathSeparator}b1.json',
    );
    marker.writeAsStringSync(
      jsonEncode(<String, dynamic>{
        'book': 'b1',
        'chapters': 3,
        'assets': 3,
        'at': DateTime.now().millisecondsSinceEpoch,
      }),
    );
    final legacy = await manager.status('b1');
    expect(legacy.ready, isTrue);
    expect(legacy.chapters, 3);

    final result = await manager.refreshOfflinePack('b1', book: book);
    expect(result.success, isTrue, reason: '${result.error}');
    expect((await manager.offlineCoverage('b1')).complete, isTrue);
  });

  test('offlineCoverage：未实现按书查询的数据源不会抛异常', () async {
    final manager = buildManager(_FakeSource());
    await manager.prepare(_book('b1', 2));

    final coverage = await manager.offlineCoverage('b1');
    expect(coverage.marked, isTrue);
    expect(coverage.cachedChapters, isEmpty);
    expect(coverage.complete, isFalse);
  });

  BookOfflineManager buildExpandedManager(
    CachedBooksSource cached, {
    Future<void> Function(int, int)? configureCapacity,
    Future<void> Function()? releaseOfflineCapacity,
  }) =>
      BookOfflineManager(
        cached,
        BooksAssetCache((path) async => <int>[1, 2], cacheDirectory: () async => temp),
        cacheDirectory: () async => temp,
        configureCapacity: configureCapacity,
        releaseOfflineCapacity: releaseOfflineCapacity,
      );

  test('X3：注入扩容回调后 27 章整书 prepare 成功且覆盖完整', () async {
    final cached = CachedBooksSource(
      _FakeSource(),
      cacheDirectory: () async => temp,
      memoryLimit: 1,
      diskLimitChapters: 2,
      diskLimitBytes: 1024,
    );
    final capacityCalls = <(int, int)>[];
    final manager = buildExpandedManager(
      cached,
      configureCapacity: (chapters, bytes) async {
        capacityCalls.add((chapters, bytes));
        cached.ensureOfflinePackCapacity(chapters: chapters);
      },
    );

    final result = await manager.prepare(_book('b1', 27));
    expect(result.success, isTrue, reason: '${result.error}');
    expect(result.done, 27);
    expect(capacityCalls, <(int, int)>[(27, 27 * 384 * 1024)]);
    final coverage = await manager.offlineCoverage('b1');
    expect(coverage.complete, isTrue);
    expect(coverage.cachedCount, 27);
  });

  test('X3：注入扩容回调后 refreshOfflinePack 续传恢复整书', () async {
    final cached = CachedBooksSource(
      _FakeSource(),
      cacheDirectory: () async => temp,
      memoryLimit: 1,
      diskLimitChapters: 2,
      diskLimitBytes: 1024,
    );
    // 先用未注入回调的 manager 生成（此时 LRU 只留 2 章，标记仍为 3 章）。
    final seed = buildExpandedManager(cached);
    final book = _book('b1', 3);
    expect((await seed.prepare(book)).success, isTrue);
    expect((await seed.offlineCoverage('b1')).partial, isTrue);

    final manager = buildExpandedManager(
      cached,
      configureCapacity: (chapters, bytes) async {
        cached.ensureOfflinePackCapacity(chapters: chapters);
      },
    );
    final result = await manager.refreshOfflinePack('b1', book: book);
    expect(result.success, isTrue, reason: '${result.error}');
    expect((await manager.offlineCoverage('b1')).complete, isTrue);
  });

  test('X3：扩容回调失败时 prepare 明确报容量不足且不下载章节', () async {
    final source = _FakeSource();
    final manager = buildExpandedManager(
      CachedBooksSource(source, cacheDirectory: () async => temp),
      configureCapacity: (_, __) async => throw StateError('no disk'),
    );

    final result = await manager.prepare(_book('b1', 3));
    expect(result.success, isFalse);
    expect(result.error, isA<BooksOfflineCapacityException>());
    final error = result.error! as BooksOfflineCapacityException;
    expect(error.reason, contains('no disk'));
    expect(error.hint, contains('离线专用容量配置失败'));
    expect(source.chapterLoads, 0, reason: '容量失败应在下载前返回');
  });

  test('X3：扩容后容量仍不足时 prepare 快速失败并给出可用章数', () async {
    // 鸭子类型暴露 diskLimitChapters 但扩容回调未真正扩容。
    final source = _FakeSourceWithCapacity(2);
    final manager = BookOfflineManager(
      source,
      BooksAssetCache((path) async => <int>[1], cacheDirectory: () async => temp),
      cacheDirectory: () async => temp,
      configureCapacity: (_, __) async {},
    );

    final result = await manager.prepare(_book('b1', 3));
    expect(result.success, isFalse);
    expect(source.chapterLoads, 0);
    final error = result.error;
    expect(error, isA<BooksOfflineCapacityException>());
    final capacity = error! as BooksOfflineCapacityException;
    expect(capacity.required, 3);
    expect(capacity.available, 2);
    expect(capacity.hint, contains('最多 2 章，本书 3 章'));
  });

  test('集成：CachedBooksSource 已缓存整书后断网，prepare 仍成功（磁盘回退）', () async {
    final inner = _FakeSource();
    final cached = CachedBooksSource(
      inner,
      cacheDirectory: () async => temp,
      memoryLimit: 1,
      diskLimitChapters: 12,
    );
    final manager = BookOfflineManager(
      cached,
      BooksAssetCache((path) async => <int>[1], cacheDirectory: () async => temp),
      cacheDirectory: () async => temp,
    );

    // 先在线预热全部章节并落盘。
    inner.online = true;
    final online = await manager.prepare(_book('b1', 5));
    expect(online.success, isTrue);

    // 断网：清掉标记后重新 prepare，章节走磁盘副本，仍应成功。
    final marker =
        File('${cacheRoot().path}${Platform.pathSeparator}offline'
        '${Platform.pathSeparator}b1.json');
    marker.deleteSync();
    inner.online = false;
    final offline = await manager.prepare(_book('b1', 5));
    expect(offline.success, isTrue, reason: '已缓存章节离线可读，prepare 应成功');
    expect(await manager.status('b1').then((s) => s.ready), isTrue);
  });

  test('Y2 deleteOfflinePack：删除标记与该书封面 / 插画资产并通知容量释放', () async {
    final releases = <int>[];
    final manager = buildManager(
      _FakeSource(),
      releaseOfflineCapacity: () async => releases.add(1),
    );
    expect((await manager.prepare(_book('b1', 3))).success, isTrue);
    final separator = Platform.pathSeparator;
    final marker = File(
      '${cacheRoot().path}${separator}offline${separator}b1.json',
    );
    final cover = File(
      '${cacheRoot().path}${separator}assets${separator}books'
      '${separator}b1${separator}cover.webp',
    );
    expect(marker.existsSync(), isTrue);
    expect(cover.existsSync(), isTrue);

    final deleted = await manager.deleteOfflinePack('b1');
    expect(deleted.success, isTrue, reason: '${deleted.reason}');
    expect(deleted.markerRemoved, isTrue);
    expect(deleted.assetsRemoved, 3, reason: '2 封面 + 1 插画');
    expect(deleted.capacityReleased, isTrue);
    expect(releases, hasLength(1));
    expect(marker.existsSync(), isFalse);
    expect(cover.existsSync(), isFalse);
    expect((await manager.status('b1')).ready, isFalse);
  });

  test('Y2 deleteOfflinePack：releaseCapacity=false 不触发容量回调且可重复删除', () async {
    final releases = <int>[];
    final manager = buildManager(
      _FakeSource(),
      releaseOfflineCapacity: () async => releases.add(1),
    );
    await manager.prepare(_book('b1', 2));

    final first = await manager.deleteOfflinePack('b1', releaseCapacity: false);
    expect(first.success, isTrue);
    expect(first.markerRemoved, isTrue);
    expect(first.capacityReleased, isTrue);
    expect(releases, isEmpty);

    final second = await manager.deleteOfflinePack('b1', releaseCapacity: false);
    expect(second.success, isTrue, reason: '重复删除视为成功');
    expect(second.markerRemoved, isFalse);
    expect(second.assetsRemoved, 0);
    expect(releases, isEmpty);
  });

  test('Y2 deleteOfflinePack：非法 bookId 返回失败原因且不抛异常', () async {
    final manager = buildManager(_FakeSource());
    final result = await manager.deleteOfflinePack('../evil');
    expect(result.success, isFalse);
    expect(result.reason, contains('非法书籍 ID'));
    expect(cacheRoot().existsSync(), isFalse);
  });

  test('Y2 packagedBookIds：列出已打包书籍并忽略非法标记文件', () async {
    final manager = buildManager(_FakeSource());
    await manager.prepare(_book('b2', 2));
    await manager.prepare(_book('b1', 2));
    final dir = Directory(
      '${cacheRoot().path}${Platform.pathSeparator}offline',
    );
    File(
      '${dir.path}${Platform.pathSeparator}BAD.json',
    ).writeAsStringSync('{}');
    File(
      '${dir.path}${Platform.pathSeparator}notes.txt',
    ).writeAsStringSync('{}');

    expect(await manager.packagedBookIds(), <String>['b1', 'b2']);
    await manager.deleteOfflinePack('b1');
    expect(await manager.packagedBookIds(), <String>['b2']);
  });

  test('Y2 releaseOfflineCapacity：回调抛错返回 false 不抛异常，未注入返回 true', () async {
    final throwing = buildManager(
      _FakeSource(),
      releaseOfflineCapacity: () async => throw StateError('disk busy'),
    );
    expect(await throwing.releaseOfflineCapacity(), isFalse);
    final deleted = await throwing.deleteOfflinePack('b1');
    expect(deleted.success, isTrue);
    expect(deleted.capacityReleased, isFalse);

    final plain = buildManager(_FakeSource());
    expect(await plain.releaseOfflineCapacity(), isTrue);
  });

  test('Y2：删除离线包后宿主回调把 CachedBooksSource 容量回落到构造默认值', () async {
    final cached = CachedBooksSource(
      _FakeSource(),
      cacheDirectory: () async => temp,
      memoryLimit: 1,
      diskLimitChapters: 2,
      diskLimitBytes: 1024,
    );
    var releases = 0;
    final manager = buildExpandedManager(
      cached,
      configureCapacity: (chapters, bytes) async {
        cached.ensureOfflinePackCapacity(chapters: chapters);
      },
      releaseOfflineCapacity: () async {
        releases++;
        await cached.restoreDefaultCapacity(deleteOverflow: true);
      },
    );
    expect((await manager.prepare(_book('b1', 27))).success, isTrue);
    expect(cached.diskLimitChapters, 64);

    final deleted = await manager.deleteOfflinePack('b1');
    expect(deleted.success, isTrue);
    expect(releases, 1);
    expect(cached.diskLimitChapters, 2);
    expect(cached.diskLimitBytes, 1024);
    expect((await manager.offlineCoverage('b1')).marked, isFalse);
  });
}
