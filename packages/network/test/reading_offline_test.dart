import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_network/src/api/reading_api.dart';
import 'package:word_atlas_network/src/impl/reading_asset_cache.dart';
import 'package:word_atlas_network/src/impl/reading_offline_manager.dart';
import 'package:word_atlas_network/src/impl/remote_reading_source.dart';

Map<String, dynamic> detailJson(String id) => <String, dynamic>{
      'id': id,
      'title': 'Title $id',
      'titleZh': '标题 $id',
      'topic': 'topic',
      'cefr': 2,
      'ids': <String>['w1'],
      'paras': <String>['Hello world.'],
      'zh': <String>['你好，世界。'],
      'q': <Map<String, dynamic>>[
        <String, dynamic>{'s': 'It is a test.', 'a': 'T', 'why': 'why'},
      ],
    };

List<int> detailBytes(String id) => utf8.encode(jsonEncode(detailJson(id)));

String idFromPath(String path) =>
    path.split('/').last.replaceFirst(RegExp(r'\.json$'), '');

ReadingDetail detail(String id) => ReadingDetail(
      id: id,
      title: 'Title $id',
      titleZh: '标题 $id',
      topic: 'topic',
      cefr: 2,
      ids: const <String>['w1'],
      paras: const <String>['Hello world.'],
      zh: const <String>['你好，世界。'],
      quizzes: <ReadingQuiz>[
        ReadingQuiz(statement: 'It is a test.', answer: QuizAnswer.t, why: 'why'),
      ],
    );

class _FakeReadingApi implements ReadingApi {
  bool online = true;
  int detailCalls = 0;

  @override
  Future<dynamic> fetchIndex() async => <String, dynamic>{
        'v': 1,
        'items': <dynamic>[],
      };

  @override
  Future<dynamic> fetchDetail(String id) async {
    detailCalls++;
    if (!online) throw StateError('offline');
    return detailJson(id);
  }
}

class _FakeReadingSource implements ReadingSource {
  _FakeReadingSource({this.failIds = const <String>{}});

  final Set<String> failIds;
  int calls = 0;

  @override
  Future<List<ReadingMeta>> loadReadingIndex() async => const <ReadingMeta>[];

  @override
  Future<ReadingDetail> loadReading(String id) async {
    calls++;
    if (failIds.contains(id)) throw StateError('offline');
    return detail(id);
  }
}

