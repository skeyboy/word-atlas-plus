import 'package:auto_route/auto_route.dart';
import 'package:word_atlas_feature_atlas/feature_atlas.dart';
import 'package:word_atlas_feature_galaxy/feature_galaxy.dart';
import 'package:word_atlas_feature_learn/feature_learn.dart';
import 'package:word_atlas_feature_me/feature_me.dart';
import 'package:word_atlas_feature_practice/feature_practice.dart';
import 'package:word_atlas_feature_today/feature_today.dart';

import 'shell.dart';

/// 显式路由类：跨 package 的 @RoutePage 由各 feature 维护，宿主在此聚合。
class MainRoute extends PageRouteInfo<void> {
  const MainRoute({List<PageRouteInfo>? initialChildren}) : super(name, initialChildren: initialChildren);

  static const String name = 'MainShell';
  static PageInfo page = PageInfo(name, builder: (_) => const WrappedRoute(child: MainShell()));
}

class TodayRoute extends PageRouteInfo<void> {
  const TodayRoute() : super(TodayRoute.name);

  static const String name = 'Today';
  static PageInfo page = PageInfo(name, builder: (_) => const TodayPage());
}

class AtlasRoute extends PageRouteInfo<void> {
  const AtlasRoute() : super(AtlasRoute.name);

  static const String name = 'Atlas';
  static PageInfo page = PageInfo(name, builder: (_) => const AtlasPage());
}

class GalaxyRoute extends PageRouteInfo<void> {
  const GalaxyRoute() : super(GalaxyRoute.name);

  static const String name = 'Galaxy';
  static PageInfo page = PageInfo(name, builder: (_) => const GalaxyPage());
}

class PracticeRoute extends PageRouteInfo<void> {
  const PracticeRoute() : super(PracticeRoute.name);

  static const String name = 'Practice';
  static PageInfo page = PageInfo(name, builder: (_) => const PracticePage());
}

class MeRoute extends PageRouteInfo<void> {
  const MeRoute() : super(MeRoute.name);

  static const String name = 'Me';
  static PageInfo page = PageInfo(name, builder: (_) => const MePage());
}

class LearnRoute extends PageRouteInfo<void> {
  const LearnRoute() : super(LearnRoute.name);

  static const String name = 'Learn';
  static PageInfo page = PageInfo(name, builder: (_) => const LearnPage());
}
