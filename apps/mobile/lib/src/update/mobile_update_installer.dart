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
    if (platform != UpdatePlatform.android) {
      await openStore();
      return UpdateInstallOutcome.openedStore;
    }

    // 权限判断与「授权后继续安装」都交给原生：
    // REQUEST_INSTALL_PACKAGES 是特殊权限，只能跳「安装未知应用」设置页，
    // 用户返回前台那一刻由 MainActivity.onResume 续装，Dart 侧无法感知该返回。
    final String? nativeOutcome;
    try {
      nativeOutcome = await _channel.invokeMethod<String>('installApk', filePath);
    } on MissingPluginException {
      // 通道未注册（异常产物或测试环境）：退回发布页让用户手动安装。
      await openStore();
      return UpdateInstallOutcome.openedStore;
    } on PlatformException {
      // 原生启动安装器失败：先确认是否只是缺权限，补开设置页再报权限不足。
      final granted = await _canRequestInstall();
      if (granted != true && await _openPermissionSettings()) {
        return UpdateInstallOutcome.needsPermission;
      }
      rethrow;
    }

    switch (nativeOutcome) {
      case 'needsPermission':
        // 原生已跳到设置页并记下待安装包；授权返回后会继续安装。
        return UpdateInstallOutcome.needsPermission;
      case 'store':
        await openStore();
        return UpdateInstallOutcome.openedStore;
      default:
        return UpdateInstallOutcome.needsRestart;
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

  Future<bool?> _canRequestInstall() async {
    try {
      return await _channel.invokeMethod<bool>('canRequestInstall');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Future<bool> _openPermissionSettings() async {
    try {
      await _channel.invokeMethod<void>('openInstallPermissionSettings');
      return true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
