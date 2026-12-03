import 'package:dio/dio.dart';
import 'package:retrofit/retrofit.dart';

part 'paraphrase_api.g.dart';

/// 同义替换静态 JSON API，Base URL `https://0xlei.tech/words/`。
@RestApi(baseUrl: 'https://0xlei.tech/words/')
abstract class ParaphraseApi {
  factory ParaphraseApi(Dio dio, {String baseUrl}) = _ParaphraseApi;

  /// 返回已解码的 JSON（顶层为 Map），在 DTO 中做严格校验与转换。
  @GET('atlas/extras/paraphrase.json')
  Future<dynamic> fetch();
}
