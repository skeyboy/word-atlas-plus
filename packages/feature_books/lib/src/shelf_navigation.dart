import 'package:auto_route/auto_route.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 主 shell 里「书房」tab 的下标（Today, Atlas, Read, Practice, Me）。
///
/// 必须与 `apps/*/lib/src/shell.dart` 的 tab 顺序保持一致。
const int booksTabIndex = 2;

/// 主 shell 路由名；用于从根栈页面取回 shell 的 `TabsRouter`。
const String mainShellRouteName = 'MainShell';

/// 章节页深链（与 `chapter_page.dart` 的 `_chapterPath` 同源）。
String chapterPath(String bookId, int chapter, {String? titleZh}) => Uri(
  pathSegments: <String>['', 'books', bookId, 'chapter', '$chapter'],
  queryParameters: titleZh == null || titleZh.isEmpty
      ? null
      : <String, String>{'titleZh': titleZh},
).toString();

/// 「回到书架」的一次性意图：自增序号，可重复生效。
///
/// `ReadingPage` 常驻在 shell 里，切 tab 不会重建；仅靠
/// `setActiveIndex(2)` 无法把内层的「原版书」子 tab 从「短文」切回来，
/// 因此用一条显式请求交给它，而不是按 path push 一个重复的 /books 页面。
class BooksShelfRequest extends Notifier<int> {
  @override
  int build() => 0;

  void request() => state = state + 1;
}

final NotifierProvider<BooksShelfRequest, int> booksShelfRequestProvider =
    NotifierProvider<BooksShelfRequest, int>(BooksShelfRequest.new);

/// 从章节页 / 聆听页回到书架。
///
/// 语义：先弹回根 shell（书架是 shell 的「书房」tab，不是根栈底之外的
/// 新页面），再切到书房 tab，并请求内层子 tab 切到「原版书」。
/// 不走 `pushPath('/books')`：那会给根栈再压一个顶层书架页，树里出现两份
/// `BooksView`，返回键也会多一层。
///
/// 独立挂载（没有 shell）时没有 tab 可切，退回 push `/books`。
void returnToBooksShelf(BuildContext context) {
  final router = context.router;
  final tabs = router.innerRouterOf<TabsRouter>(mainShellRouteName);
  ProviderScope.containerOf(
    context,
    listen: false,
  ).read(booksShelfRequestProvider.notifier).request();
  router.popUntilRoot();
  if (tabs == null) {
    router.pushPath('/books');
    return;
  }
  tabs.setActiveIndex(booksTabIndex);
}
