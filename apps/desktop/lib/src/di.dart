import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_network/network.dart';
import 'package:word_atlas_storage/storage.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';
import 'package:word_atlas_feature_me/feature_me.dart';

import 'backup_file_picker.dart';
import 'di.config.dart';

/// 宿主依赖装配：injectable 生成的配置 + 显式注册跨包依赖。
/// network/storage 包的 @LazySingleton/@module 注解只在其各自的
/// injectable 配置中生效，宿主 @InjectableInit() 不会扫描依赖包，
/// 因此这里必须显式注册，保证 `appLocator<ProgressStore>()` 等可用。
/// rootDir 与 mobile 宿主保持一致（生成物经对比为空注册，行为等价）。
@InjectableInit(rootDir: '../..')
Future<void> configureDependencies() async {
  appLocator.init();

  // ---- 备份文件选择：宿主实现覆盖 feature_me 的 Noop 默认实现 ----
  // 生成配置若被重新生成可能带上 NoopFilePicker，这里无条件替换为真实实现。
  if (appLocator.isRegistered<BackupFilePicker>()) {
    await appLocator.unregister<BackupFilePicker>();
  }
  appLocator.registerLazySingleton<BackupFilePicker>(
    () => const DesktopFilePicker(),
  );

  // ---- storage ----
  if (!appLocator.isRegistered<ProgressStore>()) {
    final store = LocalProgressStore();
    appLocator.registerLazySingleton<ProgressStore>(() => store);
    appLocator.registerLazySingleton<LocalProgressStore>(() => store);
  }
  if (!appLocator.isRegistered<BooksStore>()) {
    appLocator.registerLazySingleton<BooksStore>(
      () => BooksStore(appLocator<ProgressStore>()),
    );
  }
  if (!appLocator.isRegistered<WordbookStore>()) {
    appLocator.registerLazySingleton<WordbookStore>(
      () => LocalWordbookStore(),
    );
  }

  // ---- network ----
  if (!appLocator.isRegistered<Dio>()) {
    appLocator.registerLazySingleton<Dio>(
      () => Dio(
        BaseOptions(
          baseUrl: 'https://0xlei.tech/words/',
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 20),
        ),
      ),
    );
  }
  if (!appLocator.isRegistered<AtlasApi>()) {
    appLocator.registerLazySingleton<AtlasApi>(
      () => AtlasApi(appLocator<Dio>()),
    );
  }
  if (!appLocator.isRegistered<BooksApi>()) {
    appLocator.registerLazySingleton<BooksApi>(
      () => BooksApi(appLocator<Dio>()),
    );
  }
  if (!appLocator.isRegistered<ReadingApi>()) {
    appLocator.registerLazySingleton<ReadingApi>(
      () => ReadingApi(appLocator<Dio>()),
    );
  }

  // ---- 数据源（core 端口 -> network 实现）----
  if (!appLocator.isRegistered<AtlasSource>()) {
    appLocator.registerLazySingleton<AtlasSource>(
      () => RemoteAtlasSource(appLocator<AtlasApi>()),
    );
  }
  // 本地私有词库数据源按自身类型注册，不能覆盖 AtlasSource 的远程实现。
  if (!appLocator.isRegistered<LocalAtlasSource>()) {
    appLocator.registerLazySingleton<LocalAtlasSource>(
      () => LocalAtlasSource(appLocator<WordbookStore>()),
    );
  }
  if (!appLocator.isRegistered<BooksSource>()) {
    appLocator.registerLazySingleton<BooksSource>(
      () => CachedBooksSource(
        RemoteBooksSource(appLocator<BooksApi>()),
        cacheDirectory: booksCacheSupportDirectory,
      ),
    );
  }
  if (!appLocator.isRegistered<BooksAssetCache>()) {
    appLocator.registerLazySingleton<BooksAssetCache>(
      () => BooksAssetCache(
        (path) async {
          final res = await appLocator<Dio>().get<List<int>>(
            path,
            options: Options(responseType: ResponseType.bytes),
          );
          return res.data ?? const <int>[];
        },
        cacheDirectory: booksCacheSupportDirectory,
      ),
    );
  }
  if (!appLocator.isRegistered<BookOfflineManager>()) {
    appLocator.registerLazySingleton<BookOfflineManager>(
      () => BookOfflineManager(
        appLocator<BooksSource>(),
        appLocator<BooksAssetCache>(),
        cacheDirectory: booksCacheSupportDirectory,
        configureCapacity: (chapters, bytes) async {
          final s = appLocator<BooksSource>();
          if (s is CachedBooksSource) {
            s.ensureOfflinePackCapacity(chapters: chapters);
          }
        },
        releaseOfflineCapacity: () async {
          final s = appLocator<BooksSource>();
          if (s is CachedBooksSource) {
            await s.restoreDefaultCapacity(deleteOverflow: true);
          }
        },
      ),
    );
  }
  if (!appLocator.isRegistered<ReadingAssetCache>()) {
    appLocator.registerLazySingleton<ReadingAssetCache>(
      () => ReadingAssetCache(
        (path) async {
          final res = await appLocator<Dio>().get<List<int>>(
            path,
            options: Options(responseType: ResponseType.bytes),
          );
          return res.data ?? const <int>[];
        },
        cacheDirectory: booksCacheSupportDirectory,
      ),
    );
  }
  if (!appLocator.isRegistered<ReadingOfflineManager>()) {
    appLocator.registerLazySingleton<ReadingOfflineManager>(
      () => ReadingOfflineManager(
        appLocator<ReadingAssetCache>(),
        appLocator<ReadingSource>(),
      ),
    );
  }
  if (!appLocator.isRegistered<ReadingSource>()) {
    appLocator.registerLazySingleton<ReadingSource>(
      () => RemoteReadingSource(
            appLocator<ReadingApi>(),
            appLocator<ReadingAssetCache>(),
          ),
    );
  }
}
