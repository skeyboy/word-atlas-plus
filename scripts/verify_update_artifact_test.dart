// @dart=3.3
// ignore_for_file: invalid_use_of_visible_for_testing_member
//
// 端到端验证「更新包持久化 → 重启复用 → 安装后清理」真实文件生命周期：
// 临时目录模拟持久根，用真实的 LocalUpdateArtifactRegistry 读写文件与清单。
// 用 flutter test 运行（storage/core 传递依赖 Flutter，dart run 无法编译）。

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_storage/storage.dart';

const String hash =
    '2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824';

UpdateAsset assetFor(String version, {String? sha256}) => UpdateAsset(
      name: 'word-atlas-android-$version.apk',
      url: 'https://example.com/$version.apk',
      sha256: sha256,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('更新包生命周期：下载 → 重启复用 → 安装后清理', () async {
    final root = await Directory.systemTemp.createTemp('update-artifact-e2e');
    addTearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });
    SharedPreferences.setMockInitialValues(<String, Object>{});

    final dir = Directory('${root.path}${Platform.pathSeparator}updates');
    if (!dir.existsSync()) await dir.create(recursive: true);
    LocalUpdateArtifactRegistry registry() => LocalUpdateArtifactRegistry(
          updatesDirectory: () async => dir,
        );

    final v22 = assetFor('1.0.0-rc.22', sha256: hash);

    // 1) 下载 rc.22 包到持久目录并登记（模拟下载器落盘 + controller.record）。
    final path22 = await registry().pathFor(v22);
    await File(path22).writeAsBytes(Uint8List.fromList(utf8.encode('hello')));
    await registry().record(v22, '1.0.0-rc.22', path22);
    expect(File(path22).existsSync(), isTrue, reason: '包应落盘');
    expect(isUpdateInstalled('1.0.0-rc.21', '1.0.0-rc.22'), isFalse);

    // 2) app 重启：重建 registry（SP 还在），当前仍 rc.21 → 复用已下载包，不重下。
    final reused = await registry().findReusable(v22, '1.0.0-rc.21');
    expect(reused, path22, reason: '重启后已下载且校验通过的包应可复用');

    // 3) 装到 rc.22 后重启：当前 rc.22 → 旧包版本已安装 → 清理。
    final removed = await registry().cleanupInstalled('1.0.0-rc.22');
    expect(removed, 1, reason: '应清理已安装的 rc.22 包');
    expect(File(path22).existsSync(), isFalse, reason: '已安装包文件应删除');
    expect(
      await registry().findReusable(v22, '1.0.0-rc.21'),
      isNull,
      reason: '清理后不应再复用',
    );

    // 4) 未安装的更高版本包要保留。
    final path23 = await registry().pathFor(assetFor('1.0.0-rc.23'));
    await File(path23).writeAsString('future');
    await registry().record(assetFor('1.0.0-rc.23'), '1.0.0-rc.23', path23);
    await registry().cleanupInstalled('1.0.0-rc.22');
    expect(File(path23).existsSync(), isTrue, reason: '未安装的新版本包应保留');

    // 5) 清单是合法 JSON，只含未安装版本。
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(LocalUpdateArtifactRegistry.kArtifactsKey);
    final decoded = jsonDecode(raw!) as List<dynamic>;
    expect(decoded, hasLength(1));
    expect(decoded.first['version'], '1.0.0-rc.23');

    stdout.writeln('\n== 更新包生命周期端到端验证通过 ==');
  });
}
