// 临时 DI 冒烟测试（desktop）：验证 configureDependencies() 后所有跨包依赖可解析。
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_network/network.dart';
import 'package:word_atlas_storage/storage.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'package:word_atlas_desktop/src/di.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await appLocator.reset();
  });

  test('configureDependencies 后所有关键依赖可解析且类型正确', () async {
    await configureDependencies();

    // 全部注册存在
    expect(appLocator.isRegistered<ProgressStore>(), isTrue);
    expect(appLocator.isRegistered<LocalProgressStore>(), isTrue);
    expect(appLocator.isRegistered<BooksStore>(), isTrue);
    expect(appLocator.isRegistered<AtlasSource>(), isTrue);
    expect(appLocator.isRegistered<BooksSource>(), isTrue);
    expect(appLocator.isRegistered<ReadingSource>(), isTrue);

    // 类型正确
    expect(appLocator<ProgressStore>(), same(appLocator<LocalProgressStore>()));
    expect(appLocator<AtlasSource>(), isA<RemoteAtlasSource>());
    expect(appLocator<BooksSource>(), isA<CachedBooksSource>());
    expect(appLocator<ReadingSource>(), isA<RemoteReadingSource>());

    // 真实初始化链路（SharedPreferences mock）
    await appLocator<LocalProgressStore>().initialize();
    expect(appLocator<BooksStore>().books, isNotNull);

    // 二次调用幂等
    await configureDependencies();
  });
}
