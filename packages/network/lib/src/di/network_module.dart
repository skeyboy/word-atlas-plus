import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';

import '../api/atlas_api.dart';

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
}
