import 'package:auto_route/auto_route.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'routes.dart';

@RoutePage()
class MainShell extends StatefulWidget implements AutoRouteWrapper {
  const MainShell({super.key});

  @override
  Widget wrappedRoute(BuildContext context) => this;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  static const _icons = [
    Icons.today,
    Icons.auto_stories,
    Icons.menu_book,
    Icons.keyboard,
    Icons.person,
  ];

  /// 显式持有焦点节点：不能依赖 `FocusableActionDetector(autofocus: true)`
  /// 与子页面 FocusScope 的挂载顺序抢焦点。
  final FocusNode _shortcutFocusNode = FocusNode(debugLabel: 'desktop-shell-shortcuts');

  bool _collapsed = false;

  @override
  void initState() {
    super.initState();
    // 子 tab 页在首帧后才挂载自己的 FocusScope（auto_route 的路由 scope、
    // 搜索框等）。autofocus 在同一帧里被后来者覆盖时，快捷键焦点会落空，
    // 表现就是「点了侧栏/切了 tab 之后快捷键全失效」。首帧后补一次请求；
    // 已经有输入框聚焦时不抢，避免打断输入。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || isEditableTextFocused()) return;
      _shortcutFocusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _shortcutFocusNode.dispose();
    super.dispose();
  }

  void _toggleCollapsed() {
    if (!mounted) return;
    setState(() => _collapsed = !_collapsed);
  }

