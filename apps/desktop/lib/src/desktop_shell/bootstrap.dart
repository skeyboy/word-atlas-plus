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
/// 驱动方式：[LocaleSettings.getLocaleStream]（slang 单例的语言变化流）
/// 桥成 riverpod provider，`ref.listenManual` 订阅；收到切换事件后
/// postFrame 排一次推送（等 TranslationProvider 本帧重建完成，`context.t`
/// 才是新语言）。不在 build 里做副作用。
///
/// 必须放在 `TranslationProvider` 之下（`MaterialApp.builder` 里），
/// 这样 `context.t` 才是新语言；文案没变时不重复 setMenu。
final StreamProvider<AppLocale> _localeStreamProvider =
    StreamProvider<AppLocale>((ref) => LocaleSettings.getLocaleStream());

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
  bool _syncScheduled = false;

  @override
  void initState() {
    super.initState();
    // 语言切换主路径：slang 事件流 → 调度一次推送。
    // listenManual 挂在 State 生命周期内，无需手动取消。
    ref.listenManual(_localeStreamProvider, (_, __) => _scheduleSync());
    // 兜底：控制器在首帧后的 postFrame 里才异步 start，就绪后补推一次文案。
    WidgetsBinding.instance.addPostFrameCallback((_) => _scheduleSync());
  }

  /// 同一帧内的多次触发（连续 rebuild / 流事件）只排一个 postFrame 回调，
  /// 避免重复排队；推送本身再用 [_pushed] 做幂等守卫。
  void _scheduleSync() {
    if (_syncScheduled) return;
    _syncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncScheduled = false;
      unawaited(_pushLabels());
    });
  }

  Future<void> _pushLabels() async {
    if (!mounted) return;
    final controller = ref.read(desktopShellControllerProvider);
    if (!controller.isStarted) return;
    final labels = trayMenuLabelsFrom(context.t);
    if (labels == _pushed) return;
    _pushed = labels;
    await controller.updateLabels(labels);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
