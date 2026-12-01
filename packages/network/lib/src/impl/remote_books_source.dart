import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';
import 'package:word_atlas_core/core.dart';

import '../api/books_api.dart';
import '../dto/books_dto.dart';

/// 线上书目数据加载失败。
class BooksLoadException implements Exception {
  const BooksLoadException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 基于公开静态 JSON 的书房数据源，带索引与章节内存缓存。
@LazySingleton(as: BooksSource)
class RemoteBooksSource implements BooksSource {
  RemoteBooksSource(this._api);

  static const String baseUrl = 'https://0xlei.tech/words';

  final BooksApi _api;
  BooksIndex? _index;
  final Map<String, Chapter> _chapters = <String, Chapter>{};

  BooksIndex? get cachedIndex => _index;

  @override
  Future<BooksIndex> loadIndex() async {
    final cached = _index;
    if (cached != null) return cached;
    try {
      final raw = await _api.fetchIndex();
      final index = BooksIndexDto.fromJson(raw as Map<String, dynamic>).toDomain();
      _index = index;
      return index;
    } catch (e) {
      _index = null;
      throw _normalize(e, '书籍数据还没有准备好，请稍后重试。');
    }
  }

  @override
  Future<Chapter> loadChapter(String bookId, int chapter) async {
    final key = '$bookId:$chapter';
    final cached = _chapters[key];
    if (cached != null) return cached;
    try {
      final raw = await _api.fetchChapter(bookId, chapter);
      final value = ChapterDto.fromJson(
        raw as Map<String, dynamic>,
        bookId,
        chapter,
      ).toDomain();
      _chapters[key] = value;
      return value;
    } catch (e) {
      _chapters.remove(key);
      throw _normalize(e, '这一章还在整理中，请稍后再来。');
    }
  }

  Object _normalize(Object e, String fallback) {
    if (e is BooksLoadException || e is FormatException) return e;
    if (e is DioException && e.response?.statusCode == 404) {
      return BooksLoadException(fallback);
    }
    return BooksLoadException(fallback);
  }

  @override
  String coverUrl(String bookId, {bool thumb = false}) =>
      '$baseUrl/books/$bookId/${thumb ? 'cover-480.webp' : 'cover.webp'}';

  @override
  String? audioUrl(String bookId, int chapter, String pid, {bool zh = false}) =>
      '$baseUrl/books/$bookId/${zh ? 'audio-zh' : 'audio'}/$chapter/$pid.mp3';

  /// 后台预取：不阻塞调用方，失败静默（离线时不应影响阅读）。
  @override
  Future<void> prefetch(String bookId, int chapter) {
    unawaited(() async {
      try {
        await loadChapter(bookId, chapter);
      } on Object {
        // 预取失败不影响阅读，等待下次进入时再回源。
      }
    }());
    return Future<void>.value();
  }

  @override
  Future<BooksCacheInfo> cacheInfo() async {
    var bytes = 0;
    for (final chapter in _chapters.values) {
      bytes += utf8.encode(jsonEncode(chapter.toJson())).length;
    }
    return BooksCacheInfo(chapters: _chapters.length, bytes: bytes);
  }

  @override
  Future<void> clearCache() async {
    _index = null;
    _chapters.clear();
  }
}
