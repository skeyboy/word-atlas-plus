import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_localization/localization.dart';

import '../router.dart';
import 'controller.dart';
import 'plugin_adapters.dart';
import 'ports.dart';

/// macOS 菜单栏用模板图（纯黑 + alpha，随菜单栏明暗自动反色）；
/// Windows 托盘用彩色小图。
const String _templateIconAsset = 'assets/tray/tray_template.png';
const String _colorIconAsset = 'assets/tray/tray_32.png';

/// 端口默认实现。测试通过 `ProviderScope.overrides` 换成 fake。
final Provider<WindowPort> windowPortProvider = Provider<WindowPort>(
  (ref) => WindowManagerWindowPort(),
);

final Provider<TrayPort> trayPortProvider = Provider<TrayPort>(
  (ref) => TrayManagerTrayPort(),
);

/// 从 slang 取菜单文案。放在 provider 层，控制器本身不依赖 localization。
TrayMenuLabels trayMenuLabelsFrom(Translations translations) => TrayMenuLabels(
  open: translations.tray.open,
  today: translations.tray.today,
  atlas: translations.tray.atlas,
  quit: translations.tray.quit,
);

final Provider<DesktopShellController> desktopShellControllerProvider =
    Provider<DesktopShellController>((ref) {
      final isMacOS = Platform.isMacOS;
      return DesktopShellController(
        router: ref.watch(appRouterProvider),
        window: ref.watch(windowPortProvider),
        tray: ref.watch(trayPortProvider),
        labels: trayMenuLabelsFrom(t),
        iconAsset: isMacOS ? _templateIconAsset : _colorIconAsset,
        iconIsTemplate: isMacOS,
      );
    });
