import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'routes.dart';

@RoutePage()
class MainShell extends StatelessWidget implements AutoRouteWrapper {
  const MainShell({super.key});

  @override
  Widget wrappedRoute(BuildContext context) => this;

  static const _destinations = <IconData>[
    Icons.today,
    Icons.auto_stories,
    Icons.menu_book,
    Icons.keyboard,
    Icons.person,
  ];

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
        return Scaffold(
          // LearnRoute 是 /learn 独立全屏路由，push 时整体覆盖本 shell，
          // 底栏随之隐藏、pop 后自动恢复，无需在此额外处理。
          // 平板/横屏仍以 tabbar 为主，仅约束内容宽度避免拉伸。
          body: ContentWidth(child: child),
          bottomNavigationBar: NavigationBar(
            height: 64,
            // NavigationBar 内部已用 SafeArea 处理底部安全区；
            // 这里让其读取 viewPadding，等价于 CSS env(safe-area-inset-bottom)，
            // 避免在外部重复叠加 padding 导致安全区高度翻倍。
            maintainBottomViewPadding: true,
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
            selectedIndex: tabs.activeIndex,
            onDestinationSelected: tabs.setActiveIndex,
            destinations: [
              for (var i = 0; i < labels.length; i++)
                NavigationDestination(
                  icon: Icon(_destinations[i]),
                  label: labels[i],
                ),
            ],
          ),
        );
      },
    );
  }
}
