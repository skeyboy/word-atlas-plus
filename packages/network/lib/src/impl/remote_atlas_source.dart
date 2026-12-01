import 'package:injectable/injectable.dart';
import 'package:word_atlas_core/core.dart';

import '../api/atlas_api.dart';
import '../dto/index_dto.dart';

/// 基于公开静态 JSON API 的词库数据源，带索引与分块缓存。
@LazySingleton(as: AtlasSource)
class RemoteAtlasSource implements AtlasSource {
  RemoteAtlasSource(this._api);

  static const String baseUrl = 'https://0xlei.tech/words';

  final AtlasApi _api;
  AtlasIndexDto? _index;
  final Map<int, List<WordEntry>> _chunks = <int, List<WordEntry>>{};

  AtlasIndexDto? get cachedIndex => _index;

  @override
  Future<AtlasInfo> loadIndex() async {
    final dto = _index ??= await _api.fetchIndex();
    return AtlasInfo(
      id: dto.id,
      name: dto.name,
      count: dto.count,
      examples: dto.examples,
      illustrated: dto.illustrated,
      voiced: dto.voiced,
      chunk: dto.chunk,
      topics: dto.topics,
      cefr: dto.cefr,
    );
  }

  /// 加载整份紧凑索引（含词条引用与顺序）。
  Future<List<WordRef>> loadWordRefs() async {
    final dto = _index ??= await _api.fetchIndex();
    return [
      for (var i = 0; i < dto.words.length; i++)
        WordRef.fromList(dto.words[i], i),
    ];
  }

  @override
  Future<List<WordEntry>> loadChunk(int chunkIndex) async {
    final cached = _chunks[chunkIndex];
    if (cached != null) return cached;
    final list = await _api.fetchEntries(chunkIndex);
    _chunks[chunkIndex] = list;
    return list;
  }

  static String imageUrlStatic(String id, {bool thumb = false}) =>
      '$baseUrl/atlas/${thumb ? 'thumb' : 'img'}/$id.webp';

  @override
  String imageUrl(String id, {bool thumb = false}) => imageUrlStatic(id, thumb: thumb);

  @override
  String? audioUrl(String id, String kind, int mediaFlags) {
    final bit = switch (kind) {
      'uk' => MediaFlag.uk,
      'us' => MediaFlag.us,
      'ex' => MediaFlag.ex,
      'ex2' => MediaFlag.ex2,
      _ => 0,
    };
    if (bit == 0 || !MediaFlag.has(mediaFlags, bit)) return null;
    return '$baseUrl/atlas/audio/$kind/$id.mp3';
  }
}
