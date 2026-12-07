import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_books/src/books_controller.dart';
import 'package:word_atlas_feature_books/src/books_page.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

/// 回归测试：books_page 全部 UI 文案走 slang，英文 locale 下无裸中文。
class _ErrorBooksController extends BooksController {
  @override
  Future<BooksState> build() async => throw Exception('offline');
}

class _EmptyShelfBooksController extends BooksController {
  @override
  Future<BooksState> build() async => const BooksState(
    index: BooksIndex(books: []),
    progress: BooksProgress(),
  );
}

Widget _scope(ProviderContainer container) => UncontrolledProviderScope(
  container: container,
  child: TranslationProvider(
    child: MaterialApp(
      theme: AppTheme.light(),
      home: const Scaffold(body: BooksView()),
    ),
  ),
);

final _cjk = RegExp(r'[\u4e00-\u9fff]');

bool _hasBareChinese(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .where((w) => w.data != null)
    .any((w) => _cjk.hasMatch(w.data!));

void main() {
  // en 是 deferred library，无法 setLocaleSync；用 runAsync 在 FakeAsync 区外
  // 完成切换（见 locale_scope.dart 说明），避免挂起与已销毁 provider 的通知。
  Future<void> useEn(WidgetTester tester) => tester.runAsync(
    () => LocaleSettings.setLocale(AppLocale.en, listenToDeviceLocale: false),
  );

  testWidgets('书架错误态（en）：友好文案 + 重试，无裸中文', (tester) async {
    await useEn(tester);
    final container = ProviderContainer(
      overrides: [booksControllerProvider.overrideWith(_ErrorBooksController.new)],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(_scope(container));
    await tester.pumpAndSettle();

    expect(
      find.textContaining("bookshelf couldn't be opened"),
      findsOneWidget,
    );
    expect(find.text('Retry'), findsOneWidget);
    expect(_hasBareChinese(tester), isFalse);
  });

  testWidgets('书架空书架（en）：版头与空态文案走 slang，不再有旧裸中文', (tester) async {
    await useEn(tester);
    final container = ProviderContainer(
      overrides: [
        booksControllerProvider.overrideWith(_EmptyShelfBooksController.new),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(_scope(container));
    await tester.pumpAndSettle();

    expect(find.textContaining('Savor original books'), findsOneWidget);
    expect(find.textContaining('Bilingual text'), findsOneWidget);
    expect(find.textContaining('Pages are still being bound'), findsOneWidget);
    expect(find.text('Coming soon'), findsWidgets);
    expect(
      find.textContaining('More classics are being typeset'),
      findsOneWidget,
    );
    // 修复前的硬编码中文不得再出现（内容数据如书名 titleZh 不受影响）。
    expect(find.textContaining('书房 ·'), findsNothing);
    expect(find.textContaining('书页正在装订'), findsNothing);
    expect(find.textContaining('更多原版书'), findsNothing);
    expect(find.textContaining('暂时无法打开书架'), findsNothing);
  });
}
