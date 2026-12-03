import 'package:flutter/widgets.dart';

import 'i18n/strings.g.dart';

/// 支持的语言列表，与 slang 的 [AppLocale] 同源（base locale 排在最前）。
///
/// 宿主把它直接交给 `MaterialApp.supportedLocales`，将来新增语种只需改
/// `slang.yaml` / json，不必再改宿主。
final List<Locale> supportedAppLocales =
    List<Locale>.unmodifiable(AppLocale.values.map((e) => Locale(e.languageCode)));

/// 设置里的语言档位 → `MaterialApp.locale`。
///
/// `system` 等未知档位返回 null，交给 Flutter 按设备语言与
/// [supportedAppLocales] 解析。
Locale? materialLocaleOf(String value) {
  for (final locale in AppLocale.values) {
    if (locale.languageCode == value) return Locale(locale.languageCode);
  }
  return null;
}

/// 在子树构建前把设置里的语言档位同步到 slang 单例。
///
/// slang 4.19 的 [TranslationProvider] 不接受 `locale` 参数，切换语言只能通过
/// `LocaleSettings` 驱动：它在首次构建时用 `currentTranslations` 初始化，
/// 之后依靠 `updateProviderState` 重建。因此本组件必须位于
/// [TranslationProvider] **之上**，并在同步完成前不渲染子树：
///
/// 1. 非 base 语言（en）是 deferred library，`setLocaleSync` 会抛
///    `_DeferredNotLoadedError`，只能用异步的 `setLocale`；
/// 2. 等待加载的这段时间渲染空盒子，避免先渲染一帧中文再跳英文；
/// 3. 运行期切换只更新全局单例，不重建 `MaterialApp` / `routerConfig`，
///    导航栈、tab 与滚动位置不受影响。
class AppLocaleScope extends StatefulWidget {
  const AppLocaleScope({
    super.key,
    required this.locale,
    required this.child,
  });

  /// 语言档位：`system` 跟随系统，其余取 [AppLocale] 的 languageCode。
  final String locale;

  final Widget child;

  @override
  State<AppLocaleScope> createState() => _AppLocaleScopeState();
}

class _AppLocaleScopeState extends State<AppLocaleScope> {
  /// 最近一次请求同步的档位；用于丢弃过期的异步结果。
  String? _pending;

  /// 首次同步是否完成。完成后即使再次切语言也不隐藏界面。
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _sync(widget.locale);
  }

  @override
  void didUpdateWidget(covariant AppLocaleScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.locale != widget.locale) _sync(widget.locale);
  }

  Future<void> _sync(String value) async {
    _pending = value;
    var matched = false;
    for (final locale in AppLocale.values) {
      if (locale.languageCode == value) {
        matched = true;
        // 显式语言：停止跟随系统语言变化。
        await LocaleSettings.setLocale(locale, listenToDeviceLocale: false);
        break;
      }
    }
    if (!matched) {
      // system（或未知档位）：交给设备语言解析，并持续跟随系统变化。
      await LocaleSettings.useDeviceLocale();
    }
    // 期间又切了别的语言或组件已销毁：交给最新一次同步。
    if (!mounted || _pending != value || _ready) return;
    setState(() => _ready = true);
  }

  @override
  Widget build(BuildContext context) =>
      _ready ? widget.child : const SizedBox.shrink();
}
