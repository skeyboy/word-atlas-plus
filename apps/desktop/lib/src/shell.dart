import 'package:auto_route/auto_route.dart';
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

  static const _digitKeys = [
    LogicalKeyboardKey.digit1,
    LogicalKeyboardKey.digit2,
    LogicalKeyboardKey.digit3,
    LogicalKeyboardKey.digit4,
    LogicalKeyboardKey.digit5,
  ];

  bool _collapsed = false;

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

        return Scaffold(
          body: FocusableActionDetector(
            autofocus: true,
            shortcuts: {
              for (var i = 0; i < labels.length; i++) ...{
                LogicalKeySet(LogicalKeyboardKey.alt, _digitKeys[i]): _SelectTabIntent(i),
                LogicalKeySet(LogicalKeyboardKey.control, _digitKeys[i]): _SelectTabIntent(i),
                LogicalKeySet(LogicalKeyboardKey.meta, _digitKeys[i]): _SelectTabIntent(i),
              },
              LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.keyB): const _ToggleSidebarIntent(),
              LogicalKeySet(LogicalKeyboardKey.meta, LogicalKeyboardKey.keyB): const _ToggleSidebarIntent(),
              LogicalKeySet(LogicalKeyboardKey.alt, LogicalKeyboardKey.keyS): const _ToggleSidebarIntent(),
            },
            actions: {
              _SelectTabIntent: CallbackAction<_SelectTabIntent>(
                onInvoke: (intent) {
                  if (_isEditableFocused()) return null;
                  tabs.setActiveIndex(intent.index);
                  return null;
                },
              ),
              _ToggleSidebarIntent: CallbackAction<_ToggleSidebarIntent>(
                onInvoke: (_) {
                  if (_isEditableFocused()) return null;
                  _toggleCollapsed();
                  return null;
                },
              ),
            },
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

class _SelectTabIntent extends Intent {
  const _SelectTabIntent(this.index);
  final int index;
}

class _ToggleSidebarIntent extends Intent {
  const _ToggleSidebarIntent();
}

/// 输入框聚焦时不响应全局快捷键，避免抢占搜索/批注等输入。
///
/// 与 `feature_books` 的按键处理保持同一判定：primaryFocus 落在 EditableText
/// 或其后代（即找到 EditableText 祖先）时视为正在输入。
bool _isEditableFocused() {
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

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isZh = Localizations.localeOf(context).languageCode == 'zh';
    final toggleTooltip = collapsed
        ? (isZh ? '展开侧栏 · Ctrl/⌘+B' : 'Expand sidebar · Ctrl/⌘+B')
        : (isZh ? '收起侧栏 · Ctrl/⌘+B' : 'Collapse sidebar · Ctrl/⌘+B');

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
            isZh: isZh,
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
    required this.isZh,
    required this.onToggle,
  });

  final bool collapsed;
  final bool canToggle;
  final String tooltip;
  final bool isZh;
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
                    isZh ? 'Ctrl/⌘+1–5 · Ctrl+B 折叠' : 'Ctrl/⌘+1–5 · Ctrl+B collapse',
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