  @override
  Widget build(BuildContext context) {
    return AutoTabsRouter(
      // 返回键语义：非首页 tab 先回「今日」，在「今日」再按一次才交给上层
      // （mobile 退出 / desktop 交给系统）。auto_route 的 homeIndex 就是为此
      // 设计的：没有它时，从今日跳到图鉴 tab 后返回键无法回到来源页。
      // 与 feature_today 的 openAtlasTab（navigatePath 复用 shell）配合，
      // 保证「跳过去一次返回即回到进入前的页面」。
      homeIndex: 0,
      routes: const [
        TodayRoute(),
        AtlasRoute(),
        ReadRoute(),
        PracticeRoute(),
        MeRoute(),
      ],
      builder: (context, child) {
        final tabs = AutoTabsRouter.of(context);
        final t = Translations.of(context);
        final labels = [
          t.nav.today,
          t.nav.atlas,
          t.nav.read,
          t.nav.practice,
          t.nav.me,
        ];
        final screen = Responsive.of(context);
        final collapsed = screen == ScreenSize.compact || _collapsed;
        final platform = desktopShortcutPlatformOf(defaultTargetPlatform);
        final toggleLabel = toggleSidebarShortcutLabel(platform);
        final tabsLabel = tabShortcutLabel(platform, count: labels.length);

        return Scaffold(
          body: FocusableActionDetector(
            focusNode: _shortcutFocusNode,
            autofocus: true,
            shortcuts: desktopShortcutsFor(platform, tabCount: labels.length),
            actions: desktopShortcutActions(
              onSelectTab: tabs.setActiveIndex,
              onToggleSidebar: _toggleCollapsed,
            ),
            child: Row(
              children: [
                _DesktopSidebar(
                  collapsed: collapsed,
                  canToggle: screen != ScreenSize.compact,
                  appName: t.appName,
                  tagline: t.tagline,
                  labels: labels,
                  icons: _icons,
                  activeIndex: tabs.activeIndex,
                  onDestinationSelected: tabs.setActiveIndex,
                  onToggleCollapsed: _toggleCollapsed,
                  expandTooltip: t.desktop.expandSidebar.replaceAll('{shortcut}', toggleLabel),
                  collapseTooltip: t.desktop.collapseSidebar.replaceAll('{shortcut}', toggleLabel),
                  footerHint: t.desktop.sidebarHint
                      .replaceAll('{tabs}', tabsLabel)
                      .replaceAll('{toggle}', toggleLabel),
                ),
                const VerticalDivider(width: 1),
                Expanded(
                  child: ContentWidth(maxWidth: 1440, child: child),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 桌面端快捷键的平台分叉。
///
/// Windows 的 Win(Meta) 键被系统保留（Win+1 切任务栏、Win+B 开通知中心），
/// Alt+数字 会触发窗口菜单助记键；两者都无法稳定到达 Flutter 层。
/// macOS 以 Command(Meta) 为主键，Control 只作为切 tab 的兼容副键
/// （数字键与 SDK 默认编辑快捷键无冲突；Ctrl+B 不能注册，见下）。
enum DesktopShortcutPlatform { macOS, windows }

/// 只按 `defaultTargetPlatform` 决定平台；未知平台按 Windows 处理（主键 Ctrl）。
DesktopShortcutPlatform desktopShortcutPlatformOf(TargetPlatform platform) =>
    platform == TargetPlatform.macOS
        ? DesktopShortcutPlatform.macOS
        : DesktopShortcutPlatform.windows;

/// 展示用键位文案：macOS `⌘1–5` / `⌘B`，Windows `Ctrl+1–5` / `Ctrl+B`。
String tabShortcutLabel(DesktopShortcutPlatform platform, {required int count}) =>
    switch (platform) {
      DesktopShortcutPlatform.macOS => '⌘1–$count',
      DesktopShortcutPlatform.windows => 'Ctrl+1–$count',
    };

String toggleSidebarShortcutLabel(DesktopShortcutPlatform platform) =>
    switch (platform) {
      DesktopShortcutPlatform.macOS => '⌘B',
      DesktopShortcutPlatform.windows => 'Ctrl+B',
    };

/// 切 tab 的显式绑定：每个下标一组，副键只保留不与系统冲突的 Control(macOS)。
List<List<LogicalKeySet>> tabShortcutGroupsFor(
  DesktopShortcutPlatform platform, {
  required int tabCount,
}) {
  final modifiers = switch (platform) {
    DesktopShortcutPlatform.macOS => const [
      LogicalKeyboardKey.meta,
      LogicalKeyboardKey.control,
    ],
    DesktopShortcutPlatform.windows => const [LogicalKeyboardKey.control],
  };
  return [
    for (var i = 0; i < tabCount && i < _digitKeys.length; i++)
      [for (final modifier in modifiers) LogicalKeySet(modifier, _digitKeys[i])],
  ];
}

/// 展平的切 tab 绑定，便于单测逐项断言键位。
List<LogicalKeySet> tabShortcutActivatorsFor(
  DesktopShortcutPlatform platform, {
  required int tabCount,
}) =>
    tabShortcutGroupsFor(platform, tabCount: tabCount)
        .expand((group) => group)
        .toList();

/// 侧栏折叠的显式绑定。Alt+S 是 Windows 的历史兼容键，Alt+数字不再注册。
///
/// macOS 只保留 ⌘B：Flutter SDK 在 macOS 上把 Ctrl+B 映射为文本编辑的
/// 光标左移（ExtendSelectionByCharacterIntent），本 shell 的 Shortcuts 离
/// 焦点更近，注册 Ctrl+B 会把它吞掉，导致输入框内光标无法左移。
List<LogicalKeySet> toggleSidebarShortcutActivatorsFor(
  DesktopShortcutPlatform platform,
) =>
    switch (platform) {
      DesktopShortcutPlatform.macOS => [
        LogicalKeySet(LogicalKeyboardKey.meta, LogicalKeyboardKey.keyB),
      ],
      DesktopShortcutPlatform.windows => [
        LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.keyB),
        LogicalKeySet(LogicalKeyboardKey.alt, LogicalKeyboardKey.keyS),
      ],
    };

/// 供 `FocusableActionDetector.shortcuts` 使用；与展示文案一一对应。
Map<ShortcutActivator, Intent> desktopShortcutsFor(
  DesktopShortcutPlatform platform, {
  required int tabCount,
}) {
  final result = <ShortcutActivator, Intent>{};
  final groups = tabShortcutGroupsFor(platform, tabCount: tabCount);
  for (var i = 0; i < groups.length; i++) {
    for (final key in groups[i]) {
      result[key] = SelectTabIntent(i);
    }
  }
  for (final key in toggleSidebarShortcutActivatorsFor(platform)) {
    result[key] = const ToggleSidebarIntent();
  }
  return result;
}

const _digitKeys = <LogicalKeyboardKey>[
  LogicalKeyboardKey.digit1,
  LogicalKeyboardKey.digit2,
  LogicalKeyboardKey.digit3,
  LogicalKeyboardKey.digit4,
  LogicalKeyboardKey.digit5,
];

class SelectTabIntent extends Intent {
  const SelectTabIntent(this.index);
  final int index;
}

class ToggleSidebarIntent extends Intent {
  const ToggleSidebarIntent();
}

/// 真正的动作分派：切 tab / 折叠侧栏都经这里，测试可直接复用同一份 actions。
///
/// 返回 `true` 表示动作已执行；输入框聚焦时返回 null，不执行任何动作。
Map<Type, Action<Intent>> desktopShortcutActions({
  required ValueChanged<int> onSelectTab,
  required VoidCallback onToggleSidebar,
}) =>
    <Type, Action<Intent>>{
      SelectTabIntent: CallbackAction<SelectTabIntent>(onInvoke: (intent) {
        if (isEditableTextFocused()) return null;
        onSelectTab(intent.index);
        return true;
      }),
      ToggleSidebarIntent: CallbackAction<ToggleSidebarIntent>(onInvoke: (_) {
        if (isEditableTextFocused()) return null;
        onToggleSidebar();
        return true;
      }),
    };

/// 输入框聚焦时不响应全局快捷键，避免抢占搜索/批注等输入。
///
/// primaryFocus 落在 EditableText 或其后代时视为正在输入。
bool isEditableTextFocused() {
  final focused = FocusManager.instance.primaryFocus?.context;
  return focused != null &&
      (focused.widget is EditableText ||
          focused.findAncestorWidgetOfExactType<EditableText>() != null);
}

/// PC 端真正的侧边栏：品牌头部 + 分隔线 + 导航区 + 底部工具区。
class _DesktopSidebar extends StatelessWidget {
  const _DesktopSidebar({
    required this.collapsed,
    required this.canToggle,
    required this.appName,
    required this.tagline,
    required this.labels,
    required this.icons,
    required this.activeIndex,
    required this.onDestinationSelected,
    required this.onToggleCollapsed,
    required this.expandTooltip,
    required this.collapseTooltip,
    required this.footerHint,
  });

  final bool collapsed;
  final bool canToggle;
  final String appName;
  final String tagline;
  final List<String> labels;
  final List<IconData> icons;
  final int activeIndex;
  final ValueChanged<int> onDestinationSelected;
  final VoidCallback onToggleCollapsed;
  final String expandTooltip;
  final String collapseTooltip;
  final String footerHint;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final toggleTooltip = collapsed ? expandTooltip : collapseTooltip;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      width: collapsed ? 72 : 220,
      // 与 mobile NavigationBar 的 backgroundColor(palette.card) 取同一令牌：
      // AppTheme 构建 ColorScheme 时把 palette.card 写入 surfaceContainerHighest。
      color: cs.surfaceContainerHighest,
      child: Column(
        mainAxisSize: MainAxisSize.max,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _BrandHeader(collapsed: collapsed, appName: appName, tagline: tagline),
          Divider(height: 1, color: cs.outlineVariant),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 12),
              itemCount: labels.length,
              itemBuilder: (context, i) => _NavItem(
                collapsed: collapsed,
                selected: i == activeIndex,
                icon: icons[i],
                label: labels[i],
                onTap: () => onDestinationSelected(i),
              ),
            ),
          ),
          Divider(height: 1, color: cs.outlineVariant),
          _Footer(
            collapsed: collapsed,
            canToggle: canToggle,
            tooltip: toggleTooltip,
            hint: footerHint,
            onToggle: onToggleCollapsed,
          ),
        ],
      ),
    );
  }
}

class _BrandHeader extends StatelessWidget {
  const _BrandHeader({required this.collapsed, required this.appName, required this.tagline});

  final bool collapsed;
  final String appName;
  final String tagline;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Container(
      height: 76,
      padding: EdgeInsets.symmetric(horizontal: collapsed ? 0 : 18),
      alignment: collapsed ? Alignment.center : Alignment.centerLeft,
      child: Row(
        mainAxisSize: collapsed ? MainAxisSize.min : MainAxisSize.max,
        mainAxisAlignment: collapsed ? MainAxisAlignment.center : MainAxisAlignment.start,
        children: [
          Icon(Icons.auto_awesome_rounded, color: cs.primary, size: 30),
          if (!collapsed) ...[
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(appName, style: tt.titleMedium?.copyWith(color: cs.primary), overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  Text(tagline, style: tt.bodySmall, overflow: TextOverflow.ellipsis, maxLines: 1),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.collapsed,
    required this.selected,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final bool collapsed;
  final bool selected;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    // palette.accentSoft 在 AppTheme 中写入 navigationBarTheme.indicatorColor；
    // 取同一令牌让桌面选中态与 mobile NavigationBar 指示器一致。
    final indicator = theme.navigationBarTheme.indicatorColor ?? cs.secondaryContainer;
    final foreground = selected ? cs.onSurface : cs.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
      child: Tooltip(
        message: label,
        child: Material(
          color: selected ? indicator : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: Container(
              height: 46,
              padding: EdgeInsets.symmetric(horizontal: collapsed ? 0 : 14),
              alignment: collapsed ? Alignment.center : Alignment.centerLeft,
              child: Row(
                mainAxisSize: collapsed ? MainAxisSize.min : MainAxisSize.max,
                mainAxisAlignment: collapsed ? MainAxisAlignment.center : MainAxisAlignment.start,
                children: [
                  Icon(icon, color: foreground, size: 22),
                  if (!collapsed) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        label,
                        style: theme.textTheme.labelLarge?.copyWith(color: foreground),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({
    required this.collapsed,
    required this.canToggle,
    required this.tooltip,
    required this.hint,
    required this.onToggle,
  });

  final bool collapsed;
  final bool canToggle;
  final String tooltip;
  final String hint;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: collapsed
          ? Center(
              child: Tooltip(
                message: tooltip,
                child: IconButton(
                  icon: Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
                  onPressed: canToggle ? onToggle : null,
                ),
              ),
            )
          : Row(
              children: [
                Tooltip(
                  message: tooltip,
                  child: IconButton(
                    icon: Icon(Icons.chevron_left, color: cs.onSurfaceVariant),
                    onPressed: onToggle,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    hint,
                    style: tt.bodySmall,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                ),
              ],
            ),
    );
  }
}
