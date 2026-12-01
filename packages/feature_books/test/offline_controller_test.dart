import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_books/src/offline_controller.dart';
import 'package:word_atlas_network/network.dart';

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
}
