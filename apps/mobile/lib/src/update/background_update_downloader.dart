import 'dart:io';

import 'package:flutter/services.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_storage/storage.dart';

/// Android 更新包下载器：把下载交给系统 DownloadManager，切后台/进程被杀仍继续。
///
/// 与原生 [`word_atlas/update`] 通道配合：start 入队（同 URL 的活动任务会被原生复用），
/// Dart 侧只在前台轮询进度并做 sha256 校验。成功时保留文件供安装器使用；
/// 失败/超时时清掉原生记录并删除残留文件，避免下次误用坏包。
class BackgroundUpdateDownloader implements UpdateDownloader {
  BackgroundUpdateDownloader({
    this.pollInterval = const Duration(milliseconds: 500),
    this.timeout = const Duration(minutes: 30),
    Future<void> Function(Duration)? sleeper,
    MethodChannel? channel,
  }) : _channel = channel ?? const MethodChannel(channelName),
       _sleep = sleeper ?? Future<void>.delayed;

  static const String channelName = 'word_atlas/update';

  final MethodChannel _channel;
  final Duration pollInterval;
  final Duration timeout;
  final Future<void> Function(Duration) _sleep;

  @override
  Future<String> download(
    UpdateAsset asset, {
    void Function(int received, int total)? onProgress,
  }) async {
    int? downloadId;
    final watch = Stopwatch()..start();
    try {
      final started = _asMap(
        await _channel.invokeMethod<Object?>(
          'startBackgroundDownload',
          <String, Object?>{'url': asset.url, 'fileName': asset.name},
        ),
      );
      final id = started['id'];
      final path = started['path'];
      if (id is! int || path is! String || path.isEmpty) {
        throw const UpdateDownloadException('后台下载启动失败，请重试');
      }
      downloadId = id;

      while (true) {
        if (watch.elapsed >= timeout) {
          await _clear(downloadId, deleteFile: true);
          throw const UpdateDownloadException('下载超时，请重试');
        }

        final result = _asMap(
          await _channel.invokeMethod<Object?>(
            'queryBackgroundDownload',
            <String, Object?>{'id': downloadId},
          ),
        );
        final status = result['status'];
        final progress = result['progress'];
        if (progress is num && onProgress != null) {
          final value = progress.clamp(0.0, 1.0).toDouble();
          onProgress((value * 1000).round(), 1000);
        }

        switch (status) {
          case 'success':
            final finalPath = result['path'];
            if (finalPath is! String || finalPath.isEmpty) {
              await _clear(downloadId, deleteFile: true);
              throw const UpdateDownloadException('安装包路径无效，请重试');
            }
            await _verify(finalPath, asset.sha256, downloadId);
            // 校验通过后保留文件，安装器还需要读取它。
            return finalPath;
          case 'failed':
            final reason = result['reason'];
            final detail = reason is String && reason.isNotEmpty
                ? '：$reason'
                : '';
            await _clear(downloadId, deleteFile: true);
            throw UpdateDownloadException('下载失败$detail');
          case 'missing':
            await _clear(downloadId, deleteFile: false);
            throw const UpdateDownloadException('下载任务已丢失，请重试');
          case 'pending':
          case 'running':
            break;
          default:
            await _clear(downloadId, deleteFile: true);
            throw const UpdateDownloadException('下载状态异常，请重试');
        }
        await _sleep(pollInterval);
      }
    } on UpdateDownloadException {
      rethrow;
    } on Object catch (e) {
      if (downloadId != null) await _clear(downloadId, deleteFile: true);
      throw UpdateDownloadException('下载失败：$e');
    }
  }

  /// 复用 core 的 sha256 校验；失败时连文件带原生记录一起清掉。
  Future<void> _verify(String path, String? expected, int downloadId) async {
    if (expected == null) return;
    try {
      final bytes = await File(path).readAsBytes();
      if (verifySha256(bytes, expected)) return;
    } on Object {
      // 读不到文件等同于校验失败。
    }
    await _clear(downloadId, deleteFile: true);
    throw const UpdateDownloadException('安装包校验失败，已丢弃该文件');
  }

  Future<void> _clear(int id, {required bool deleteFile}) async {
    try {
      await _channel.invokeMethod<void>(
        'clearBackgroundDownload',
        <String, Object?>{'id': id, 'deleteFile': deleteFile},
      );
    } on Object {
      // 清理失败不应掩盖真正的下载/校验错误。
    }
  }

  Map<Object?, Object?> _asMap(Object? value) {
    if (value is Map) return value;
    throw const UpdateDownloadException('后台下载返回数据格式错误');
  }
}
