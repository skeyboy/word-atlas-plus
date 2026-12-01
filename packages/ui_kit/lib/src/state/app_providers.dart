import '../di/locator.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:word_atlas_core/core.dart';

part 'app_providers.g.dart';

/// 数据源与学习状态由 injectable/getIt 提供，Riverpod 负责消费与缓存。
@riverpod
AtlasSource atlasSource(Ref ref) => appLocator<AtlasSource>();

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
