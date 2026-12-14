import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:word_atlas_feature_atlas/feature_atlas.dart';
import 'package:word_atlas_feature_books/feature_books.dart';
import 'package:word_atlas_feature_learn/feature_learn.dart';
import 'package:word_atlas_feature_me/feature_me.dart';
import 'package:word_atlas_feature_practice/feature_practice.dart';
import 'package:word_atlas_feature_reading/feature_reading.dart';
import 'package:word_atlas_feature_today/feature_today.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'shell.dart';

/// 启动页：根栈 initial 路由，冷启动先于含 tabbar 的 MainShell 显示。
///
/// 倒计时结束（见 [StartupSplashPage]）后通过 [StartupGate] 用 `replaceAll`
/// 把启动页替换成 MainShell——启动页不留在导航栈里，进入 tabbar 后按返回键
/// 不会回到启动页。
class StartupRoute extends PageRouteInfo<void> {
  const StartupRoute() : super(name);

  static const String name = 'Startup';
  static PageInfo page = PageInfo(name, builder: (_) => const StartupGate());
}

/// 把 [StartupSplashPage] 的完成回调接到 router：`replaceAll` 而非 `push`。
class StartupGate extends StatelessWidget {
  const StartupGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StartupSplashPage(
      onFinished: () => unawaited(
        context.router.replaceAll(<PageRouteInfo>[const MainRoute()]),
      ),
    );
  }
}

/// 显式路由类：跨 package 的 @RoutePage 由各 feature 维护，宿主在此聚合。
class MainRoute extends PageRouteInfo<void> {
  const MainRoute({List<PageRouteInfo>? initialChildren})
    : super(name, initialChildren: initialChildren);

  static const String name = 'MainShell';
  static PageInfo page = PageInfo(
    name,
    builder: (_) => const WrappedRoute(child: MainShell()),
  );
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

/// 第 3 个主 tab「书房」：短文 / 原版书双 Tab 壳。
class ReadRoute extends PageRouteInfo<void> {
  const ReadRoute() : super(ReadRoute.name);

  static const String name = 'Read';
  static PageInfo page = PageInfo(name, builder: (_) => const ReadingPage());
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

/// 独立设置页（全屏，脱离 MainShell 根栈），深链 `/settings`。
class SettingsRoute extends PageRouteInfo<void> {
  const SettingsRoute() : super(name);

  static const String name = 'Settings';
  static PageInfo page = PageInfo(name, builder: (_) => const SettingsPage());
}

/// 书架独立入口（深链 `/books`）， BooksPage 自带 Scaffold / AppBar。
class BooksRoute extends PageRouteInfo<void> {
  const BooksRoute() : super(name);

  static const String name = 'Books';
  static PageInfo page = PageInfo(name, builder: (_) => const BooksPage());
}

/// 书籍章节列表：args 供应用内跳转，path 参数供 `/books/:id` 深链还原。
class BookDetailRoute extends PageRouteInfo<BookDetailArgs> {
  BookDetailRoute({required String bookId})
    : super(name, args: BookDetailArgs(bookId), rawPathParams: {'id': bookId});

  static const String name = 'BookDetail';
  static PageInfo page = PageInfo(
    name,
    builder: (data) {
      final args = data.argsAs<BookDetailArgs>(
        orElse: () => BookDetailArgs(data.params.getString('id')),
      );
      return BookChaptersPage(bookId: args.bookId);
    },
  );
}

class BookDetailArgs {
  const BookDetailArgs(this.bookId);
  final String bookId;
}

/// 章节阅读器：args 供应用内跳转，path 参数供
/// `/books/:id/chapter/:chapter` 深链还原（titleZh 走 query）。
class ChapterRoute extends PageRouteInfo<ChapterArgs> {
  ChapterRoute({required String bookId, required int chapter, String? titleZh})
    : super(
        name,
        args: ChapterArgs(bookId, chapter, titleZh),
        rawPathParams: {'id': bookId, 'chapter': '$chapter'},
      );

  static const String name = 'Chapter';
  static PageInfo page = PageInfo(
    name,
    builder: (data) {
      final args = data.argsAs<ChapterArgs>(
        orElse: () => ChapterArgs(
          data.params.getString('id'),
          data.params.getInt('chapter'),
          data.queryParams.optString('titleZh'),
        ),
      );
      return ChapterPage(
        bookId: args.bookId,
        chapter: args.chapter,
        titleZh: args.titleZh,
      );
    },
  );
}

class ChapterArgs {
  const ChapterArgs(this.bookId, this.chapter, this.titleZh);
  final String bookId;
  final int chapter;
  final String? titleZh;
}

/// 短文文章 + 答题：通过 args 传 id。
class ArticleRoute extends PageRouteInfo<ArticleArgs> {
  ArticleRoute({required String id}) : super(name, args: ArticleArgs(id));

  static const String name = 'Article';
  static PageInfo page = PageInfo(
    name,
    builder: (data) {
      // 应用内跳转只传 args；这里补一层 params/query 回填，避免未来接
      // `/article/:id` 深链时 argsAs 直接抛未捕获异常。id 缺失时交给
      // ArticlePage 的加载错误态兜底，不在这里抛。
      final args = data.argsAs<ArticleArgs>(
        orElse: () => ArticleArgs(
          data.params.optString('id') ??
              data.queryParams.optString('id') ??
              '',
        ),
      );
      return ArticlePage(id: args.id);
    },
  );
}

class ArticleArgs {
  const ArticleArgs(this.id);
  final String id;
}
