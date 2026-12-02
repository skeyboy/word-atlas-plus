import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_storage/src/books_cache.dart';

Chapter _chapter(String book, int n) => Chapter(
      book: book,
      n: n,
      label: 'Chapter $n',
      labelZh: '第 $n 章',
      paras: const <Paragraph>[],
    );

/// 可切换在线 / 断网的假数据源。
class _FakeSource implements BooksSource {
  _FakeSource({this.online = true});

  bool online;
  int chapterLoads = 0;

  @override
  Future<BooksIndex> loadIndex() async {
    if (!online) throw StateError('offline');
    return const BooksIndex(books: <Book>[]);
  }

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
    temp = Directory.systemTemp.createTempSync('books-cache-test-');
  });

  tearDown(() async {
    // Windows 上刚读写的文件可能被杀软短暂锁定（errno 32），重试删除。
    if (!temp.existsSync()) return;
    for (var i = 0; i < 5; i++) {
      try {
        temp.deleteSync(recursive: true);
        return;
      } on FileSystemException {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
    // 重试后仍被占用则放弃清理（系统临时目录，无副作用）。
  });

  CachedBooksSource build(
    BooksSource inner, {
    int memoryLimit = 4,
    int diskLimitChapters = 12,
    int diskLimitBytes = 3 * 1024 * 1024,
  }) =>
      CachedBooksSource(
        inner,
        cacheDirectory: () async => temp,
        memoryLimit: memoryLimit,
        diskLimitChapters: diskLimitChapters,
        diskLimitBytes: diskLimitBytes,
      );

  File chapterFile(String book, int chapter) {
    final separator = Platform.pathSeparator;
    return File(
      '${temp.path}${separator}books-cache$separator$book'
      '${separator}ch-$chapter.json',
    );
  }

  test('网络成功时写入内存与磁盘，二次加载命中内存', () async {
    final inner = _FakeSource();
    final cache = build(inner);

    final first = await cache.loadChapter('b1', 1);
    expect(first.n, 1);
    expect(cache.lastLoadServedFromCache, isFalse);
    expect(chapterFile('b1', 1).existsSync(), isTrue);

    final second = await cache.loadChapter('b1', 1);
    expect(second.n, 1);
    expect(inner.chapterLoads, 1, reason: '第二次应命中内存');
    expect(cache.lastLoadServedFromCache, isTrue);

    final info = await cache.cacheInfo();
    expect(info.chapters, 1);
    expect(info.bytes, greaterThan(0));
    expect(await cache.cachedChapterCount(), 1);
  });

  test('断网时命中磁盘缓存可继续阅读', () async {
    final online = _FakeSource();
    await build(online).loadChapter('b1', 2);

    final offline = _FakeSource(online: false);
    final cache = build(offline);
    final chapter = await cache.loadChapter('b1', 2);

    expect(chapter.n, 2);
    expect(cache.lastLoadServedFromCache, isTrue);
    expect(offline.chapterLoads, 0, reason: '磁盘命中不应再请求网络');
  });

  test('断网且无缓存时抛出原始异常', () async {
    final cache = build(_FakeSource(online: false));
    await expectLater(cache.loadChapter('b1', 3), throwsA(isA<StateError>()));
    expect(cache.lastLoadServedFromCache, isFalse);
  });

  test('prefetch 落磁盘但不占内存', () async {
    final inner = _FakeSource();
    final cache = build(inner);

    await cache.prefetch('b1', 4);
    expect(chapterFile('b1', 4).existsSync(), isTrue);
    expect(await cache.cachedChapterCount(), 1);

    // 内存未写：再次 loadChapter 仍需走磁盘，inner 不会被调用。
    final loaded = await cache.loadChapter('b1', 4);
    expect(loaded.n, 4);
    expect(inner.chapterLoads, 1);
    expect(cache.lastLoadServedFromCache, isTrue);
  });

  test('prefetch 失败不抛异常', () async {
    final cache = build(_FakeSource(online: false));
    await expectLater(cache.prefetch('b1', 5), completes);
    expect(await cache.cachedChapterCount(), 0);
  });

  test('超过章数上限时按最近最少使用淘汰', () async {
    final cache = build(_FakeSource(), diskLimitChapters: 2);

    await cache.prefetch('b1', 1);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await cache.prefetch('b1', 2);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await cache.prefetch('b1', 3);

    expect(await cache.cachedChapterCount(), 2);
    expect(chapterFile('b1', 1).existsSync(), isFalse, reason: '最久未用的第 1 章应被淘汰');
    expect(chapterFile('b1', 2).existsSync(), isTrue);
    expect(chapterFile('b1', 3).existsSync(), isTrue);
  });

  test('命中磁盘会刷新 lastUsed，淘汰更旧的章节', () async {
    final cache = build(_FakeSource(), diskLimitChapters: 2);
    await cache.prefetch('b1', 1);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await cache.prefetch('b1', 2);
    await Future<void>.delayed(const Duration(milliseconds: 5));

    // 重新访问第 1 章（走磁盘），刷新其 lastUsed。
    await cache.loadChapter('b1', 1);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await cache.prefetch('b1', 3);

    expect(chapterFile('b1', 2).existsSync(), isFalse, reason: '第 2 章最久未用应被淘汰');
    expect(chapterFile('b1', 1).existsSync(), isTrue);
    expect(chapterFile('b1', 3).existsSync(), isTrue);
  });

  test('磁盘 JSON 损坏时删除并回源', () async {
    final online = _FakeSource();
    final seed = build(online);
    await seed.loadChapter('b1', 6);
    final file = chapterFile('b1', 6);
    file.writeAsStringSync('{not valid json');

    final fresh = build(_FakeSource());
    final chapter = await fresh.loadChapter('b1', 6);
    expect(chapter.n, 6);
    expect(fresh.lastLoadServedFromCache, isFalse);
    expect(file.existsSync(), isTrue, reason: '回源成功后应重新写入缓存');
    expect(jsonDecode(file.readAsStringSync()), isA<Map<String, dynamic>>());
  });

  test('损坏 JSON 且断网时抛出回源异常并清理文件', () async {
    await build(_FakeSource()).loadChapter('b1', 7);
    final file = chapterFile('b1', 7);
    file.writeAsStringSync('[]');

    final cache = build(_FakeSource(online: false));
    await expectLater(cache.loadChapter('b1', 7), throwsA(isA<StateError>()));
    expect(file.existsSync(), isFalse);
  });

  test('cachedChapterKeysFor：淘汰后的章节不再出现在按书查询结果中', () async {
    final cache = build(_FakeSource(), diskLimitChapters: 2);
    await cache.prefetch('b1', 1);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await cache.prefetch('b1', 2);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await cache.prefetch('b1', 3);

    expect(await cache.cachedChapterKeysFor('b1'), <int>[2, 3]);
    expect(chapterFile('b1', 1).existsSync(), isFalse);
  });

  test('cachedChapterKeysFor：外部删除文件后从索引剔除并按书隔离', () async {
    final cache = build(_FakeSource());
    await cache.prefetch('b1', 1);
    await cache.prefetch('b1', 2);
    await cache.prefetch('b2', 9);

    expect(await cache.cachedChapterKeysFor('b1'), <int>[1, 2]);
    expect(await cache.cachedChapterKeysFor('b2'), <int>[9]);
    expect(await cache.cachedChapterKeysFor('b3'), isEmpty);

    chapterFile('b1', 1).deleteSync();
    expect(await cache.cachedChapterKeysFor('b1'), <int>[2]);
    expect(await cache.cacheInfo().then((i) => i.chapters), 2, reason: 'b1 剩 1 章 + b2 1 章');

    // 剔除已落盘到 index.json，新实例查询同样一致。
    final fresh = build(_FakeSource());
    expect(await fresh.cachedChapterKeysFor('b1'), <int>[2]);
    expect(await fresh.cachedChapterKeysFor('b2'), <int>[9]);
  });

  test('clearCache 清空内存与磁盘', () async {
    final cache = build(_FakeSource());
    await cache.loadChapter('b1', 1);
    await cache.prefetch('b1', 2);
    expect(await cache.cachedChapterCount(), 2);

    await cache.clearCache();
    expect(await cache.cachedChapterCount(), 0);
    expect(chapterFile('b1', 1).existsSync(), isFalse);
    expect(cache.lastLoadServedFromCache, isFalse);
  });

  test('ensureOfflinePackCapacity：默认容量保持 12/3MiB，扩容后只增不减且幂等', () {
    final cache = build(_FakeSource());
    expect(cache.diskLimitChapters, 12);
    expect(cache.diskLimitBytes, 3 * 1024 * 1024);

    expect(cache.ensureOfflinePackCapacity(chapters: 27), isTrue);
    expect(
      cache.diskLimitChapters,
      CachedBooksSource.offlinePackDiskLimitChapters,
    );
    expect(cache.diskLimitBytes, CachedBooksSource.offlinePackDiskLimitBytes);

    // 已扩容时重复调用不再上调；传入更小章节数也不会缩容。
    expect(cache.ensureOfflinePackCapacity(chapters: 27), isFalse);
    expect(cache.ensureOfflinePackCapacity(chapters: 1), isFalse);
    expect(cache.diskLimitChapters, 64);
    expect(cache.diskLimitBytes, 24 * 1024 * 1024);

    // 章节数超过基线时继续放大，字节上限同比放大。
    final large = build(_FakeSource(), diskLimitChapters: 2, diskLimitBytes: 1024);
    expect(large.ensureOfflinePackCapacity(chapters: 100), isTrue);
    expect(large.diskLimitChapters, 100);
    expect(large.diskLimitBytes, greaterThan(24 * 1024 * 1024));
  });

  test('ensureOfflinePackCapacity：小容量下 27 章整书可全部落盘', () async {
    final cache = build(_FakeSource(), diskLimitChapters: 2, diskLimitBytes: 1024);
    for (var n = 1; n <= 27; n++) {
      await cache.prefetch('little-prince', n);
    }
    expect(
      await cache.cachedChapterKeysFor('little-prince'),
      hasLength(2),
      reason: '默认小容量只能留下 2 章',
    );

    expect(cache.ensureOfflinePackCapacity(chapters: 27), isTrue);
    for (var n = 1; n <= 27; n++) {
      await cache.prefetch('little-prince', n);
    }
    expect(
      await cache.cachedChapterKeysFor('little-prince'),
      List<int>.generate(27, (i) => i + 1),
      reason: '扩容后整书 27 章应全部可达',
    );
    for (var n = 1; n <= 27; n++) {
      expect(chapterFile('little-prince', n).existsSync(), isTrue);
    }
  });

  test('ensureOfflinePackCapacity：非法章数不改变容量', () {
    final cache = build(_FakeSource(), diskLimitChapters: 2, diskLimitBytes: 1024);
    expect(cache.ensureOfflinePackCapacity(chapters: 0), isFalse);
    expect(cache.ensureOfflinePackCapacity(chapters: -3), isFalse);
    expect(cache.diskLimitChapters, 2);
    expect(cache.diskLimitBytes, 1024);
  });

  test('restoreDefaultCapacity：回落到构造时的自定义默认值且幂等', () async {
    final cache = build(
      _FakeSource(),
      diskLimitChapters: 5,
      diskLimitBytes: 2048,
    );
    expect(cache.ensureOfflinePackCapacity(chapters: 27), isTrue);
    expect(cache.diskLimitChapters, 64);
    expect(cache.diskLimitBytes, CachedBooksSource.offlinePackDiskLimitBytes);

    expect(await cache.restoreDefaultCapacity(), isTrue);
    expect(cache.diskLimitChapters, 5);
    expect(cache.diskLimitBytes, 2048);
    expect(await cache.restoreDefaultCapacity(), isFalse);
  });

  test('restoreDefaultCapacity：deleteOverflow=false 只收紧上限，下次写入才自然淘汰', () async {
    final cache = build(_FakeSource(), diskLimitChapters: 2);
    cache.ensureOfflinePackCapacity(chapters: 5);
    for (var n = 1; n <= 5; n++) {
      await cache.prefetch('b1', n);
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(await cache.cachedChapterCount(), 5);

    expect(await cache.restoreDefaultCapacity(), isTrue);
    expect(cache.diskLimitChapters, 2);
    expect(cache.diskLimitBytes, 3 * 1024 * 1024);
    expect(await cache.cachedChapterCount(), 5, reason: '不主动删除在盘章节');

    // 下一次写入触发 _prune，自然淘汰到新上限。
    await cache.prefetch('b1', 6);
    expect(await cache.cachedChapterKeysFor('b1'), <int>[5, 6]);
    expect(chapterFile('b1', 1).existsSync(), isFalse);
  });

  test('restoreDefaultCapacity：deleteOverflow=true 立即清理超限章节并刷新索引', () async {
    final cache = build(_FakeSource(), diskLimitChapters: 2);
    cache.ensureOfflinePackCapacity(chapters: 5);
    for (var n = 1; n <= 5; n++) {
      await cache.prefetch('b1', n);
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(await cache.cachedChapterCount(), 5);

    expect(await cache.restoreDefaultCapacity(deleteOverflow: true), isTrue);
    expect(cache.diskLimitChapters, 2);
    expect(await cache.cachedChapterCount(), 2);
    expect(await cache.cachedChapterKeysFor('b1'), <int>[4, 5]);
    for (final n in <int>[1, 2, 3]) {
      expect(chapterFile('b1', n).existsSync(), isFalse);
    }
    expect(chapterFile('b1', 4).existsSync(), isTrue);
    expect(chapterFile('b1', 5).existsSync(), isTrue);

    // 新实例读索引也应只有 2 章（索引已刷新）。
    final fresh = build(_FakeSource());
    expect(await fresh.cachedChapterKeysFor('b1'), <int>[4, 5]);
  });

  test('restoreDefaultCapacity：未扩容时调用不删除在盘章节', () async {
    final cache = build(_FakeSource(), diskLimitChapters: 2);
    await cache.prefetch('b1', 1);
    await cache.prefetch('b1', 2);
    expect(await cache.restoreDefaultCapacity(deleteOverflow: true), isFalse);
    expect(await cache.cachedChapterCount(), 2);
  });
}
