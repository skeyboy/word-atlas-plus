import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';
import 'package:word_atlas_core/core.dart';

import '../api/reading_api.dart';
import '../dto/reading_dto.dart';
import 'reading_asset_cache.dart';

/// 线上短文数据加载失败。
class ReadingLoadException implements Exception {
  const ReadingLoadException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 基于公开静态 JSON 的短文数据源；索引与详情均带内存缓存，失败时清缓存以便重试。
///
/// 可选注入 [ReadingAssetCache]：在线读取详情失败时回退到离线包 JSON，
/// 未注入时行为与旧版本完全一致（现有 DI 无需改动）。
@LazySingleton(as: ReadingSource)
class RemoteReadingSource implements ReadingSource {
  RemoteReadingSource(this._api, [this._cache]);

  final ReadingApi _api;
  final ReadingAssetCache? _cache;
  List<ReadingMeta>? _index;
  final Map<String, ReadingDetail> _details = <String, ReadingDetail>{};

  @override
  Future<List<ReadingMeta>> loadReadingIndex() async {
    final cached = _index;
    if (cached != null) return cached;
    try {
      final raw = await _api.fetchIndex();
      final items = ReadingIndexDto.fromJson(raw as Map<String, dynamic>).toDomain();
      _index = items;
      return items;
    } catch (_) {
      _index = null;
      throw const ReadingLoadException('短文暂时没能打开');
    }
  }

  @override
  Future<ReadingDetail> loadReading(String id) async {
    final cached = _details[id];
    if (cached != null) return cached;
    try {
      final raw = await _api.fetchDetail(id);
      final detail = ReadingDetailDto.fromJson(raw as Map<String, dynamic>).toDomain();
      _details[id] = detail;
      return detail;
    } catch (_) {
      _details.remove(id);
      final offline = await _readFromCache(id);
      if (offline != null) {
        _details[id] = offline;
        return offline;
      }
      throw const ReadingLoadException('未找到这篇短文');
    }
  }

  /// 在线失败时读取离线包 JSON；任何本地异常都视为未命中。
  Future<ReadingDetail?> _readFromCache(String id) async {
    final cache = _cache;
    if (cache == null || !ReadingAssetCache.isValidId(id)) return null;
    try {
      if (!await cache.exists(id)) return null;
      final file = await cache.fetchArticle(id);
      if (file == null) return null;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) return null;
      final detail = ReadingDetailDto.fromJson(decoded).toDomain();
      return detail.id == id ? detail : null;
    } on Object {
      return null;
    }
  }

  /// 清掉指定文章的缓存，供「重试」使用。
  void invalidate(String id) => _details.remove(id);

  static String normalize(Object e) {
    if (e is ReadingLoadException || e is FormatException) return e.toString();
    if (e is DioException && e.response?.statusCode == 404) return '内容加载失败（404）';
    return '加载失败';
  }
}
