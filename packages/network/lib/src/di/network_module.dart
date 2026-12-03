import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';
import 'package:word_atlas_core/core.dart';

import '../api/atlas_api.dart';
import '../api/books_api.dart';
import '../api/confusables_api.dart';
import '../api/paraphrase_api.dart';
import '../api/reading_api.dart';
import '../impl/book_offline_manager.dart';
import '../impl/books_asset_cache.dart';
import '../impl/remote_books_source.dart';
import '../impl/remote_confusable_source.dart';
import '../impl/remote_paraphrase_source.dart';
import '../impl/remote_reading_source.dart';

@module
abstract class NetworkModule {
  @lazySingleton
  Dio dio() => Dio(
        BaseOptions(
          baseUrl: 'https://0xlei.tech/words/',
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 20),
        ),
      );

  @lazySingleton
  AtlasApi atlasApi(Dio dio) => AtlasApi(dio);

  @lazySingleton
  BooksApi booksApi(Dio dio) => BooksApi(dio);

  @lazySingleton
  ReadingApi readingApi(Dio dio) => ReadingApi(dio);

  @lazySingleton
  ParaphraseApi paraphraseApi(Dio dio) => ParaphraseApi(dio);

  @lazySingleton
  ConfusablesApi confusablesApi(Dio dio) => ConfusablesApi(dio);

  @lazySingleton
  BooksSource booksSource(BooksApi api) => RemoteBooksSource(api);

  @lazySingleton
  ReadingSource readingSource(ReadingApi api) => RemoteReadingSource(api);

  /// 受 ContentPolicy 门控：未授权构建返回空列表，不发网络请求。
  @lazySingleton
  ParaphraseSource paraphraseSource(ParaphraseApi api) =>
      RemoteParaphraseSource(api);

  /// 受 ContentPolicy 门控：未授权构建返回空列表，不发网络请求。
  @lazySingleton
  ConfusableSource confusableSource(ConfusablesApi api) =>
      RemoteConfusableSource(api);

  /// Books 资产（封面 / 插画）磁盘缓存；宿主可传入 path_provider 的
  /// 应用支持目录（booksCacheSupportDirectory）以替换系统临时目录兜底。
  @lazySingleton
  BooksAssetCache booksAssetCache(Dio dio) => BooksAssetCache(
        (path) async {
          final res = await dio.get<List<int>>(
            path,
            options: Options(responseType: ResponseType.bytes),
          );
          return res.data ?? const <int>[];
        },
      );

  /// 整书离线包预生成；宿主应传入 booksCacheSupportDirectory 保持目录一致。
  @lazySingleton
  BookOfflineManager bookOfflineManager(
    BooksSource source,
    BooksAssetCache assets,
  ) =>
      BookOfflineManager(source, assets);
}
