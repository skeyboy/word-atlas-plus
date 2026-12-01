import 'dart:io';

import 'package:test/test.dart';
import 'package:word_atlas_network/src/impl/books_asset_cache.dart';

void main() {
  late Directory temp;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('books-asset-cache-test-');
  });

  tearDown(() {
    if (temp.existsSync()) temp.deleteSync(recursive: true);
  });

  BooksAssetCache build(
    Future<List<int>> Function(String path) fetch,
  ) =>
      BooksAssetCache(fetch, cacheDirectory: () async => temp);

  File fileFor(String path) => File(
        '${temp.path}${Platform.pathSeparator}books-cache'
        '${Platform.pathSeparator}assets'
        '${Platform.pathSeparator}${path.split('/').join(Platform.pathSeparator)}',
      );

  test('下载后落盘，二次调用命中磁盘不再发请求', () async {
    var requests = 0;
    final cache = build((path) async {
      requests++;
      return <int>[1, 2, 3];
    });

    final first = await cache.fetchAsset('books/b1/cover.webp');
    expect(first, isNotNull);
    expect(first!.existsSync(), isTrue);
    expect(fileFor('books/b1/cover.webp').readAsBytesSync(), <int>[1, 2, 3]);

    final second = await cache.fetchAsset('books/b1/cover.webp');
    expect(second!.path, first.path);
    expect(requests, 1, reason: '磁盘命中不应再次下载');
  });

  test('下载失败返回 null，不留下半截文件', () async {
    final cache = build((path) async => throw StateError('offline'));

    final file = await cache.fetchAsset('books/b1/cover-480.webp');
    expect(file, isNull);
    expect(fileFor('books/b1/cover-480.webp').existsSync(), isFalse);
  });

  test('空响应视为失败', () async {
    final cache = build((path) async => const <int>[]);
    expect(await cache.fetchAsset('books/b1/cover.webp'), isNull);
  });

  test('非法路径直接拒绝（含 .. 与非法扩展名）', () async {
    var requests = 0;
    final cache = build((path) async {
      requests++;
      return <int>[1];
    });

    expect(await cache.fetchAsset('books/../etc/passwd.webp'), isNull);
    expect(await cache.fetchAsset('books/b1/shell.sh'), isNull);
    expect(await cache.fetchAsset('/abs/path.webp'), isNull);
    expect(requests, 0, reason: '非法路径不应发起任何请求');
    expect(await cache.exists('books/../x.webp'), isFalse);
  });

  test('coverPath 便捷方法与 cover() 一致', () async {
    final cache = build((path) async => <int>[9]);

    expect(BooksAssetCache.coverPath('b1', thumb: true),
        'books/b1/cover-480.webp');
    expect(BooksAssetCache.coverPath('b1'), 'books/b1/cover.webp');

    final file = await cache.cover('b1', thumb: true);
    expect(file!.existsSync(), isTrue);
    expect(await cache.exists('books/b1/cover-480.webp'), isTrue);
  });

  test('并发同路径去重', () async {
    var requests = 0;
    final cache = build((path) async {
      requests++;
      await Future<void>.delayed(const Duration(milliseconds: 10));
      return <int>[7];
    });

    final results = await Future.wait([
      cache.fetchAsset('books/b1/plate-1.webp'),
      cache.fetchAsset('books/b1/plate-1.webp'),
      cache.fetchAsset('books/b1/plate-1.webp'),
    ]);
    expect(requests, 1, reason: '并发下载应去重');
    expect(results.whereType<File>().length, 3);
  });

  test('stats 统计文件数与字节，clear 清空', () async {
    final cache = build((path) async => <int>[1, 2]);
    await cache.fetchAsset('books/b1/cover.webp');
    await cache.fetchAsset('books/b1/plates/1.webp');

    final stats = await cache.stats();
    expect(stats.count, 2);
    expect(stats.bytes, 4);

    await cache.clear();
    final cleared = await cache.stats();
    expect(cleared.count, 0);
    expect(await cache.exists('books/b1/cover.webp'), isFalse);
  });
}
