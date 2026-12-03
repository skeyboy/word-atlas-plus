import 'package:dio/dio.dart';
import 'package:retrofit/retrofit.dart';

import '../dto/classic_index_dto.dart';
import '../dto/index_dto.dart';
import 'package:word_atlas_core/core.dart';

part 'atlas_api.g.dart';

/// 词光公开 API：静态 JSON 资源，Base URL `https://0xlei.tech/words/`。
@RestApi(baseUrl: 'https://0xlei.tech/words/')
abstract class AtlasApi {
  factory AtlasApi(Dio dio, {String baseUrl}) = _AtlasApi;

  @GET('atlas/index.json')
  Future<AtlasIndexDto> fetchIndex();

  @GET('atlas/entries/{chunk}.json')
  Future<List<WordEntry>> fetchEntries(@Path('chunk') int chunk);

  /// classic 插画的可用 id 清单（约 73 KB，进程内只拉一次）。
  @GET('atlas/classic/index.json')
  Future<ClassicIndexDto> fetchClassicIds();
}
