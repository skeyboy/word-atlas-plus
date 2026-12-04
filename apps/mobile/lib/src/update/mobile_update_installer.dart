import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:word_atlas_core/core.dart';

const String kReleasesUrl = 'https://github.com/skeyboy/word-atlas-plus/releases';

/// 移动端安装器：Android 走系统安装器，iOS 只引导到发布页 / App Store。
class MobileUpdateInstaller implements UpdateInstaller {
  const MobileUpdateInstaller(this.platform);

  final UpdatePlatform platform;

  static const MethodChannel _channel = MethodChannel('word_atlas/update');

  @override
  Future<UpdateInstallOutcome> install(
    String filePath,
    UpdateRelease release,
  ) async {
    if (platform == UpdatePlatform.ios) {
      await openStore();
      return UpdateInstallOutcome.openedStore;
    }
    if (platform != UpdatePlatform.android) {
      await openStore();
      return UpdateInstallOutcome.openedStore;
    }

    // REQUEST_INSTALL_PACKAGES 是特殊权限，不会弹系统运行时对话框：
    // 只能查询状态并跳转本应用的「安装未知应用」设置页（原生实现，
    // 不引 permission_handler——其 SDK 37 要求会破坏 CI 构建）。
    bool? granted;
    try {
      granted = await _channel.invokeMethod<bool>('canRequestInstall');
    } on PlatformException {
      granted = null;
    } on MissingPluginException {
      granted = null;
    }
    if (granted != true) {
      try {
        await _channel.invokeMethod<void>('openInstallPermissionSettings');
      } on PlatformException {
        // 个别 ROM 不支持该 action 时退回发布页，让用户手动安装新版。
        await openStore();
        return UpdateInstallOutcome.openedStore;
      }
      return UpdateInstallOutcome.needsPermission;
    }

    // 通过 MethodChannel 交给原生 FileProvider 生成 content:// URI，
    // 避免 Android 7+ 的 FileUriExposedException。
    await _channel.invokeMethod<void>('installApk', filePath);
    return UpdateInstallOutcome.needsRestart;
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
