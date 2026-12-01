import '../di/locator.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_network/network.dart';

part 'app_providers.g.dart';

/// 数据源与学习状态由 injectable/getIt 提供，Riverpod 负责消费与缓存。
/// 私有词库走本地数据源，切换 dataset 设置后自动重建。
@riverpod
AtlasSource atlasSource(Ref ref) {
  final dataset = ref.watch(appSettingsProvider.select((s) => s.dataset));
  return isPrivateDataset(dataset)
      ? appLocator<LocalAtlasSource>()
      : appLocator<AtlasSource>();
}

@riverpod
ProgressStore progressStore(Ref ref) => appLocator<ProgressStore>();

@riverpod
FsrsScheduler fsrsScheduler(Ref ref) => FsrsScheduler(
      desiredRetention: ref.watch(progressStoreProvider).settings.retention,
    );

@riverpod
Stream<Progress> progressStream(Ref ref) async* {
  final store = ref.watch(progressStoreProvider);
  yield store.progress;
}

@riverpod
AppSettings appSettings(Ref ref) => ref.watch(progressStoreProvider).settings;
