import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_localization/localization.dart';

import 'controller.dart';
import 'providers.dart';

/// 在首帧之后装配桌面外壳（窗口关闭拦截 + 菜单栏 / 托盘）。
///
/// 只放在 `main.dart` 的 `runApp` 里，不进入 `WordAtlasApp`：widget 测试
/// 直接 pump `WordAtlasApp`，不会触碰平台插件。
class DesktopShellBootstrap extends ConsumerStatefulWidget {
  const DesktopShellBootstrap({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<DesktopShellBootstrap> createState() =>
      _DesktopShellBootstrapState();
}

class _DesktopShellBootstrapState extends ConsumerState<DesktopShellBootstrap> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_start()));
  }

  Future<void> _start() async {
    // 桌面外壳只在 macOS / Windows 上装配；其它平台（Linux 调试、测试宿主）
    // 没有托盘插件实现，直接跳过。
    if (!Platform.isMacOS && !Platform.isWindows) return;
    try {
      await ref.read(desktopShellControllerProvider).start();
    } catch (error, stack) {
      // 托盘/窗口插件不可用时不影响主功能，退化为普通「关窗即退出」。
      debugPrint('desktop shell unavailable: $error\n$stack');
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// 语言切换后同步托盘菜单文案。
///
/// 必须放在 `TranslationProvider` 之下（`MaterialApp.builder` 里），
/// 这样 `context.t` 才是新语言；文案没变时不重复 setMenu。
class DesktopShellLocaleSync extends ConsumerStatefulWidget {
  const DesktopShellLocaleSync({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<DesktopShellLocaleSync> createState() =>
      _DesktopShellLocaleSyncState();
}

class _DesktopShellLocaleSyncState
    extends ConsumerState<DesktopShellLocaleSync> {
  TrayMenuLabels? _pushed;

  @override
  Widget build(BuildContext context) {
    final labels = trayMenuLabelsFrom(context.t);
    final controller = ref.read(desktopShellControllerProvider);
    if (controller.isStarted && labels != _pushed) {
      _pushed = labels;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(controller.updateLabels(labels));
      });
    }
    return widget.child;
  }
}
