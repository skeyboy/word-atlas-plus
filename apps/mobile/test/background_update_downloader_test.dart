import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_mobile/src/update/background_update_downloader.dart';
import 'package:word_atlas_storage/storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('word_atlas/update');
  const hash =
      '2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824';
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late Directory tempDir;
  late String apkPath;
  late List<MethodCall> calls;
  late Map<String, Object?> Function(MethodCall call) responder;
  late BackgroundUpdateDownloader downloader;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('bg-downloader-test');
    apkPath = '${tempDir.path}/update.apk';
    calls = <MethodCall>[];
    responder = (call) => <String, Object?>{};
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      // 模拟原生 clearBackgroundDownload(deleteFile: true) 的删除行为。
      if (call.method == 'clearBackgroundDownload' &&
          call.arguments is Map &&
          call.arguments['deleteFile'] == true &&
          File(apkPath).existsSync()) {
        File(apkPath).deleteSync();
      }
      final reply = responder(call);
      if (reply.containsKey('error')) {
        throw PlatformException(
          code: '${reply['error']}',
          message: '${reply['message'] ?? ''}',
        );
      }
      return reply['result'];
    });
    downloader = BackgroundUpdateDownloader(
      pollInterval: const Duration(milliseconds: 1),
      timeout: const Duration(seconds: 2),
      sleeper: (duration) async {},
    );
  });

  tearDown(() async {
    messenger.setMockMethodCallHandler(channel, null);
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  UpdateAsset asset({String? sha256}) => UpdateAsset(
    name: 'word-atlas.apk',
    url: 'https://example.com/releases/word-atlas.apk',
    sha256: sha256,
  );

  Map<String, Object?> startResult({
    int id = 7,
    bool reused = false,
  }) => <String, Object?>{
    'result': <String, Object?>{'id': id, 'path': apkPath, 'reused': reused},
  };

  Map<String, Object?> queryResult(
    String status, {
    double progress = 0,
    String? reason,
    String? path,
  }) => <String, Object?>{
    'result': <String, Object?>{
      'status': status,
      'progress': progress,
      'path': path ?? apkPath,
      if (reason != null) 'reason': reason,
    },
  };

  test('入队后上报进度，成功时保留文件且不清理任务', () async {
    var queries = 0;
    responder = (call) => switch (call.method) {
      'startBackgroundDownload' => startResult(),
      'queryBackgroundDownload' => queryResult(
        queries++ == 0 ? 'running' : 'success',
        progress: queries == 1 ? 0.4 : 1,
      ),
      _ => <String, Object?>{},
    };
    final progress = <int>[];

    final path = await downloader.download(
      asset(),
      onProgress: (received, total) => progress.add(received),
    );

    expect(path, apkPath);
    expect(progress, <int>[400, 1000]);
    final start = calls.firstWhere(
      (c) => c.method == 'startBackgroundDownload',
    );
    expect(start.arguments, <String, Object?>{
      'url': asset().url,
      'fileName': 'word-atlas.apk',
    });
    expect(calls.where((c) => c.method == 'clearBackgroundDownload'), isEmpty);
    expect(
      calls.where((c) => c.method == 'queryBackgroundDownload').first.arguments,
      <String, Object?>{'id': 7},
    );
  });

  test('原生复用活动任务时直接取到 path', () async {
    responder = (call) => switch (call.method) {
      'startBackgroundDownload' => startResult(reused: true),
      'queryBackgroundDownload' => queryResult('success', progress: 1),
      _ => <String, Object?>{},
    };

    // 模拟进程被杀后用户再次点击更新：两次都会重新入队，由原生复用同一任务。
    expect(await downloader.download(asset()), apkPath);
    expect(await downloader.download(asset()), apkPath);
    expect(
      calls.where((c) => c.method == 'startBackgroundDownload'),
      hasLength(2),
    );
  });

  test('安装路径取 query 返回值，不缓存 start 的目标路径', () async {
    final actualPath = '${tempDir.path}/content-uri.apk';
    await File(actualPath).writeAsString('hello');
    responder = (call) => switch (call.method) {
      'startBackgroundDownload' => startResult(),
      'queryBackgroundDownload' => queryResult(
        'success',
        progress: 1,
        path: actualPath,
      ),
      _ => <String, Object?>{},
    };

    expect(await downloader.download(asset(sha256: hash)), actualPath);
    expect(calls.where((c) => c.method == 'clearBackgroundDownload'), isEmpty);
  });

  test('原生 QUERY_FAILED 转成可展示的下载异常并清理任务', () async {
    responder = (call) => switch (call.method) {
      'startBackgroundDownload' => startResult(),
      'queryBackgroundDownload' => <String, Object?>{
        'error': 'QUERY_FAILED',
        'message': 'query failed',
      },
      _ => <String, Object?>{},
    };

    await expectLater(
      downloader.download(asset()),
      throwsA(
        isA<UpdateDownloadException>().having(
          (e) => e.message,
          'message',
          contains('QUERY_FAILED'),
        ),
      ),
    );
    final clear = calls.firstWhere(
      (c) => c.method == 'clearBackgroundDownload',
    );
    expect(clear.arguments, <String, Object?>{'id': 7, 'deleteFile': true});
  });

  test('下载失败时带上原生原因并删除文件', () async {
    await File(apkPath).writeAsString('bad');
    responder = (call) => switch (call.method) {
      'startBackgroundDownload' => startResult(),
      'queryBackgroundDownload' => queryResult('failed', reason: 'HTTP 500'),
      'clearBackgroundDownload' => <String, Object?>{},
      _ => <String, Object?>{},
    };

    await expectLater(
      downloader.download(asset()),
      throwsA(
        isA<UpdateDownloadException>().having(
          (e) => e.message,
          'message',
          contains('HTTP 500'),
        ),
      ),
    );
    final clear = calls.firstWhere(
      (c) => c.method == 'clearBackgroundDownload',
    );
    expect(clear.arguments, <String, Object?>{'id': 7, 'deleteFile': true});
    expect(File(apkPath).existsSync(), isFalse);
  });

  test('sha256 一致时返回路径，不一致时删除文件并清理任务', () async {
    await File(apkPath).writeAsString('hello');
    responder = (call) => switch (call.method) {
      'startBackgroundDownload' => startResult(),
      'queryBackgroundDownload' => queryResult('success', progress: 1),
      _ => <String, Object?>{},
    };
    expect(await downloader.download(asset(sha256: hash)), apkPath);
    expect(calls.where((c) => c.method == 'clearBackgroundDownload'), isEmpty);

    await File(apkPath).writeAsString('hellp');
    await expectLater(
      downloader.download(asset(sha256: hash)),
      throwsA(
        isA<UpdateDownloadException>().having(
          (e) => e.message,
          'message',
          contains('安装包校验失败'),
        ),
      ),
    );
    final clear = calls.lastWhere((c) => c.method == 'clearBackgroundDownload');
    expect(clear.arguments, <String, Object?>{'id': 7, 'deleteFile': true});
    expect(File(apkPath).existsSync(), isFalse);
  });

  test('任务丢失时报错但不误删文件', () async {
    await File(apkPath).writeAsString('hello');
    responder = (call) => switch (call.method) {
      'startBackgroundDownload' => startResult(),
      'queryBackgroundDownload' => queryResult('missing'),
      _ => <String, Object?>{},
    };

    await expectLater(
      downloader.download(asset()),
      throwsA(isA<UpdateDownloadException>()),
    );
    final clear = calls.firstWhere(
      (c) => c.method == 'clearBackgroundDownload',
    );
    expect(clear.arguments, <String, Object?>{'id': 7, 'deleteFile': false});
    expect(File(apkPath).existsSync(), isTrue);
  });

  test('超时后清理任务并报中文错误', () async {
    final timedOut = BackgroundUpdateDownloader(
      timeout: Duration.zero,
      sleeper: (duration) async {},
    );
    responder = (call) => switch (call.method) {
      'startBackgroundDownload' => startResult(),
      'queryBackgroundDownload' => queryResult('running', progress: 0.1),
      _ => <String, Object?>{},
    };

    await expectLater(
      timedOut.download(asset()),
      throwsA(
        isA<UpdateDownloadException>().having(
          (e) => e.message,
          'message',
          contains('下载超时'),
        ),
      ),
    );
    final clear = calls.firstWhere(
      (c) => c.method == 'clearBackgroundDownload',
    );
    expect(clear.arguments, <String, Object?>{'id': 7, 'deleteFile': true});
  });

  test('打开通道失败时转成可展示的下载异常', () async {
    messenger.setMockMethodCallHandler(channel, null);
    await expectLater(
      downloader.download(asset()),
      throwsA(isA<UpdateDownloadException>()),
    );
  });
}
