import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_mobile/src/update/mobile_update_installer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('word_atlas/update');
  const launchChannel = MethodChannel('plugins.flutter.io/url_launcher');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late List<MethodCall> calls;
  late List<MethodCall> launchCalls;
  late Map<String, Object?> Function(MethodCall call) responder;

  setUp(() {
    calls = <MethodCall>[];
    launchCalls = <MethodCall>[];
    responder = (call) => <String, Object?>{};
    messenger.setMockMethodCallHandler(launchChannel, (call) async {
      launchCalls.add(call);
      return true;
    });
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      final reply = responder(call);
      if (reply.containsKey('error')) {
        throw PlatformException(
          code: '${reply['error']}',
          message: '${reply['message'] ?? ''}',
        );
      }
      return reply['result'];
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    messenger.setMockMethodCallHandler(launchChannel, null);
  });

  final release = const UpdateRelease(version: '1.0.0-rc.20');

  test('原生已启动系统安装器时返回 needsRestart', () async {
    responder = (call) =>
        call.method == 'installApk' ? {'result': 'started'} : {'result': true};

    final outcome = await const MobileUpdateInstaller(
      UpdatePlatform.android,
    ).install('/tmp/update.apk', release);

    expect(outcome, UpdateInstallOutcome.needsRestart);
    expect(
      calls.where((c) => c.method == 'installApk').single.arguments,
      '/tmp/update.apk',
    );
  });

  test('缺安装权限时返回 needsPermission 并交由原生续装', () async {
    responder = (call) => call.method == 'installApk'
        ? {'result': 'needsPermission'}
        : {'result': false};

    final outcome = await const MobileUpdateInstaller(
      UpdatePlatform.android,
    ).install('/tmp/update.apk', release);

    expect(outcome, UpdateInstallOutcome.needsPermission);
    // 权限判断与设置页跳转都由原生 installApk 内部完成，
    // Dart 侧不应再自己调一次（否则会覆盖原生的待安装记录）。
    expect(calls.map((c) => c.method), <String>['installApk']);
  });

  test('原生启动安装器失败且未授权时补开权限设置页', () async {
    responder = (call) => switch (call.method) {
      'installApk' => {'error': 'INSTALL_FAILED'},
      'canRequestInstall' => {'result': false},
      _ => {'result': null},
    };

    final outcome = await const MobileUpdateInstaller(
      UpdatePlatform.android,
    ).install('/tmp/update.apk', release);

    expect(outcome, UpdateInstallOutcome.needsPermission);
    expect(calls.map((c) => c.method), <String>[
      'installApk',
      'canRequestInstall',
      'openInstallPermissionSettings',
    ]);
  });

  test('原生返回 store 时打开发布页并返回 openedStore', () async {
    responder = (call) => {'result': 'store'};

    final outcome = await const MobileUpdateInstaller(
      UpdatePlatform.android,
    ).install('/tmp/update.apk', release);

    expect(outcome, UpdateInstallOutcome.openedStore);
    expect(calls.map((c) => c.method), <String>['installApk']);
    expect(launchCalls.map((c) => c.method), <String>['launch']);
  });

  test('通道缺失时退回发布页，不卡在更新中', () async {
    messenger.setMockMethodCallHandler(channel, null);

    final outcome = await const MobileUpdateInstaller(
      UpdatePlatform.android,
    ).install('/tmp/update.apk', release);

    expect(outcome, UpdateInstallOutcome.openedStore);
    expect(launchCalls, hasLength(1));
  });

  test('重复点击更新每次都重新调用原生 installApk', () async {
    responder = (call) => {'result': 'started'};
    final installer = const MobileUpdateInstaller(UpdatePlatform.android);

    expect(
      await installer.install('/tmp/update.apk', release),
      UpdateInstallOutcome.needsRestart,
    );
    expect(
      await installer.install('/tmp/update.apk', release),
      UpdateInstallOutcome.needsRestart,
    );

    expect(
      calls.where((c) => c.method == 'installApk').map((c) => c.arguments),
      <Object?>['/tmp/update.apk', '/tmp/update.apk'],
    );
  });

  test('已授权但原生启动失败时向上抛错，便于 UI 提示更新失败', () async {
    responder = (call) => switch (call.method) {
      'installApk' => {'error': 'INSTALL_FAILED'},
      'canRequestInstall' => {'result': true},
      _ => {'result': null},
    };

    await expectLater(
      const MobileUpdateInstaller(
        UpdatePlatform.android,
      ).install('/tmp/update.apk', release),
      throwsA(isA<PlatformException>()),
    );
  });
}
