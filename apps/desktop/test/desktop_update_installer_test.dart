import 'dart:io';

import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_desktop/src/update/desktop_update_installer.dart';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('macosPlatformFromUname', () {
    test('arm64 / aarch64 映射到 Apple Silicon', () {
      expect(macosPlatformFromUname('arm64\n'), UpdatePlatform.macosArm64);
      expect(macosPlatformFromUname('aarch64\n'), UpdatePlatform.macosArm64);
      expect(macosPlatformFromUname(' ARM64 '), UpdatePlatform.macosArm64);
    });

    test('x86_64 与未知输出回落到 x64', () {
      expect(macosPlatformFromUname('x86_64\n'), UpdatePlatform.macosX64);
      expect(macosPlatformFromUname('i386'), UpdatePlatform.macosX64);
      expect(macosPlatformFromUname(null), UpdatePlatform.macosX64);
      expect(macosPlatformFromUname(42), UpdatePlatform.macosX64);
    });
  });

  group('windowsInstallScript', () {
    final script = windowsInstallScript(
      installerPath: r'C:\Temp\update-setup.exe',
      executablePath: r'C:\Program Files\Word Atlas\word_atlas_desktop.exe',
    );

    test('脚本延迟结束旧进程再静默安装', () {
      expect(script, contains('taskkill /F /IM word_atlas_desktop.exe'));
      expect(script, contains('/VERYSILENT'));
      expect(script, contains('/NORESTART'));
      expect(script, contains('/CLOSEAPPLICATIONS'));
    });

    test('安装后拉起新版本，保留应用进程占位', () {
      expect(
        script,
        contains(r'start "" "C:\Program Files\Word Atlas\word_atlas_desktop.exe"'),
      );
      expect(script, contains(r'"C:\Temp\update-setup.exe"'));
      expect(script, contains('timeout /t 3'));
    });

    test('进程名可覆盖，便于灰度/多产品共存', () {
      final custom = windowsInstallScript(
        installerPath: 'a.exe',
        executablePath: 'b.exe',
        processName: 'other.exe',
      );
      expect(custom, contains('taskkill /F /IM other.exe'));
      expect(custom, isNot(contains('word_atlas_desktop.exe')));
    });
  });

  group('DesktopUpdateInstaller Windows 安装', () {
    test('以 detached 模式启动脚本并立即返回 needsRestart', () async {
      final calls = <(String, List<String>, ProcessStartMode)>[];
      final installer = DesktopUpdateInstaller(UpdatePlatform.windows)
        ..processStartOverride = (exe, args, mode) async {
          calls.add((exe, args, mode));
        }
        ..tempDirectoryOverride = () async => Directory.systemTemp;

      final outcome = await installer.install(
        r'C:\Temp\setup.exe',
        const UpdateRelease(version: '1.0.0-rc.1'),
      );

      expect(outcome, UpdateInstallOutcome.needsRestart);
      expect(calls, hasLength(1));
      expect(calls.single.$1, 'cmd');
      expect(calls.single.$2.first, '/c');
      expect(calls.single.$2.last, endsWith('word-atlas-update.cmd'));
      expect(calls.single.$3, ProcessStartMode.detached);
    });
  });
}
