import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_network/network.dart';

import 'app_providers.dart';

export 'package:word_atlas_network/network.dart'
    show kIllusStyleAtlas, kIllusStyleClassic;

/// classic 插画可用 id 清单：RemoteAtlasSource 进程内一次拉取并缓存；
/// 私有词库（LocalAtlasSource）没有 classic 概念，返回空集合；
/// 清单未就绪/失败时为空，所有插画面回落 atlas。
///
/// 这是「插画风格统一跟随 AppSettings.illus」的唯一读取入口之一：
/// 词卡大图、网格/列表缩略图、查词弹窗、Today/Learn 插画共用。
final classicIllusIdsProvider = FutureProvider<Set<String>>((ref) async {
  final source = ref.watch(atlasSourceProvider);
  return source is RemoteAtlasSource
      ? source.loadClassicIllusIds()
      : const <String>{};
});

/// 按插画风格拼 URL：[style] 取 `AppSettings.illus`（atlas / classic）。
///
/// classic 仅当 id 命中 [classicIllusIdsProvider] 的清单（[classicIds]
/// 为 null 表示未就绪，按 atlas 处理，不能 404）；否则一律回落 atlas。
/// 全仓插画面统一经本函数取 URL，不要各写一遍判断。
String illusImageUrl(
  Set<String>? classicIds,
  String id, {
  bool thumb = false,
  String? style,
}) {
  final useClassic =
      style == kIllusStyleClassic && classicIds != null && classicIds.contains(id);
  return RemoteAtlasSource.imageUrlStatic(
    id,
    thumb: thumb,
    style: useClassic ? kIllusStyleClassic : null,
  );
}
