import 'package:dio/dio.dart';
import 'package:retrofit/retrofit.dart';

part 'reading_api.g.dart';

/// 词光短文公开静态 JSON API，Base URL `https://0xlei.tech/words/`。
@RestApi(baseUrl: 'https://0xlei.tech/words/')
abstract class ReadingApi {
  factory ReadingApi(Dio dio, {String baseUrl}) = _ReadingApi;

  /// 返回已解码的 JSON（顶层为 Map），在数据源中做严格校验与转换。
  @GET('atlas/extras/readings/index.json')
  Future<dynamic> fetchIndex();

  @GET('atlas/extras/readings/{id}.json')
  Future<dynamic> fetchDetail(@Path('id') String id);
}
