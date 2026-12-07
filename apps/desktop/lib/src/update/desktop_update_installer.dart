import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:word_atlas_core/core.dart';

const String kReleasesUrl = 'https://github.com/skeyboy/word-atlas-plus/releases';
const String kWindowsProcessName = 'word_atlas_desktop.exe';

/// 探测桌面平台与 macOS 架构。
///
/// Windows 用 exe 安装包；macOS 需要区分 x64 / arm64 才能选对 dmg。
/// `uname -m` 在 Apple Silicon 上返回 arm64， Intel 上返回 x86_64。
Future<UpdatePlatform> detectDesktopUpdatePlatform() async {
  if (Platform.isWindows) return UpdatePlatform.windows;
  if (Platform.isMacOS) {
    try {
      final result = await Process.run('uname', const <String>['-m']);
      return macosPlatformFromUname(result.stdout as String);
    } on Object {
      // 探测失败按 Intel 处理：x64 dmg 在 Apple Silicon 上仍可通过 Rosetta 运行。
    }
    return UpdatePlatform.macosX64;
  }
  // 桌面端只构建 Windows / macOS；其余平台没有可安装包。
  return UpdatePlatform.ios;
}

/// `uname -m` 输出 → macOS 更新平台，抽成纯函数便于回归测试。
UpdatePlatform macosPlatformFromUname(Object? stdout) {
  final arch = (stdout is String ? stdout : '').trim().toLowerCase();
  if (arch == 'arm64' || arch == 'aarch64') return UpdatePlatform.macosArm64;
  return UpdatePlatform.macosX64;
}

/// Windows 延迟安装脚本：先给 UI 留时间显示提示，结束旧进程后静默安装并拉起新版。
///
/// 必须在脱离父进程的 cmd 里执行，不能在应用进程内 `Process.run` 同步等待：
/// Inno Setup 的 `/CLOSEAPPLICATIONS` 会关闭正在运行的应用（也就是调用方自己），
/// 阻塞等待会被杀死，`needsRestart` 提示弹不出来。这里由脚本主动结束旧进程，
/// 应用侧只需启动脚本后立即返回，职责单一、无竞态。
String windowsInstallScript({
  required String installerPath,
  required String executablePath,
  String processName = kWindowsProcessName,
}) {
  return '@echo off\r\n'
      'timeout /t 3 /nobreak >NUL\r\n'
      'taskkill /F /IM $processName >NUL 2>&1\r\n'
      'timeout /t 1 /nobreak >NUL\r\n'
      '"$installerPath" /VERYSILENT /NORESTART /CLOSEAPPLICATIONS\r\n'
      'start "" "$executablePath"\r\n';
}

/// 启动脱离父进程的脚本；测试可替换以断言参数而不真的 spawn。
typedef ProcessStarter = Future<void> Function(
  String executable,
  List<String> args,
  ProcessStartMode mode,
);

/// 桌面端安装器。
///
/// Windows：[install] 只写一个延迟脚本并以 detached 模式启动后立即返回
/// `needsRestart`；脚本负责结束旧进程→静默安装→拉起新版，全程不阻塞 UI。
/// macOS：不自动挂载/复制未签名 dmg，交给 Finder 与 Gatekeeper。
class DesktopUpdateInstaller implements UpdateInstaller {
  DesktopUpdateInstaller(this.platform);

  final UpdatePlatform platform;

  /// 测试钩子：断言脚本进程以 detached 启动，而不真的 spawn。
  ProcessStarter? processStartOverride;

  /// 测试钩子：替换临时目录。
  Future<Directory> Function()? tempDirectoryOverride;

  static Future<void> _startDetached(
    String executable,
    List<String> args,
    ProcessStartMode mode,
  ) async {
    await Process.start(
      executable,
      args,
      mode: mode,
      runInShell: false,
    );
  }

  @override
  Future<UpdateInstallOutcome> install(
    String filePath,
    UpdateRelease release,
  ) async {
    switch (platform) {
      case UpdatePlatform.windows:
        final dir = tempDirectoryOverride == null
            ? await getTemporaryDirectory()
            : await tempDirectoryOverride!();
        final script = File(
          '${dir.path}${Platform.pathSeparator}word-atlas-update.cmd',
        );
        await script.writeAsString(
          windowsInstallScript(
            installerPath: filePath,
            executablePath: Platform.resolvedExecutable,
          ),
        );
        final start = processStartOverride ?? _startDetached;
        await start('cmd', <String>['/c', script.path], ProcessStartMode.detached);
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
