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
            // 子路由显式声明小写路径：auto_route 默认用 PascalCase 的 route name，
            // 会让 `/atlas` 深链与 `/galaxy` 重定向无法命中。子路径不能以 `/` 开头。
            AutoRoute(page: AtlasRoute.page, path: 'atlas'),
            AutoRoute(page: ReadRoute.page, path: 'read'),
            AutoRoute(page: PracticeRoute.page, path: 'practice'),
            AutoRoute(page: MeRoute.page, path: 'me'),
          ],
        ),
        AutoRoute(page: LearnRoute.page, path: '/learn'),
        AutoRoute(page: BookDetailRoute.page),
        AutoRoute(page: ChapterRoute.page),
        AutoRoute(page: ArticleRoute.page),
        // 旧「星图」tab 的深链入口统一收敛到图鉴的星图视图。
        RedirectRoute(path: '/galaxy', redirectTo: '/atlas?view=galaxy'),
      ];
}
