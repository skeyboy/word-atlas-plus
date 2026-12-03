import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_network/network.dart';

import 'app_providers.dart';

export 'package:word_atlas_network/network.dart'
    show kIllusStyleAtlas, kIllusStyleClassic;

/// 当前设置的插画风格（'atlas' | 'classic'），即 [AppSettings.illus]。
final illusStyleProvider = Provider<String>(
  (ref) => ref.watch(appSettingsProvider.select((s) => s.illus)),
);

/// classic 插画可用 id 清单：RemoteAtlasSource 进程内一次拉取并缓存；
/// 私有词库（LocalAtlasSource）没有 classic 概念，返回空集合；
/// 清单未就绪/失败时为空，所有插画面回落 atlas。
final classicIllusIdsProvider = FutureProvider<Set<String>>((ref) async {
  final source = ref.watch(atlasSourceProvider);
  return source is RemoteAtlasSource
      ? source.loadClassicIllusIds()
      : const <String>{};
});

/// 唯一解析入口：id + thumb → 当前插画风格下的真实 URL。
///
/// 全仓插画面（词卡大图、网格/列表缩略图、查词弹窗、morph 起点图、
/// Today 词卡/速览条、Learn 两处插画、缩略图预取）统一 watch 本 provider，
/// 不要各写一遍风格判断。规则：
/// - 私有词库（非 RemoteAtlasSource）：词条自带绝对地址优先，
///   直接透传 `source.imageUrl(...)`，不掺 classic；
/// - classic 仅当 `AppSettings.illus == classic` 且 id 命中可用性清单；
/// - 清单未就绪/失败/未命中一律回落 atlas，不能 404；
/// - 风格切换（写 AppSettings.illus）后随 provider 自动重建，全页面生效。
final illusImageUrlProvider =
    Provider.family<String, ({String id, bool thumb})>((ref, key) {
      final source = ref.watch(atlasSourceProvider);
      if (source is! RemoteAtlasSource) {
        return source.imageUrl(key.id, thumb: key.thumb);
      }
      return illusImageUrl(
        ref.watch(classicIllusIdsProvider).value,
        key.id,
        thumb: key.thumb,
        style: ref.watch(illusStyleProvider),
      );
    });

/// 纯函数版 URL 解析（[illusImageUrlProvider] 的 remote 分支）：
/// [classicIds] 为 null 表示清单未就绪，按 atlas 处理。
String illusImageUrl(
  Set<String>? classicIds,
  String id, {
  bool thumb = false,
  String? style,
}) {
  final useClassic =
      style == kIllusStyleClassic &&
      classicIds != null &&
      classicIds.contains(id);
  return RemoteAtlasSource.imageUrlStatic(
    id,
    thumb: thumb,
    style: useClassic ? kIllusStyleClassic : null,
  );
}