void main() {
  late Directory temp;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('reading-offline-test-');
  });

  tearDown(() {
    if (temp.existsSync()) temp.deleteSync(recursive: true);
  });

  ReadingAssetCache buildCache(
    Future<List<int>> Function(String path) fetch,
  ) =>
      ReadingAssetCache(fetch, cacheDirectory: () async => temp);

  File fileFor(String id) => File(
        '${temp.path}${Platform.pathSeparator}reading'
        '${Platform.pathSeparator}$id.json',
      );

  group('ReadingAssetCache', () {
    test('下载后落盘，二次调用命中磁盘不再发请求', () async {
      var requests = 0;
      final cache = buildCache((path) async {
        requests++;
        expect(path, 'reading/a1.json');
        return detailBytes('a1');
      });

      final first = await cache.fetchArticle('a1');
      expect(first, isNotNull);
      expect(first!.existsSync(), isTrue);
      expect(fileFor('a1').readAsBytesSync(), detailBytes('a1'));

      final second = await cache.fetchArticle('a1');
      expect(second!.path, first.path);
      expect(requests, 1, reason: '磁盘命中不应再次下载');
    });

    test('下载失败 / 空响应返回 null，不留半截文件', () async {
      final failing = buildCache((path) async => throw StateError('offline'));
      expect(await failing.fetchArticle('b1'), isNull);
      expect(fileFor('b1').existsSync(), isFalse);

      final empty = buildCache((path) async => const <int>[]);
      expect(await empty.fetchArticle('b2'), isNull);
      expect(fileFor('b2').existsSync(), isFalse);
    });

    test('非法 id 直接拒绝（含 .. 与目录穿越）', () async {
      var requests = 0;
      final cache = buildCache((path) async {
        requests++;
        return <int>[1];
      });

      for (final id in <String>['', '../evil', 'a/b', 'Bad', 'a.b', '..']) {
        expect(await cache.fetchArticle(id), isNull, reason: 'id=$id');
        expect(await cache.exists(id), isFalse, reason: 'id=$id');
      }
      expect(requests, 0, reason: '非法 id 不应发起任何请求');
      expect(await cache.cachedIds(), isEmpty);
    });

    test('同 id 并发下载去重', () async {
      var requests = 0;
      final cache = buildCache((path) async {
        requests++;
        await Future<void>.delayed(const Duration(milliseconds: 10));
        return detailBytes('c1');
      });

      final results = await Future.wait([
        cache.fetchArticle('c1'),
        cache.fetchArticle('c1'),
        cache.fetchArticle('c1'),
      ]);
      expect(requests, 1, reason: '并发下载应去重');
      expect(results.whereType<File>().length, 3);
    });

    test('cachedIds / bytesOf / stats / delete / clear', () async {
      final cache = buildCache((path) async => detailBytes(idFromPath(path)));
      await cache.fetchArticle('d1');
      await cache.fetchArticle('d2');

      expect(await cache.cachedIds(), <String>['d1', 'd2']);
      expect(await cache.bytesOf('d1'), detailBytes('d1').length);
      final stats = await cache.stats();
      expect(stats.count, 2);
      expect(stats.bytes, detailBytes('d1').length + detailBytes('d2').length);

      expect(await cache.delete('d1'), isTrue);
      expect(await cache.delete('d1'), isFalse);
      expect(await cache.exists('d1'), isFalse);
      await cache.clear();
      expect((await cache.stats()).count, 0);
      expect(await cache.cachedIds(), isEmpty);
    });
  });

  group('ReadingOfflineManager', () {
    ReadingOfflineManager buildManager(
      ReadingSource source, {
      Future<List<int>> Function(String path)? fetch,
    }) =>
        ReadingOfflineManager(
          buildCache(fetch ?? (path) async => detailBytes(idFromPath(path))),
          source,
        );

    test('ensureOfflinePack 批量落盘并回报进度与字节数', () async {
      final source = _FakeReadingSource();
      final manager = buildManager(source);
      final progress = <(int, int)>[];

      final result = await manager.ensureOfflinePack(
        <String>['a1', 'a2'],
        onProgress: (done, total) => progress.add((done, total)),
      );

      expect(result.success, isTrue);
      expect(result.succeeded, <String>['a1', 'a2']);
      expect(result.failed, isEmpty);
      expect(result.bytes, detailBytes('a1').length + detailBytes('a2').length);
      expect(progress, <(int, int)>[(1, 2), (2, 2)]);
      expect(source.calls, 2);
    });

    test('已缓存文章跳过在线请求，coverage / isCached / deletePack / clearAll 生效',
        () async {
      final source = _FakeReadingSource();
      final manager = buildManager(source);
      await manager.ensureOfflinePack(<String>['p1']);
      final callsAfterFirst = source.calls;

      final again = await manager.ensureOfflinePack(<String>['p1']);
      expect(again.succeeded, <String>['p1']);
      expect(source.calls, callsAfterFirst, reason: '磁盘命中不应再次在线拉取');

      final coverage = await manager.coverage(<String>['p1', 'p2']);
      expect(coverage.cached, 1);
      expect(coverage.total, 2);
      expect(coverage.bytes, detailBytes('p1').length);
      expect(coverage.complete, isFalse);
      expect(await manager.isCached('p1'), isTrue);
      expect(await manager.cachedIds(), <String>['p1']);

      expect(await manager.deletePack('p1'), isTrue);
      expect(await manager.isCached('p1'), isFalse);
      await manager.ensureOfflinePack(<String>['p2']);
      await manager.clearAll();
      expect(await manager.cachedIds(), isEmpty);
    });

    test('单篇失败按 id 汇总，不中断其它文章且不整体抛出', () async {
      final source = _FakeReadingSource(failIds: <String>{'s1'});
      final manager = buildManager(
        source,
        fetch: (path) async {
          if (path == 'reading/s3.json') throw StateError('offline');
          return detailBytes(idFromPath(path));
        },
      );
      final progress = <int>[];

      final result = await manager.ensureOfflinePack(
        <String>['s0', 's1', 's2', 's3', '../bad'],
        onProgress: (done, total) => progress.add(done),
      );

      expect(result.success, isFalse);
      expect(result.succeeded, <String>['s0', 's2']);
      expect(result.failed, <String>['s1', 's3', '../bad']);
      expect(result.errors.keys.toSet(), result.failed.toSet());
      expect(result.bytes, detailBytes('s0').length + detailBytes('s2').length);
      expect(progress, <int>[1, 2, 3, 4, 5]);
      expect(await manager.cachedIds(), <String>['s0', 's2']);
    });

    test('ensureOfflineArticle：未缓存篇目落盘成功，已缓存篇目跳过在线请求',
        () async {
      final source = _FakeReadingSource();
      final manager = buildManager(source);

      expect(await manager.ensureOfflineArticle('u1'), isNull);
      expect(fileFor('u1').existsSync(), isTrue);
      expect(source.calls, 1);

      expect(await manager.ensureOfflineArticle('u1'), isNull);
      expect(source.calls, 1, reason: '磁盘命中不应再次在线拉取');
    });

    test('ensureOfflineArticle：失败返回原因不抛出，重试可成功', () async {
      final source = _FakeReadingSource(failIds: <String>{'u2'});
      final manager = buildManager(source);

      final error = await manager.ensureOfflineArticle('u2');
      expect(error, isNotNull);
      expect(error, isNotEmpty);
      expect(fileFor('u2').existsSync(), isFalse);

      // 网络恢复后对同一篇重试：成功，不被历史失败阻断。
      source.failIds.clear();
      expect(await manager.ensureOfflineArticle('u2'), isNull);
      expect(fileFor('u2').existsSync(), isTrue);
      expect(source.calls, 2, reason: '失败篇目恰好被重试一次');
    });
  });

  group('RemoteReadingSource 离线回退', () {
    test('在线成功时保持内存缓存语义', () async {
      final api = _FakeReadingApi();
      final source = RemoteReadingSource(api);

      final first = await source.loadReading('r1');
      final second = await source.loadReading('r1');
      expect(first.id, 'r1');
      expect(identical(first, second), isTrue);
      expect(api.detailCalls, 1);

      source.invalidate('r1');
      await source.loadReading('r1');
      expect(api.detailCalls, 2);
    });

    test('在线失败时命中本地 JSON 返回详情，invalidate 后仍可回退', () async {
      final api = _FakeReadingApi();
      final cache = buildCache((path) async => detailBytes(idFromPath(path)));
      await cache.fetchArticle('r2');
      final source = RemoteReadingSource(api, cache);

      api.online = false;
      final first = await source.loadReading('r2');
      expect(first.titleZh, '标题 r2');
      expect(api.detailCalls, 1);

      source.invalidate('r2');
      final second = await source.loadReading('r2');
      expect(second.id, 'r2');
      expect(api.detailCalls, 2);
    });

    test('未注入缓存或本地 JSON 损坏时仍抛 ReadingLoadException', () async {
      final api = _FakeReadingApi()..online = false;
      final noCache = RemoteReadingSource(api);
      await expectLater(
        noCache.loadReading('r3'),
        throwsA(isA<ReadingLoadException>()),
      );

      final cache = buildCache((path) async => utf8.encode('not json'));
      await cache.fetchArticle('r4');
      final broken = RemoteReadingSource(api, cache);
      await expectLater(
        broken.loadReading('r4'),
        throwsA(isA<ReadingLoadException>()),
      );
    });
  });
}
