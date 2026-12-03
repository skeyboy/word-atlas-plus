import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_network/network.dart';
import 'package:word_atlas_storage/storage.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';
import 'package:word_atlas_feature_me/feature_me.dart';

import 'package:word_atlas_desktop/src/backup_file_picker.dart';
import 'package:word_atlas_desktop/src/di.dart';

/// DI 冒烟测试（desktop）：验证 configureDependencies() 后所有跨包依赖可解析，
/// 与 mobile 的 di_smoke_test 同等覆盖（注册存在 + 类型断言 + URL 构造 + 幂等）。
/// 回归此前的阻断缺陷——@InjectableInit() 不扫描依赖包导致 appLocator 为空。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // configureDependencies 内部 registerLazySingleton 用 isRegistered 防重复；
    // getIt 是全局单例，跨测试需 reset，避免第二次 setUp 跳过注册。
    await appLocator.reset();
  });

  test('configureDependencies 后所有关键依赖可解析', () async {
    await configureDependencies();

    // 全部注册存在
    expect(appLocator.isRegistered<ProgressStore>(), isTrue);
    expect(appLocator.isRegistered<LocalProgressStore>(), isTrue);
    expect(appLocator.isRegistered<BooksStore>(), isTrue);
    expect(appLocator.isRegistered<Dio>(), isTrue);
    expect(appLocator.isRegistered<AtlasApi>(), isTrue);
    expect(appLocator.isRegistered<BooksApi>(), isTrue);
    expect(appLocator.isRegistered<ReadingApi>(), isTrue);
    expect(appLocator.isRegistered<AtlasSource>(), isTrue);
    expect(appLocator.isRegistered<LocalAtlasSource>(), isTrue);
    expect(appLocator.isRegistered<BooksSource>(), isTrue);
    expect(appLocator.isRegistered<ReadingSource>(), isTrue);
    expect(appLocator.isRegistered<BooksAssetCache>(), isTrue);
    expect(appLocator.isRegistered<BookOfflineManager>(), isTrue);
    // 备份文件选择器必须由宿主注册真实实现，而不是 feature_me 的 Noop。
    expect(appLocator.isRegistered<BackupFilePicker>(), isTrue);
    expect(appLocator<BackupFilePicker>(), isA<DesktopFilePicker>());
  });

  test('解析出的实例类型正确且核心端口可用', () async {
    await configureDependencies();

    expect(appLocator<ProgressStore>(), isA<LocalProgressStore>());
    expect(
      appLocator<ProgressStore>(),
      same(appLocator<LocalProgressStore>()),
    );
    expect(appLocator<AtlasSource>(), isA<RemoteAtlasSource>());
    expect(appLocator<BooksSource>(), isA<CachedBooksSource>());
    expect(appLocator<ReadingSource>(), isA<RemoteReadingSource>());
    expect(appLocator<BooksStore>(), isA<BooksStore>());

    // 端口方法可调用（URL 构造不依赖网络）
    expect(appLocator<AtlasSource>().imageUrl('w1'), contains('w1'));
    expect(
      appLocator<BooksSource>().coverUrl('b1', thumb: true),
      contains('cover-480'),
    );
  });

  test('Dio 基础配置与 API 客户端绑定一致', () async {
    await configureDependencies();

    final dio = appLocator<Dio>();
    expect(dio.options.baseUrl, 'https://0xlei.tech/words/');
    expect(dio.options.connectTimeout, const Duration(seconds: 15));
    expect(dio.options.receiveTimeout, const Duration(seconds: 20));
  });

  test('真实初始化链路与二次调用幂等', () async {
    await configureDependencies();

    // 真实初始化链路（SharedPreferences mock）
    await appLocator<LocalProgressStore>().initialize();
    expect(appLocator<BooksStore>().books, isNotNull);

    // 二次调用幂等：不抛异常、不重复注册
    await configureDependencies();
    expect(appLocator.isRegistered<ProgressStore>(), isTrue);
    expect(appLocator<Dio>(), same(appLocator<Dio>()));
  });
}
