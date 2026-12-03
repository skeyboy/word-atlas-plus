import 'package:injectable/injectable.dart';
import 'package:word_atlas_core/core.dart';

import '../api/paraphrase_api.dart';
import '../dto/paraphrase_dto.dart';

/// 同义替换数据加载失败。
class ParaphraseLoadException implements Exception {
  const ParaphraseLoadException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 线上同义替换数据源，带内存缓存。
///
/// 线上 JSON 是未授权的私有数据：受 [ContentPolicy.remoteCopyrightedEnabled]
/// 门控，release/AOT/Web 默认返回空列表且**不会**发起请求。
/// [remoteEnabled] 可被测试覆盖；生产走 ContentPolicy 默认值。
@LazySingleton(as: ParaphraseSource)
class RemoteParaphraseSource implements ParaphraseSource {
  RemoteParaphraseSource(this._api);

  final ParaphraseApi _api;

  /// 仅供测试覆盖授权判定；生产走 ContentPolicy 默认值。
  bool Function() remoteEnabled =
      () => ContentPolicy.remoteCopyrightedEnabled;

  List<ParaphraseLevel>? _levels;

  @override
  Future<List<ParaphraseLevel>> load() async {
    if (!remoteEnabled()) return const <ParaphraseLevel>[];
    final cached = _levels;
    if (cached != null) return cached;
    try {
      final raw = await _api.fetch();
      final levels = ParaphraseDto.fromJson(raw as Map<String, dynamic>).toDomain();
      _levels = levels;
      return levels;
    } on Object {
      _levels = null;
      throw const ParaphraseLoadException('同义替换暂时没能打开');
    }
  }

  @override
  void invalidate() => _levels = null;
}
