import 'package:word_atlas_core/core.dart';

import 'remote_atlas_source.dart';

/// 基于本地私有词库 JSON 的数据源。
///
/// 首次访问时从 [WordbookStore] 读取并缓存解析结果；导入新词库后调用
/// [invalidate] 让下次访问重新读取。词库为空或解析失败时抛 [StateError]。
class LocalAtlasSource implements AtlasSource {
  LocalAtlasSource(this._store);

  /// 与公开词库一致的分块大小。
  static const int chunkSize = 100;

  final WordbookStore _store;

  Future<AtlasWordbook>? _pending;
  AtlasWordbook? _book;

  /// 让缓存失效，下次访问重新读取本地词库。
  Future<void> invalidate() async {
    _pending = null;
    _book = null;
  }

  Future<AtlasWordbook> _load() async {
    final raw = await _store.read();
    final book = raw == null ? null : AtlasWordbook.tryParse(raw);
    if (book == null) throw StateError('本地词库为空');
    _book = book;
    return book;
  }

  Future<AtlasWordbook> _ensure() => _pending ??= _load();

  WordbookWord? _find(String id) {
    final book = _book;
    if (book == null) return null;
    for (final word in book.words) {
      if (word.id == id) return word;
    }
    return null;
  }

  @override
  Future<AtlasInfo> loadIndex() async => (await _ensure()).toInfo(chunk: chunkSize);

  @override
  Future<List<WordRef>> loadWordRefs() async => (await _ensure()).toRefs();

  @override
  Future<List<WordEntry>> loadChunk(int chunkIndex) async =>
      (await _ensure()).chunk(chunkIndex, chunkSize);

  /// 词条自带图片时优先使用，否则回落到公开词库同 id 的静态地址。
  @override
  String imageUrl(String id, {bool thumb = false}) {
    final img = _find(id)?.img;
    if (img != null && img.trim().isNotEmpty) return img;
    return RemoteAtlasSource.imageUrlStatic(id, thumb: thumb);
  }

  /// 本地词库无音频。
  @override
  String? audioUrl(String id, String kind, int mediaFlags) => null;
}
