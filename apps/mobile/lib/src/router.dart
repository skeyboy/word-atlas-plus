import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_feature_books/feature_books.dart';

import 'routes.dart';

/// 应用生命周期内唯一的 [AppRouter] 实例。
///
/// 不能改成内联 `AppRouter()`：`RootStackRouter.delegate()` 是按 router 实例
/// 惰性缓存的（auto_route 11.2.0 `_lazyRootDelegate ??= ...`）。若在 build 里
/// 每次新建 router，`MaterialApp.router` 会发现 `routerDelegate` 换了实例，
/// 用空配置重建 Navigator，表现为「切主题/切词库后整个应用重启」：导航栈、
/// 当前 tab、滚动位置全部回到初始路由。
///
/// 选 Provider 而不是顶层 `final` 全局变量的理由：ProviderScope 在 runApp 根部
/// 只创建一次，同样满足唯一性；同时保留测试覆盖能力（ProviderScope.overrides
/// 可替换成探针 router），也避免可变全局单例被热重载或多次 runApp 意外复制。
final appRouterProvider = Provider<AppRouter>((ref) => AppRouter());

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
    // 独立设置页：作为根栈全屏页，不放进 MainShell children。
    AutoRoute(page: SettingsRoute.page, path: '/settings', fullMatch: true),
    // 书架与章节的显式小写路径：应用内跳转由 args 传参，深链由 :id / :chapter
    // 回填，PageInfo.builder 对两种入口都做了兼容。
    AutoRoute(page: BooksRoute.page, path: '/books', fullMatch: true),
    AutoRoute(page: BookDetailRoute.page, path: '/books/:id', fullMatch: true),
    AutoRoute(page: ChapterRoute.page, path: '/books/:id/chapter/:chapter'),
    AutoRoute(page: ArticleRoute.page, path: '/article/:id'),
    // 全屏聆听：章节页「听全文」入口，根栈覆盖 shell。
    AutoRoute(page: ListeningRoute.page, path: '/listen/:id/:chapter'),
    // 旧「星图」tab 的深链入口统一收敛到图鉴的星图视图。
    RedirectRoute(path: '/galaxy', redirectTo: '/atlas?view=galaxy'),
  ];
}

/// 全屏聆听页适配器：与 BookDetail/Chapter 一样，args 供应用内跳转、
/// path/query 供 `/listen/:id/:chapter` 深链回填（§3.7）。
class ListeningRoute extends PageRouteInfo<void> {
  ListeningRoute({
    required String bookId,
    required int chapter,
    int startIndex = 0,
  }) : super(
         name,
         rawPathParams: <String, dynamic>{'id': bookId, 'chapter': '$chapter'},
         rawQueryParams: <String, dynamic>{'startIndex': '$startIndex'},
       );

  static const String name = 'Listening';
  static PageInfo page = PageInfo(
    name,
    builder: (data) => ListeningPage(
      bookId: data.params.getString('id'),
      chapter: data.params.getInt('chapter'),
      startIndex: data.queryParams.optInt('startIndex') ?? 0,
    ),
  );
}
