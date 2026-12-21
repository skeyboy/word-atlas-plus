import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_storage/storage.dart';

const String hash =
    '2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late LocalUpdateArtifactRegistry registry;

  UpdateAsset asset({String? sha256}) => UpdateAsset(
        name: 'word-atlas-android-1.0.0-rc.22.apk',
        url: 'https://example.com/rc22.apk',
        sha256: sha256,
      );

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('artifact-registry-test');
    SharedPreferences.setMockInitialValues(<String, Object>{});
    registry = LocalUpdateArtifactRegistry(
      updatesDirectory: () async => tempDir,
    );
  });

  tearDown(() {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  test('落盘路径落在注入的持久目录，文件名稳定', () async {
    final path = await registry.pathFor(asset());
    expect(path, contains(tempDir.path));
    expect(path, endsWith(LocalUpdateArtifactRegistry.fileNameFor(asset())));
    expect(
      LocalUpdateArtifactRegistry.fileNameFor(asset()),
      'update-word-atlas-android-1.0.0-rc.22.apk',
    );
  });

  test('下载登记后重启式重建仍能复用完好包', () async {
    final a = asset(sha256: hash);
    final path = await registry.pathFor(a);
    await File(path).writeAsBytes(Uint8List.fromList(utf8.encode('hello')));
    await registry.record(a, '1.0.0-rc.22', path);

    // 模拟 app 重启：用同一份 SP 重建 registry。
    final raw = SharedPreferences.getInstance();
    final restarted = LocalUpdateArtifactRegistry(
      prefs: await raw,
      updatesDirectory: () async => tempDir,
    );
    expect(await restarted.findReusable(a, '1.0.0-rc.21'), path);
  });

  test('目标版本已安装时不复用旧包', () async {
    final a = asset(sha256: hash);
    final path = await registry.pathFor(a);
    await File(path).writeAsString('hello');
    await registry.record(a, '1.0.0-rc.21', path);

    // 当前已是 rc.22，rc.21 的包视为已消费，不再复用。
    expect(await registry.findReusable(a, '1.0.0-rc.22'), isNull);
  });

  test('sha256 不符或文件缺失时不复用', () async {
    final a = asset(sha256: hash);
    final path = await registry.pathFor(a);
    await File(path).writeAsString('hellp'); // 篡改
    await registry.record(a, '1.0.0-rc.22', path);
    expect(await registry.findReusable(a, '1.0.0-rc.21'), isNull);

    await File(path).writeAsString('hello');
    await File(path).delete();
    expect(await registry.findReusable(a, '1.0.0-rc.21'), isNull);
  });

  test('清理只删「当前版本已安装」的包，保留更高版本', () async {
    final a = asset();
    final oldPath = await registry.pathFor(a);
    await File(oldPath).writeAsString('old');
    await registry.record(a, '1.0.0-rc.21', oldPath);

    final futureAsset = UpdateAsset(
      name: 'word-atlas-android-1.0.0-rc.23.apk',
      url: 'https://example.com/rc23.apk',
    );
    final futurePath = await registry.pathFor(futureAsset);
    await File(futurePath).writeAsString('future');
    await registry.record(futureAsset, '1.0.0-rc.23', futurePath);

    final removed = await registry.cleanupInstalled('1.0.0-rc.22');
    expect(removed, 1);
    expect(File(oldPath).existsSync(), isFalse);
    expect(File(futurePath).existsSync(), isTrue);

    // 清单里只剩未安装的 rc.23。
    final raw = (await SharedPreferences.getInstance())
        .getString(LocalUpdateArtifactRegistry.kArtifactsKey);
    final decoded = jsonDecode(raw!) as List<dynamic>;
    expect(decoded, hasLength(1));
    expect(decoded.first['version'], '1.0.0-rc.23');
  });

  test('重复登记同名资产只保留最新一条，清单不增长', () async {
    final a = asset();
    final p1 = await registry.pathFor(a);
    await File(p1).writeAsString('1');
    await registry.record(a, '1.0.0-rc.20', p1);
    await Future<void>.delayed(const Duration(milliseconds: 2));
    await registry.record(a, '1.0.0-rc.22', p1);

    final raw = (await SharedPreferences.getInstance())
        .getString(LocalUpdateArtifactRegistry.kArtifactsKey);
    final decoded = jsonDecode(raw!) as List<dynamic>;
    expect(decoded, hasLength(1));
    expect(decoded.first['version'], '1.0.0-rc.22');
  });

  test('discard 删除文件并移除清单项', () async {
    final a = asset();
    final path = await registry.pathFor(a);
    await File(path).writeAsString('bad');
    await registry.record(a, '1.0.0-rc.22', path);

    await registry.discard(path);
    expect(File(path).existsSync(), isFalse);
    expect(await registry.findReusable(a, '1.0.0-rc.21'), isNull);
  });

  test('损坏清单按空处理，不抛异常', () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(LocalUpdateArtifactRegistry.kArtifactsKey, '{not json');
    expect(await registry.findReusable(asset(), '1.0.0-rc.21'), isNull);
    expect(await registry.cleanupInstalled('1.0.0-rc.22'), 0);
  });
}
