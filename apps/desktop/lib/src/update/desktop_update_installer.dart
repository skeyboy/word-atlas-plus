import 'dart:io';

import 'package:url_launcher/url_launcher.dart';
import 'package:word_atlas_core/core.dart';

const String kReleasesUrl = 'https://github.com/skeyboy/word-atlas-plus/releases';

/// 探测桌面平台与 macOS 架构。
///
/// Windows 用 exe 安装包；macOS 需要区分 x64 / arm64 才能选对 dmg。
/// `uname -m` 在 Apple Silicon 上返回 arm64， Intel 上返回 x86_64。
Future<UpdatePlatform> detectDesktopUpdatePlatform() async {
  if (Platform.isWindows) return UpdatePlatform.windows;
  if (Platform.isMacOS) {
    try {
      final result = await Process.run('uname', const <String>['-m']);
      final arch = (result.stdout as String).trim().toLowerCase();
      if (arch == 'arm64' || arch == 'aarch64') {
        return UpdatePlatform.macosArm64;
      }
    } on Object {
      // 探测失败按 Intel 处理：x64 dmg 在 Apple Silicon 上仍可通过 Rosetta 运行。
    }
    return UpdatePlatform.macosX64;
  }
  // 桌面端只构建 Windows / macOS；其余平台没有可安装包。
  return UpdatePlatform.ios;
}

/// 桌面端安装器。
///
/// Windows：Inno Setup 安装包使用静默参数；UAC 由系统弹窗，不能绕过。
/// macOS：不自动挂载/复制未签名 dmg，交给 Finder 与 Gatekeeper。
class DesktopUpdateInstaller implements UpdateInstaller {
  const DesktopUpdateInstaller(this.platform);

  final UpdatePlatform platform;

  @override
  Future<UpdateInstallOutcome> install(
    String filePath,
    UpdateRelease release,
  ) async {
    switch (platform) {
      case UpdatePlatform.windows:
        final result = await Process.run(
          filePath,
          const <String>['/VERYSILENT', '/NORESTART', '/CLOSEAPPLICATIONS'],
          runInShell: false,
        );
        if (result.exitCode != 0) {
          throw StateError('安装程序退出码 ${result.exitCode}');
        }
        // [Run] 段带 skipifsilent，静默安装不会自动拉起应用，由 UI 提示重启。
        return UpdateInstallOutcome.needsRestart;
      case UpdatePlatform.macosX64:
      case UpdatePlatform.macosArm64:
        final uri = Uri.file(filePath);
        if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
          throw StateError('无法打开下载的 dmg');
        }
        return UpdateInstallOutcome.needsRestart;
      default:
        await openStore();
        return UpdateInstallOutcome.openedStore;
    }
  }

  @override
  Future<void> openStore() async {
    if (!await launchUrl(
      Uri.parse(kReleasesUrl),
      mode: LaunchMode.externalApplication,
    )) {
      throw StateError('无法打开发布页');
    }
  }
}
