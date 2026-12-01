import 'package:dio/dio.dart';
import 'package:retrofit/retrofit.dart';

import '../dto/index_dto.dart';
import 'package:word_atlas_core/core.dart' as core;

part 'atlas_api.g.dart';

/// 词光公开 API：静态 JSON 资源，Base URL `https://0xlei.tech/words/`。
@RestApi(baseUrl: 'https://0xlei.tech/words/')
abstract class AtlasApi {
  factory AtlasApi(Dio dio, {String baseUrl}) = _AtlasApi;

  @GET('atlas/index.json')
  Future<AtlasIndexDto> fetchIndex();

  @GET('atlas/entries/{chunk}.json')
  Future<List<core.WordEntry>> fetchEntries(@Path('chunk') int chunk);
}
