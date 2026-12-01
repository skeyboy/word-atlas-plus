import 'package:auto_route/auto_route.dart';
import 'package:word_atlas_feature_atlas/feature_atlas.dart';
import 'package:word_atlas_feature_books/feature_books.dart';
import 'package:word_atlas_feature_learn/feature_learn.dart';
import 'package:word_atlas_feature_me/feature_me.dart';
import 'package:word_atlas_feature_practice/feature_practice.dart';
import 'package:word_atlas_feature_reading/feature_reading.dart';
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

/// 书籍章节列表：通过 args 传 bookId（Book 详情可由 controller 按 id 查找）。
class BookDetailRoute extends PageRouteInfo<BookDetailArgs> {
  BookDetailRoute({required String bookId})
      : super(name, args: BookDetailArgs(bookId));

  static const String name = 'BookDetail';
  static PageInfo page = PageInfo(name, builder: (data) {
    final args = data.argsAs<BookDetailArgs>();
    return BookChaptersPage(bookId: args.bookId);
  });
}

class BookDetailArgs {
  const BookDetailArgs(this.bookId);
  final String bookId;
}

/// 章节阅读器：通过 args 传 bookId / chapter / titleZh。
class ChapterRoute extends PageRouteInfo<ChapterArgs> {
  ChapterRoute({
    required String bookId,
    required int chapter,
    String? titleZh,
  }) : super(name, args: ChapterArgs(bookId, chapter, titleZh));

  static const String name = 'Chapter';
  static PageInfo page = PageInfo(name, builder: (data) {
    final args = data.argsAs<ChapterArgs>();
    return ChapterPage(
      bookId: args.bookId,
      chapter: args.chapter,
      titleZh: args.titleZh,
    );
  });
}

class ChapterArgs {
  const ChapterArgs(this.bookId, this.chapter, this.titleZh);
  final String bookId;
  final int chapter;
  final String? titleZh;
}

/// 短文文章 + 答题：通过 args 传 id。
class ArticleRoute extends PageRouteInfo<ArticleArgs> {
  ArticleRoute({required String id})
      : super(name, args: ArticleArgs(id));

  static const String name = 'Article';
  static PageInfo page = PageInfo(name, builder: (data) {
    final args = data.argsAs<ArticleArgs>();
    return ArticlePage(id: args.id);
  });
}

class ArticleArgs {
  const ArticleArgs(this.id);
  final String id;
}
