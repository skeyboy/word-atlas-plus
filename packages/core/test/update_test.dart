import 'dart:convert';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';

UpdateRelease releaseWith(List<UpdateAsset> assets) => UpdateRelease(
      version: 'v1.0.0-rc.8',
      assets: assets,
    );

void main() {
  group('version', () {
    test('v 前缀与三段补齐', () {
      expect(tryParseVersion('v1.0.0')?.toString(), '1.0.0');
      expect(tryParseVersion('1.0')?.toString(), '1.0.0');
      expect(tryParseVersion('v1.0.0-rc.8')?.toString(), '1.0.0-rc.8');
      expect(tryParseVersion('nope'), isNull);
    });

    test('两段补位只补末段，不误伤主版本相同子串', () {
      expect(tryParseVersion('1.1')?.toString(), '1.1.0');
      expect(tryParseVersion('2.2')?.toString(), '2.2.0');
      expect(tryParseVersion('1.2-rc.3')?.toString(), '1.2.0-rc.3');
      expect(tryParseVersion('1.0+7')?.toString(), '1.0.0+7');
    });

    test('正式版 > 预发布；预发布按序号比较', () {
      expect(isNewerVersion('1.0.0-rc.7', '1.0.0-rc.8'), isTrue);
      expect(isNewerVersion('1.0.0-rc.8', '1.0.0-rc.7'), isFalse);
      expect(isNewerVersion('1.0.0-rc.8', '1.0.0'), isTrue);
      expect(isNewerVersion('1.0.0', '1.0.0-rc.8'), isFalse);
    });

    test('同版本不同 build 不算更新', () {
      expect(isNewerVersion('1.0.0+7', '1.0.0+8'), isFalse);
    });

    test('非法版本不误报', () {
      expect(isNewerVersion('bad', '1.0.0'), isFalse);
      expect(isNewerVersion('1.0.0', 'bad'), isFalse);
    });
  });

  group('isUpdateInstalled', () {
    test('当前版本不低于包版本才算已安装', () {
      expect(isUpdateInstalled('1.0.0-rc.22', '1.0.0-rc.21'), isTrue);
      expect(isUpdateInstalled('1.0.0-rc.22', '1.0.0-rc.22'), isTrue);
      expect(isUpdateInstalled('1.0.0-rc.21', '1.0.0-rc.22'), isFalse);
      expect(isUpdateInstalled('1.0.0', '1.0.0-rc.22'), isTrue);
    });

    test('非法版本保守返回 false，不误删安装包', () {
      expect(isUpdateInstalled('bad', '1.0.0'), isFalse);
      expect(isUpdateInstalled('1.0.0', 'bad'), isFalse);
    });

    test('build metadata 不参与判定', () {
      expect(isUpdateInstalled('1.0.0+7', '1.0.0+8'), isTrue);
    });
  });

  group('selectUpdateAsset', () {
    const a = UpdateAsset(name: 'word-atlas-windows-1.0.0-setup.exe', url: 'w');
    const otherExe = UpdateAsset(name: 'tool.exe', url: 'o');
    const x64 = UpdateAsset(name: 'word-atlas-macos-1.0.0-x64.dmg', url: 'x');
    const arm = UpdateAsset(name: 'word-atlas-macos-1.0.0-arm64.dmg', url: 'a');
    const apk = UpdateAsset(name: 'word-atlas-android-1.0.0.apk', url: 'p');

    test('Windows 优先 setup.exe', () {
      expect(
        selectUpdateAsset(releaseWith([otherExe, a]), UpdatePlatform.windows),
        a,
      );
    });

    test('macOS 严格区分 x64 / arm64', () {
      final r = releaseWith([x64, arm]);
      expect(selectUpdateAsset(r, UpdatePlatform.macosX64), x64);
      expect(selectUpdateAsset(r, UpdatePlatform.macosArm64), arm);
    });

    test('Android 取 apk，iOS 不返回资产', () {
      final r = releaseWith([apk, x64]);
      expect(selectUpdateAsset(r, UpdatePlatform.android), apk);
      expect(selectUpdateAsset(r, UpdatePlatform.ios), isNull);
    });

    test('缺少匹配架构返回 null', () {
      expect(
        selectUpdateAsset(releaseWith([arm]), UpdatePlatform.macosX64),
        isNull,
      );
    });
  });

  group('sha256', () {
    final bytes = Uint8List.fromList(utf8.encode('hello'));
    const hash = '2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824';

    test('校验一致（大小写不敏感）', () {
      expect(verifySha256(bytes, hash.toUpperCase()), isTrue);
    });

    test('篡改内容或非法 hash 均拒绝', () {
      expect(verifySha256(Uint8List.fromList(utf8.encode('hellp')), hash), isFalse);
      expect(verifySha256(bytes, 'abc'), isFalse);
      expect(verifySha256(bytes, null), isFalse);
      expect(verifySha256(Uint8List(0), hash), isFalse);
    });

    test('解析 SHA256SUMS.txt 兼容两种分隔符', () {
      final text = '$hash  a.apk\n${hash.toUpperCase()} *b.exe\n# comment\n';
      final parsed = parseSha256Sums(text);
      expect(parsed['a.apk'], hash);
      expect(parsed['b.exe'], hash);
    });
  });

  group('daily check', () {
    final now = DateTime(2026, 12, 4, 9, 30);

    test('今天未检测则检测', () {
      expect(
        shouldCheckForUpdate(lastCheckDate: '', now: now),
        isTrue,
      );
      expect(
        shouldCheckForUpdate(lastCheckDate: '2026-12-03', now: now),
        isTrue,
      );
    });

    test('今天已检测则跳过，手动检测强制通过', () {
      expect(
        shouldCheckForUpdate(lastCheckDate: '2026-12-04', now: now),
        isFalse,
      );
      expect(
        shouldCheckForUpdate(
          lastCheckDate: '2026-12-04',
          now: now,
          force: true,
        ),
        isTrue,
      );
    });

    test('UTC 时间按本地日期归档', () {
      final utc = DateTime.utc(2026, 12, 4, 23, 0);
      expect(updateDateKey(utc), utc.toLocal().toString().substring(0, 10));
    });
  });
}
