import 'package:injectable/injectable.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_network/network.dart';
import 'package:word_atlas_storage/storage.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'di_standalone.config.dart';

/// 独立运行时的依赖装配：本包生成配置 + 手动注册存储实现。
/// storage 包的 @LazySingleton 注解只在其自身的 injectable 配置中生效，
/// 这里必须显式注册，保证 `appLocator<ProgressStore>()` 可用。
@InjectableInit()
Future<void> configureStandalone() async {
  appLocator.init();
  if (!appLocator.isRegistered<ProgressStore>()) {
    final store = LocalProgressStore();
    appLocator.registerLazySingleton<ProgressStore>(() => store);
    appLocator.registerLazySingleton<LocalProgressStore>(() => store);
  }
  // 词库切换消费（ME）：独立运行时也要能读本地词库，否则切 private 会缺注册。
  if (!appLocator.isRegistered<WordbookStore>()) {
    appLocator.registerLazySingleton<WordbookStore>(() => LocalWordbookStore());
  }
  if (!appLocator.isRegistered<LocalAtlasSource>()) {
    appLocator.registerLazySingleton<LocalAtlasSource>(
      () => LocalAtlasSource(appLocator<WordbookStore>()),
    );
  }
  await appLocator<LocalProgressStore>().initialize();
}
