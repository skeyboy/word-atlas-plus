import 'package:dio/dio.dart';
import 'package:retrofit/retrofit.dart';

part 'confusables_api.g.dart';

/// 易混词静态 JSON API，Base URL `https://0xlei.tech/words/`。
@RestApi(baseUrl: 'https://0xlei.tech/words/')
abstract class ConfusablesApi {
  factory ConfusablesApi(Dio dio, {String baseUrl}) = _ConfusablesApi;

  /// 返回已解码的 JSON（顶层为 Map），在 DTO 中做严格校验与转换。
  @GET('atlas/extras/confusables.json')
  Future<dynamic> fetch();
}
