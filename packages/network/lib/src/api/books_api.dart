import 'package:dio/dio.dart';
import 'package:retrofit/retrofit.dart';

part 'books_api.g.dart';

/// 书房公开静态 JSON API，Base URL `https://0xlei.tech/words/`。
@RestApi(baseUrl: 'https://0xlei.tech/words/')
abstract class BooksApi {
  factory BooksApi(Dio dio, {String baseUrl}) = _BooksApi;

  /// 返回已解码的 JSON（顶层为 Map），在数据源中做严格校验与转换。
  @GET('books/index.json')
  Future<dynamic> fetchIndex();

  @GET('books/{id}/ch-{n}.json')
  Future<dynamic> fetchChapter(
    @Path('id') String id,
    @Path('n') int n,
  );
}
