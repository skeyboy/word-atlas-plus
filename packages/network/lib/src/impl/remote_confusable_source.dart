import 'package:injectable/injectable.dart';
import 'package:word_atlas_core/core.dart';

import '../api/confusables_api.dart';
import '../dto/confusables_dto.dart';

/// 易混词数据加载失败。
class ConfusableLoadException implements Exception {
  const ConfusableLoadException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 线上易混词数据源，带内存缓存。
///
/// 线上 JSON 是未授权的私有数据：受 [ContentPolicy.remoteCopyrightedEnabled]
/// 门控，release/AOT/Web 默认返回空列表且**不会**发起请求。
/// [remoteEnabled] 可被测试覆盖；生产走 ContentPolicy 默认值。
@LazySingleton(as: ConfusableSource)
class RemoteConfusableSource implements ConfusableSource {
  RemoteConfusableSource(this._api);

  final ConfusablesApi _api;

  /// 仅供测试覆盖授权判定；生产走 ContentPolicy 默认值。
  bool Function() remoteEnabled =
      () => ContentPolicy.remoteCopyrightedEnabled;

  List<ConfusableGroup>? _groups;

  @override
  Future<List<ConfusableGroup>> load() async {
    if (!remoteEnabled()) return const <ConfusableGroup>[];
    final cached = _groups;
    if (cached != null) return cached;
    try {
      final raw = await _api.fetch();
      final groups = ConfusablesDto.fromJson(raw as Map<String, dynamic>).toDomain();
      _groups = groups;
      return groups;
    } on Object {
      _groups = null;
      throw const ConfusableLoadException('易混词暂时没能打开');
    }
  }

  @override
  void invalidate() => _groups = null;
}
