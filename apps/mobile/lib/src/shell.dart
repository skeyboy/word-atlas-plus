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
