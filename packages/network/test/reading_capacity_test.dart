import 'dart:io';

import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_network/network.dart';

class _FakeReadingSource implements ReadingSource {
  @override
  Future<List<ReadingMeta>> loadReadingIndex() async => const <ReadingMeta>[];

  @override
  Future<ReadingDetail> loadReading(String id) async => ReadingDetail(
        id: id,
        title: 'T $id',
        titleZh: '标题 $id',
        topic: 'topic',
        cefr: 2,
        ids: const <String>['w1'],
        paras: const <String>['Hello world.'],
        zh: const <String>['你好，世界。'],
        quizzes: const <ReadingQuiz>[],
      );
}

/// Reading 磁盘缓存容量 / LRU / 离线包扩容测试。
/// 全部使用系统临时目录做真实 IO，不触碰应用目录。
void main() {
  late Directory temp;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('reading-capacity-test-');
  });

  tearDown(() async {
    // Windows 删除偶发竞态（杀软 / 索引服务占用），重试若干次。
    for (var attempt = 0; attempt < 5; attempt++) {
      try {
        if (temp.existsSync()) temp.deleteSync(recursive: true);
        return;
      } on Object {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
  });

  Future<void> tick() => Future<void>.delayed(const Duration(milliseconds: 30));

  ReadingAssetCache buildCache({
    int maxArticles = ReadingAssetCache.defaultMaxArticles,
    int maxBytes = ReadingAssetCache.defaultMaxBytes,
    Map<String, int> sizes = const <String, int>{},
  }) {
    return ReadingAssetCache(
      (path) async {
        final id = path
            .split('/')
            .last
            .replaceFirst(RegExp(r'\.json$'), '');
        return List<int>.filled(sizes[id] ?? 32, 7);
      },
      cacheDirectory: () async => temp,
      maxArticles: maxArticles,
      maxBytes: maxBytes,
    );
  }

  Future<void> put(ReadingAssetCache cache, String id) async {
    final file = await cache.fetchArticle(id);
    expect(file, isNotNull, reason: '文章 $id 应落盘成功');
    await tick();
  }

  group('ReadingAssetCache 容量裁剪', () {
    test('按篇数淘汰：超出 maxArticles 时淘汰最旧文章', () async {
      final cache = buildCache(maxArticles: 2, maxBytes: 1 << 20);
      await put(cache, 'a1');
      await put(cache, 'a2');
      await put(cache, 'a3');

      expect(await cache.cachedIds(), <String>['a2', 'a3']);
      expect(await cache.exists('a1'), isFalse);
    });

    test('按字节淘汰：超出 maxBytes 时淘汰最旧文章', () async {
      final cache = buildCache(
        maxArticles: 10,
        maxBytes: 10,
        sizes: <String, int>{'b1': 4, 'b2': 4, 'b3': 4},
      );
      await put(cache, 'b1');
      await put(cache, 'b2');
      await put(cache, 'b3');

      expect(await cache.cachedIds(), <String>['b2', 'b3']);
      expect((await cache.stats()).bytes, 8);
    });

    test('LRU 命中刷新修改时间，影响后续淘汰顺序', () async {
      final cache = buildCache(maxArticles: 2, maxBytes: 1 << 20);
      await put(cache, 'a1');
      await put(cache, 'a2');
      final hit = await cache.fetchArticle('a1');
      expect(hit, isNotNull);
      await tick();
      await put(cache, 'a3');

      expect(await cache.cachedIds(), <String>['a1', 'a3']);
      expect(await cache.exists('a2'), isFalse);
    });

    test('exists 只查不刷新 LRU 时间', () async {
      final cache = buildCache(maxArticles: 2, maxBytes: 1 << 20);
      await put(cache, 'a1');
      await put(cache, 'a2');
      expect(await cache.exists('a1'), isTrue);
      await tick();
      await put(cache, 'a3');

      expect(await cache.cachedIds(), <String>['a2', 'a3']);
    });

    test('protectId 不被淘汰：即使刚下载的文件时间比旧文件更早', () async {
      final cache = buildCache(maxArticles: 1, maxBytes: 1 << 20);
      await put(cache, 'z9');
      final old = File(
        '${temp.path}${Platform.pathSeparator}reading'
        '${Platform.pathSeparator}z9.json',
      );
      old.setLastModifiedSync(DateTime.now().add(const Duration(days: 1)));
      await tick();
      await put(cache, 'a2');

      expect(await cache.exists('a2'), isTrue);
      expect(await cache.exists('z9'), isFalse, reason: '非保护文件应被淘汰');
      expect(await cache.cachedIds(), <String>['a2']);
    });

    test('单篇自身超过 maxBytes 时保留该篇并淘汰其它文章', () async {
      final cache = buildCache(
        maxArticles: 10,
        maxBytes: 8,
        sizes: <String, int>{'b1': 4, 'b2': 4, 'big': 20},
      );
      await put(cache, 'b1');
      await put(cache, 'b2');
      await put(cache, 'big');

      expect(await cache.exists('big'), isTrue);
      expect(await cache.bytesOf('big'), 20);
      expect(await cache.cachedIds(), <String>['big']);
      final stats = await cache.stats();
      expect(stats.count, 1);
      expect(stats.bytes, 20);
    });

    test('非法 id 不触发任何写入，也不改变容量', () async {
      var requests = 0;
      final cache = ReadingAssetCache(
        (path) async {
          requests++;
          return <int>[1];
        },
        cacheDirectory: () async => temp,
        maxArticles: 2,
        maxBytes: 100,
      );
      final before = cache.capacity;

      for (final id in <String>['', '../evil', 'a/b', 'Bad', 'a.b', '..']) {
        expect(await cache.fetchArticle(id), isNull, reason: 'id=$id');
        expect(await cache.exists(id), isFalse, reason: 'id=$id');
      }
      expect(requests, 0);
      expect(await cache.cachedIds(), isEmpty);
      expect(cache.capacity.maxArticles, before.maxArticles);
      expect(cache.capacity.maxBytes, before.maxBytes);
      expect(
        cache.capacity.toString(),
        contains('maxArticles: 2'),
        reason: 'capacity getter 应暴露当前上限',
      );
    });

    test('统计与磁盘真实文件一致', () async {
      final cache = buildCache(
        maxArticles: 2,
        maxBytes: 1 << 20,
        sizes: <String, int>{'s1': 4, 's2': 6, 's3': 8},
      );
      await put(cache, 's1');
      await put(cache, 's2');
      await put(cache, 's3');

      final stats = await cache.stats();
      final files = Directory(
        '${temp.path}${Platform.pathSeparator}reading',
      ).listSync().whereType<File>().toList();
      expect(stats.count, files.length);
      expect(stats.bytes, files.fold<int>(0, (sum, f) => sum + f.lengthSync()));
      expect(stats.count, 2);
      expect(stats.bytes, 14);
    });

    test('淘汰失败（同名非空目录无法删除）静默跳过，不影响主流程', () async {
      final cache = buildCache(maxArticles: 1, maxBytes: 1 << 20);
      final readingDir = Directory(
        '${temp.path}${Platform.pathSeparator}reading',
      );
      readingDir.createSync(recursive: true);
      final stuck = Directory(
        '${readingDir.path}${Platform.pathSeparator}stuck.json',
      );
      stuck.createSync();
      File('${stuck.path}${Platform.pathSeparator}keep.txt')
          .writeAsStringSync('x');
      await tick();

      expect(await cache.fetchArticle('n1'), isNotNull);
      expect(await cache.exists('n1'), isTrue);
      expect(stuck.existsSync(), isTrue, reason: '删除失败应静默跳过');
      expect(await cache.cachedIds(), <String>['n1']);
    });
  });

  group('ReadingAssetCache 扩容 / 回落', () {
    test('ensureOfflinePackCapacity 只增不减', () async {
      final cache = buildCache(maxArticles: 1, maxBytes: 100);
      expect(
        cache.ensureOfflinePackCapacity(
          articles: 3,
          estimatedBytesPerArticle: 50,
        ),
        isTrue,
      );
      expect(cache.capacity.maxArticles, 3);
      expect(cache.capacity.maxBytes, 150);

      expect(
        cache.ensureOfflinePackCapacity(
          articles: 1,
          estimatedBytesPerArticle: 1,
        ),
        isFalse,
      );
      expect(cache.capacity.maxArticles, 3);
      expect(cache.capacity.maxBytes, 150);
    });

    test('ensureOfflinePackCapacity 幂等', () {
      final cache = buildCache(maxArticles: 2);
      expect(cache.ensureOfflinePackCapacity(articles: 4), isTrue);
      final expanded = cache.capacity;
      expect(cache.ensureOfflinePackCapacity(articles: 4), isFalse);
      expect(
        cache.ensureOfflinePackCapacity(
          articles: 4,
          estimatedBytesPerArticle: ReadingAssetCache
              .defaultEstimatedBytesPerArticle,
        ),
        isFalse,
      );
      expect(cache.capacity.maxArticles, expanded.maxArticles);
      expect(cache.capacity.maxBytes, expanded.maxBytes);
    });

    test('restoreDefaultCapacity 不带 deleteOverflow 只改上限，不删文件', () async {
      final cache = buildCache(maxArticles: 1, maxBytes: 1 << 20);
      cache.ensureOfflinePackCapacity(articles: 3);
      await put(cache, 'r1');
      await put(cache, 'r2');
      await put(cache, 'r3');

      expect(await cache.restoreDefaultCapacity(), isTrue);
      expect(cache.capacity.maxArticles, 1);
      expect(cache.capacity.maxBytes, 1 << 20);
      expect(await cache.cachedIds(), <String>['r1', 'r2', 'r3']);
      expect(await cache.restoreDefaultCapacity(), isFalse);
    });

    test('restoreDefaultCapacity 带 deleteOverflow 立即按新上限裁剪', () async {
      final cache = buildCache(maxArticles: 1, maxBytes: 1 << 20);
      cache.ensureOfflinePackCapacity(articles: 3);
      await put(cache, 'r1');
      await put(cache, 'r2');
      await put(cache, 'r3');

      expect(
        await cache.restoreDefaultCapacity(deleteOverflow: true),
        isTrue,
      );
      expect(cache.capacity.maxArticles, 1);
      expect(await cache.cachedIds(), <String>['r3']);
      expect((await cache.stats()).count, 1);
    });
  });

  group('ReadingOfflineManager 容量集成', () {
    test('ensureOfflinePack 批量下载前扩容，整批文章均保留', () async {
      final cache = buildCache(maxArticles: 1, maxBytes: 1 << 20);
      final manager = ReadingOfflineManager(cache, _FakeReadingSource());

      final result = await manager.ensureOfflinePack(
        <String>['m1', 'm2', 'm3'],
      );

      expect(result.success, isTrue);
      expect(cache.capacity.maxArticles, 3);
      expect(await manager.cachedIds(), <String>['m1', 'm2', 'm3']);
    });

    test('deletePack 只删单篇，不复位容量', () async {
      final cache = buildCache(maxArticles: 1, maxBytes: 1 << 20);
      final manager = ReadingOfflineManager(cache, _FakeReadingSource());
      await manager.ensureOfflinePack(<String>['d1', 'd2']);

      expect(cache.capacity.maxArticles, 2);
      expect(await manager.deletePack('d1'), isTrue);
      expect(cache.capacity.maxArticles, 2);
      expect(await manager.cachedIds(), <String>['d2']);
    });

    test('clearAll 清空后复位到构造默认值', () async {
      final cache = buildCache(maxArticles: 2, maxBytes: 1 << 20);
      final manager = ReadingOfflineManager(cache, _FakeReadingSource());
      await manager.ensureOfflinePack(<String>['c1', 'c2', 'c3', 'c4']);

      expect(cache.capacity.maxArticles, 4);
      await manager.clearAll();

      expect(await manager.cachedIds(), isEmpty);
      expect(cache.capacity.maxArticles, 2);
      expect(cache.capacity.maxBytes, 1 << 20);
    });
  });
}
