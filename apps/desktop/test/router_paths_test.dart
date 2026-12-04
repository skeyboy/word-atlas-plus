import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_desktop/src/router.dart';
import 'package:word_atlas_desktop/src/routes.dart';

/// 路由路径契约：主 tab 深链与旧 `/galaxy` 入口必须可达。
///
/// 与 mobile 的 `apps/mobile/test/router_paths_test.dart` 完全同源（5 条契约）：
/// desktop 与 mobile 共享同一套 feature 路由表与 AppRouter 声明，
/// 本测试锁定 desktop 宿主的路由生成物没有因宿主差异（Sidebar shell、
/// 生成包名不同）而偏离 mobile 的深链行为。
///
/// 踩坑记录：auto_route 对未声明 `path` 的子路由会用 route name（PascalCase，
/// 如 `Atlas`）作为路径，导致 `/atlas`、`/galaxy` 重定向全部落到 MainShell 根节点。
/// 修复方式是在 `router.dart` 的 MainShell children 上显式声明小写 `path`
/// （子路径不能以 `/` 开头）。本测试锁定该契约。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final router = AppRouter();

  test('图鉴深链 /atlas?view=galaxy 解析到图鉴子路由', () {
    final matches = router.matcher.match('/atlas?view=galaxy');
    expect(matches, isNotNull);
    final shell = matches!.last;
    expect(shell.name, 'MainShell');
    final children = shell.children ?? const [];
    expect(children, isNotEmpty, reason: '应匹配到 MainShell 的子路由');
    final atlas = children.last;
    expect(atlas.path, 'atlas');
    expect(atlas.queryParams.getString('view'), 'galaxy');
  });

  test('旧星图入口 /galaxy 重定向到图鉴星图视图', () {
    final matches = router.matcher.match('/galaxy');
    expect(matches, isNotNull);
    final shell = matches!.last;
    final atlas = (shell.children ?? const []).last;
    expect(atlas.path, 'atlas');
    expect(atlas.queryParams.getString('view'), 'galaxy');
    expect(
      matches.any((m) => m.redirectedFrom == '/galaxy'),
      isTrue,
      reason: '应保留重定向来源，说明 /galaxy 被 RedirectRoute 接住',
    );
  });

  test('书房 /read 与我的 /me 子路由可达', () {
    for (final path in ['/read', '/me', '/practice']) {
      final matches = router.matcher.match(path);
      expect(matches, isNotNull, reason: '$path 应可匹配');
      expect(
        (matches!.last.children ?? const []),
        isNotEmpty,
        reason: '$path 应匹配到子路由',
      );
    }
  });

  test('学习页 /learn 为顶层显式路径', () {
    final matches = router.matcher.match('/learn');
    expect(matches, isNotNull);
    expect(matches!.last.path, '/learn');
  });

  test('独立设置页 /settings 为根栈全屏路由', () {
    final matches = router.matcher.match('/settings');
    expect(matches, isNotNull);
    expect(matches!.last.name, 'Settings');
    expect(matches.last.path, '/settings');
    expect(matches.last.children ?? const [], isEmpty,
        reason: '设置页不能挂在 MainShell children 下');

    final named = router.matcher.matchByRoute(const SettingsRoute());
    expect(named?.stringMatch, '/settings');
  });

  test('图鉴级别深链 /atlas?level=B1 携带 query 到子路由', () {
    final matches = router.matcher.match('/atlas?level=B1');
    expect(matches, isNotNull);
    final atlas = (matches!.last.children ?? const []).last;
    expect(atlas.path, 'atlas');
    expect(atlas.queryParams.getString('level'), 'B1');
  });

  test('书架 /books 与详情/章节深链可达且携带路径参数', () {
    final books = router.matcher.match('/books');
    expect(books, isNotNull);
    expect(books!.last.name, 'Books');
    expect(books.last.path, '/books');

    final detail = router.matcher.match('/books/book-1');
    expect(detail, isNotNull);
    expect(detail!.last.name, 'BookDetail');
    expect(detail.last.path, '/books/:id');
    expect(detail.last.params.getString('id'), 'book-1');

    final chapter = router.matcher.match('/books/book-1/chapter/3');
    expect(chapter, isNotNull);
    expect(chapter!.last.name, 'Chapter');
    expect(chapter.last.path, '/books/:id/chapter/:chapter');
    expect(chapter.last.params.getString('id'), 'book-1');
    expect(chapter.last.params.getInt('chapter'), 3);
  });

  test('命名路由按 path 参数展开为详情/章节路径', () {
    final detail = router.matcher.matchByRoute(
      BookDetailRoute(bookId: 'book-1'),
    );
    expect(detail?.stringMatch, '/books/book-1');
    final chapter = router.matcher.matchByRoute(
      ChapterRoute(bookId: 'book-1', chapter: 3),
    );
    expect(chapter?.stringMatch, '/books/book-1/chapter/3');
  });

  test('文章 /article/:id 与聆听 /listen/:id/:chapter 深链可达且回填参数', () {
    final article = router.matcher.match('/article/r4-01');
    expect(article, isNotNull);
    expect(article!.last.name, 'Article');
    expect(article.last.path, '/article/:id');
    expect(article.last.params.getString('id'), 'r4-01');

    final listen = router.matcher.match('/listen/book-1/2?startIndex=5');
    expect(listen, isNotNull);
    expect(listen!.last.name, 'Listening');
    expect(listen.last.path, '/listen/:id/:chapter');
    expect(listen.last.params.getString('id'), 'book-1');
    expect(listen.last.params.getInt('chapter'), 2);
    expect(listen.last.queryParams.getInt('startIndex'), 5);
  });

  test('书房 ?tab=books 深链把 query 带到 Read 子路由', () {
    final matches = router.matcher.match('/read?tab=books');
    expect(matches, isNotNull);
    final read = (matches!.last.children ?? const []).last;
    expect(read.path, 'read');
    expect(read.queryParams.getString('tab'), 'books');
  });
}
