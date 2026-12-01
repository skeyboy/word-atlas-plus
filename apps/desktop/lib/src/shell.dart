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

  static const _destinations = [Icons.today, Icons.auto_stories, Icons.blur_on, Icons.keyboard, Icons.person];

  @override
  Widget build(BuildContext context) {
    return AutoTabsRouter(
      routes: const [
        TodayRoute(),
        AtlasRoute(),
        GalaxyRoute(),
        PracticeRoute(),
        MeRoute(),
      ],
      builder: (context, child) {
        final tabs = AutoTabsRouter.of(context);
        final t = Translations.of(context);
        final labels = [t.nav.today, t.nav.atlas, t.nav.galaxy, t.nav.practice, t.nav.me];
        return Scaffold(
          body: Responsive(
            compact: child,
            medium: _withRail(tabs, labels, child),
            expanded: _withRail(tabs, labels, child),
          ),
          bottomNavigationBar: Responsive(
            compact: NavigationBar(
              selectedIndex: tabs.activeIndex,
              onDestinationSelected: tabs.setActiveIndex,
              destinations: [
                for (var i = 0; i < labels.length; i++)
                  NavigationDestination(icon: Icon(_destinations[i]), label: labels[i]),
              ],
            ),
            expanded: const SizedBox.shrink(),
          ),
        );
      },
    );
  }

  Widget _withRail(TabsRouter tabs, List<String> labels, Widget child) => Row(
        children: [
          NavigationRail(
            selectedIndex: tabs.activeIndex,
            onDestinationSelected: tabs.setActiveIndex,
            labelType: NavigationRailLabelType.all,
            destinations: [
              for (var i = 0; i < labels.length; i++)
                NavigationRailDestination(icon: Icon(_destinations[i]), label: Text(labels[i])),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: child),
        ],
      );
}
