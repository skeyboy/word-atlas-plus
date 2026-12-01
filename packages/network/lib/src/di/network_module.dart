import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';
import 'package:word_atlas_core/core.dart';

import '../api/atlas_api.dart';
import '../api/books_api.dart';
import '../api/reading_api.dart';
import '../impl/remote_books_source.dart';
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
  BooksSource booksSource(BooksApi api) => RemoteBooksSource(api);

  @lazySingleton
  ReadingSource readingSource(ReadingApi api) => RemoteReadingSource(api);
}
