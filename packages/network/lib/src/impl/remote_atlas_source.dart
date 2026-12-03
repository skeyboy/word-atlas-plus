import 'package:injectable/injectable.dart';
import 'package:word_atlas_core/core.dart';

import '../api/atlas_api.dart';
import '../dto/index_dto.dart';

/// 插画风格取值：atlas 新版（默认）/ classic 经典（服务端第二套插画）。
const String kIllusStyleAtlas = 'atlas';
const String kIllusStyleClassic = 'classic';

/// 基于公开静态 JSON API 的词库数据源，带索引与分块缓存。
@LazySingleton(as: AtlasSource)
class RemoteAtlasSource implements AtlasSource {
  RemoteAtlasSource(this._api);

  static const String baseUrl = 'https://0xlei.tech/words';

  final AtlasApi _api;
  AtlasIndexDto? _index;
  final Map<int, List<WordEntry>> _chunks = <int, List<WordEntry>>{};

  /// classic 插画可用 id 集合（进程内只拉一次）；null 表示尚未加载或
  /// 最近一次加载失败。加载失败不缓存，下次调用会重试。
  Set<String>? _classicIds;

  AtlasIndexDto? get cachedIndex => _index;

  /// 加载 classic 插画的可用 id 清单并缓存（约 73 KB，进程内一次）。
  /// 加载失败返回空集合（不抛、不缓存失败），UI 据此回落 atlas 插画。
  Future<Set<String>> loadClassicIllusIds() async {
    final cached = _classicIds;
    if (cached != null) return cached;
    try {
      final dto = await _api.fetchClassicIds();
      return _classicIds = dto.ids.toSet();
    } catch (_) {
      return const <String>{};
    }
  }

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

  /// 插画 URL：`atlas/{style}/img/{id}.webp`。
  ///
  /// [style] 仅接受 [kIllusStyleClassic]（经 [imageUrlStatic] 的静态构造，
  /// 不含可用性校验）；null 或未知值按 atlas 处理，默认行为不变。
  static String imageUrlStatic(String id, {bool thumb = false, String? style}) =>
      '$baseUrl/atlas/'
      '${style == kIllusStyleClassic ? 'classic/' : ''}'
      '${thumb ? 'thumb' : 'img'}/$id.webp';

  /// classic 风格可用性校验后的插画 URL：id 必须命中
  /// `atlas/classic/index.json` 的 ids（需先 [loadClassicIllusIds] 预热），
  /// 否则返回 null，调用方回落 atlas。
  String? classicImageUrl(String id, {bool thumb = false}) =>
      _classicIds?.contains(id) == true
      ? imageUrlStatic(id, thumb: thumb, style: kIllusStyleClassic)
      : null;

  @override
  String imageUrl(String id, {bool thumb = false}) =>
      imageUrlStatic(id, thumb: thumb);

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
