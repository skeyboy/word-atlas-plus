import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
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
    // request() 在多数机型上直接返回 denied，必须先引导到「安装未知应用」设置页。
    var status = await Permission.requestInstallPackages.status;
    if (!status.isGranted) {
      status = await Permission.requestInstallPackages.request();
    }
    if (!status.isGranted) {
      await openAppSettings();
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
