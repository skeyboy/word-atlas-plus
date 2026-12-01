import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';
import 'package:word_atlas_core/core.dart';

import '../api/reading_api.dart';
import '../dto/reading_dto.dart';

/// 线上短文数据加载失败。
class ReadingLoadException implements Exception {
  const ReadingLoadException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 基于公开静态 JSON 的短文数据源；索引与详情均带内存缓存，失败时清缓存以便重试。
@LazySingleton(as: ReadingSource)
class RemoteReadingSource implements ReadingSource {
  RemoteReadingSource(this._api);

  final ReadingApi _api;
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
      throw const ReadingLoadException('未找到这篇短文');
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
