import 'package:auto_route/auto_route.dart';

import 'routes.dart';

@AutoRouterConfig()
class AppRouter extends RootStackRouter {
  @override
  List<AutoRoute> get routes => [
        AutoRoute(
          page: MainRoute.page,
          initial: true,
          children: [
            AutoRoute(page: TodayRoute.page, initial: true),
            AutoRoute(page: AtlasRoute.page),
            AutoRoute(page: GalaxyRoute.page),
            AutoRoute(page: PracticeRoute.page),
            AutoRoute(page: MeRoute.page),
          ],
        ),
        AutoRoute(page: LearnRoute.page, path: '/learn'),
      ];
}
