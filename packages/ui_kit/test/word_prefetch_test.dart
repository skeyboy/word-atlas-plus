import 'package:cached_network_image/cached_network_image.dart';
import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

WordRef _ref(int order) => WordRef(
      id: 'w$order',
      word: 'word$order',
      zh: '释义$order',
      ipa: '/w$order/',
      cefr: 0,
      topic: 0,
      media: 0,
      order: order,
    );

class _FakeSource implements AtlasSource {
  final List<int> chunkRequests = [];

  @override
  Future<List<WordEntry>> loadChunk(int chunkIndex) async {
    chunkRequests.add(chunkIndex);
    return const [];
  }

  @override
  Future<AtlasInfo> loadIndex() async => throw UnimplementedError();

  @override
  Future<List<WordRef>> loadWordRefs() async => throw UnimplementedError();

  @override
  String imageUrl(String id, {bool thumb = false}) =>
      'https://example.com/$id?thumb=$thumb';

  @override
  String? audioUrl(String id, String kind, int mediaFlags) => null;
}

void main() {
  group('prefetchWordIds', () {
    test('due 超过 4 个时截断为前 4 个', () {
      expect(
        prefetchWordIds(
          due: ['a', 'b', 'c', 'd', 'e', 'f'],
          fresh: [],
        ),
        ['a', 'b', 'c', 'd'],
      );
    });

    test('fresh 超过 6 个时截断为前 6 个', () {
      expect(
        prefetchWordIds(
          due: [],
          fresh: ['1', '2', '3', '4', '5', '6', '7', '8'],
        ),
        ['1', '2', '3', '4', '5', '6'],
      );
    });

    test('due 与 fresh 重叠时去重且保留首次出现位置', () {
      expect(
        prefetchWordIds(due: ['a', 'b'], fresh: ['b', 'c', 'a', 'd']),
        ['a', 'b', 'c', 'd'],
      );
    });

    test('空输入返回空列表', () {
      expect(prefetchWordIds(due: [], fresh: []), isEmpty);
    });

    test('结果顺序为 due 在 fresh 前', () {
      expect(
        prefetchWordIds(due: ['d1', 'd2'], fresh: ['f1', 'f2']),
        ['d1', 'd2', 'f1', 'f2'],
      );
    });
  });

  group('prefetchChunkIndexes', () {
    test('多个 order 落入同一 chunk 时去重', () {
      expect(prefetchChunkIndexes([0, 5, 9, 10, 12], 10), {0, 1});
    });

    test('chunkSize <= 0 时返回空集合', () {
      expect(prefetchChunkIndexes([1, 2, 3], 0), isEmpty);
      expect(prefetchChunkIndexes([1, 2, 3], -5), isEmpty);
    });

    test('单个 order 计算正确', () {
      expect(prefetchChunkIndexes([123], 100), {1});
    });
  });

  group('WordPrefetcher', () {
    test('warm 对同一 chunk 只请求一次 loadChunk', () async {
      final source = _FakeSource();
      final prefetcher = WordPrefetcher(source: source);
      // orders 0-19 → chunkSize 10 → chunk 0 与 1；order 重复出现也应去重。
      await prefetcher.warm(
        refs: [
          for (var i = 0; i < 20; i++) _ref(i % 15),
        ],
        ids: [for (var i = 0; i < 15; i++) 'w$i'],
        chunkSize: 10,
        precacheImages: false,
      );
      expect(source.chunkRequests, [0, 1]);
    });

    test('warm 空 ids 时不发起任何请求', () async {
      final source = _FakeSource();
      final prefetcher = WordPrefetcher(source: source);
      await prefetcher.warm(refs: [_ref(0)], ids: [], chunkSize: 10);
      expect(source.chunkRequests, isEmpty);
    });

    test('loadChunk 抛异常时 warm 静默完成', () async {
      final throwing = _FakeSourceWithFailure();
      final prefetcher = WordPrefetcher(source: throwing);
      await prefetcher.warm(
        refs: [_ref(0)],
        ids: ['w0'],
        chunkSize: 10,
        precacheImages: false,
      );
      expect(throwing.chunkRequests.length, 1);
      // 不抛出即通过。
    });

    test('默认缩略图为 CachedNetworkImageProvider', () {
      final source = _FakeSource();
      final prefetcher = WordPrefetcher(source: source);
      final image = prefetcher.thumbnail('a');
      expect(image, isA<CachedNetworkImageProvider>());
      expect(
        (image as CachedNetworkImageProvider).url,
        'https://example.com/a?thumb=true',
      );
    });

    test('warmThumbnails 空 ids 时不预热（thumbnail 不被调用）', () async {
      final requested = <String>[];
      final prefetcher = WordPrefetcher(
        source: _FakeSource(),
        thumbnail: (id) {
          requested.add(id);
          return CachedNetworkImageProvider('https://example.com/$id');
        },
      );
      await prefetcher.warmThumbnails(null, ids: [], precache: false);
      expect(requested, isEmpty);
    });

    test('warmThumbnails precache=false 时不预热（thumbnail 不被调用）', () async {
      final requested = <String>[];
      final prefetcher = WordPrefetcher(
        source: _FakeSource(),
        thumbnail: (id) {
          requested.add(id);
          return CachedNetworkImageProvider('https://example.com/$id');
        },
      );
      await prefetcher.warmThumbnails(
        null,
        ids: ['a', 'b'],
        precache: false,
      );
      expect(requested, isEmpty);
    });
  });
}

class _FakeSourceWithFailure implements AtlasSource {
  final List<int> chunkRequests = [];

  @override
  Future<List<WordEntry>> loadChunk(int chunkIndex) async {
    chunkRequests.add(chunkIndex);
    throw StateError('network down');
  }

  @override
  Future<AtlasInfo> loadIndex() async => throw UnimplementedError();

  @override
  Future<List<WordRef>> loadWordRefs() async => throw UnimplementedError();

  @override
  String imageUrl(String id, {bool thumb = false}) =>
      'https://example.com/$id?thumb=$thumb';

  @override
  String? audioUrl(String id, String kind, int mediaFlags) => null;
}
