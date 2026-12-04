import 'dart:io';

import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';
import 'package:path_provider/path_provider.dart';
import 'package:word_atlas_core/core.dart';

/// 下载失败；消息可直接展示给用户。
class UpdateDownloadException implements Exception {
  const UpdateDownloadException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 基于 dio 的更新包下载器：下载到临时目录并做 sha256 校验。
///
/// 只用临时目录，不写应用文档目录：安装包是一次性产物，装完即可丢弃；
/// 校验不通过时删除文件，避免下次误用坏包。
@LazySingleton(as: UpdateDownloader)
class DioUpdateDownloader implements UpdateDownloader {
  DioUpdateDownloader(this._dio);

  final Dio _dio;

  @override
  Future<String> download(
    UpdateAsset asset, {
    void Function(int received, int total)? onProgress,
  }) async {
    final dir = await getTemporaryDirectory();
    final safeName = asset.name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final path = '${dir.path}${Platform.pathSeparator}update-$safeName';
    final file = File(path);
    if (await file.exists()) await file.delete();

    try {
      await _dio.download(
        asset.url,
        path,
        onReceiveProgress: onProgress,
        options: Options(
          followRedirects: true,
          receiveTimeout: const Duration(minutes: 5),
        ),
      );
      final bytes = await file.readAsBytes();
      if (asset.sha256 != null && !verifySha256(bytes, asset.sha256)) {
        await file.delete();
        throw const UpdateDownloadException('安装包校验失败，已丢弃该文件');
      }
      return path;
    } on UpdateDownloadException {
      rethrow;
    } on Object catch (e) {
      if (await file.exists()) {
        try {
          await file.delete();
        } on Object {
          // 清理失败不影响错误上报。
        }
      }
      throw UpdateDownloadException('下载失败：$e');
    }
  }
}
