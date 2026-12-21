import 'dart:io';

import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';
import 'package:word_atlas_core/core.dart';

import 'recovery_snapshot.dart';
import 'update_artifact_registry.dart';

/// 解析更新包落盘路径的回调（injectable 无法解析内联函数类型，需 typedef）。
typedef UpdateArtifactPathResolver = Future<String> Function(UpdateAsset asset);

/// 下载失败；消息可直接展示给用户。
class UpdateDownloadException implements Exception {
  const UpdateDownloadException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 基于 dio 的更新包下载器（桌面端与 iOS 使用）。
///
/// 下载到持久目录 `<persistentRoot>/updates/`，由 LocalUpdateArtifactRegistry
/// 登记与复用：app 重启后已下载且校验通过的包仍有效，不必重新下载；
/// 只有装到对应版本后才清理。校验不通过时删除文件，避免下次误用坏包。
///
/// 注意：这里不再「下载前先删旧文件」——同路径文件会被 dio 覆盖写，
/// 复用判定交给 registry，避免误删还没安装的完好包。
@LazySingleton(as: UpdateDownloader)
class DioUpdateDownloader implements UpdateDownloader {
  DioUpdateDownloader(
    this._dio, {
    UpdateArtifactPathResolver? pathResolver,
  }) : _pathResolver = pathResolver;

  final Dio _dio;
  final UpdateArtifactPathResolver? _pathResolver;

  Future<String> _resolvePath(UpdateAsset asset) async {
    final resolver = _pathResolver;
    if (resolver != null) return resolver(asset);
    final root = await persistentRootDirectory();
    final dir = Directory(
      '${root.path}${Platform.pathSeparator}'
      '${LocalUpdateArtifactRegistry.kUpdatesSubDirectory}',
    );
    if (!dir.existsSync()) await dir.create(recursive: true);
    return '${dir.path}${Platform.pathSeparator}'
        '${LocalUpdateArtifactRegistry.fileNameFor(asset)}';
  }

  @override
  Future<String> download(
    UpdateAsset asset, {
    void Function(int received, int total)? onProgress,
  }) async {
    final path = await _resolvePath(asset);
    final file = File(path);
    // 临时分片：下载失败/校验失败时只删分片，不破坏可能仍有效的旧包。
    final part = File('$path.part');
    try {
      if (part.existsSync()) await part.delete();
      await _dio.download(
        asset.url,
        part.path,
        onReceiveProgress: onProgress,
        options: Options(
          followRedirects: true,
          receiveTimeout: const Duration(minutes: 5),
        ),
      );
      final bytes = await part.readAsBytes();
      if (asset.sha256 != null && !verifySha256(bytes, asset.sha256)) {
        await part.delete();
        throw const UpdateDownloadException('安装包校验失败，已丢弃该文件');
      }
      // 原子替换：先删目标再改名，避免留下半截文件。
      if (file.existsSync()) await file.delete();
      await part.rename(path);
      return path;
    } on UpdateDownloadException {
      rethrow;
    } on Object catch (e) {
      if (part.existsSync()) {
        try {
          await part.delete();
        } on Object {
          // 清理失败不影响错误上报。
        }
      }
      throw UpdateDownloadException('下载失败：$e');
    }
  }
}
