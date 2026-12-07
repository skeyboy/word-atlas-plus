import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_feature_atlas/src/atlas_page.dart';
import 'package:word_atlas_localization/localization.dart';

/// 回归测试：图鉴错误态 / 空结果态的渲染与动作（R 修复项）。
Widget _scope(Widget child) => TranslationProvider(
  child: MaterialApp(home: Scaffold(body: child)),
);

void main() {
  // en 是 deferred library，无法 setLocaleSync；用 runAsync 在 FakeAsync 区外
  // 完成切换（见 locale_scope.dart 说明），避免挂起与已销毁 provider 的通知。
  Future<void> useEn(WidgetTester tester) => tester.runAsync(
    () => LocaleSettings.setLocale(AppLocale.en, listenToDeviceLocale: false),
  );

  testWidgets('错误态：友好文案 + 重试按钮，不再出现「加载中」文案', (tester) async {
    LocaleSettings.setLocaleSync(AppLocale.zh);
    var retried = 0;
    await tester.pumpWidget(
      _scope(
        AtlasErrorView(
          onRetry: () => retried++,
          detail: 'Exception: offline',
        ),
      ),
    );
    await tester.pump();

    expect(find.text('图鉴暂时没能打开'), findsOneWidget);
    expect(find.text('请检查网络后重试。'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);
    // 旧实现把「加载中 · 裸异常」拼成一行；现在两者分离。
    expect(find.textContaining('加载中'), findsNothing);
    // 原始异常降级为灰色附注，仍可排查。
    expect(find.text('Exception: offline'), findsOneWidget);

    await tester.tap(find.byType(FilledButton));
    expect(retried, 1);
  });

  testWidgets('错误态英文 locale：文案完整且无裸中文', (tester) async {
    await useEn(tester);
    await tester.pumpWidget(_scope(AtlasErrorView(onRetry: () {})));
    await tester.pump();

    expect(find.text('The atlas failed to open'), findsOneWidget);
    expect(find.text('Check your connection and try again.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    final cjk = RegExp(r'[\u4e00-\u9fff]');
    expect(
      tester
          .widgetList<Text>(find.byType(Text))
          .where((w) => w.data != null)
          .any((w) => cjk.hasMatch(w.data!)),
      isFalse,
    );
  });

  testWidgets('空结果态：有筛选时出现「清除筛选」，点击触发回调', (tester) async {
    LocaleSettings.setLocaleSync(AppLocale.zh);
    var cleared = 0;
    await tester.pumpWidget(
      _scope(
        AtlasEmptyResult(canClearFilters: true, onClearFilters: () => cleared++),
      ),
    );
    await tester.pump();

    expect(find.text('没有找到匹配的词'), findsOneWidget);
    expect(find.text('清除筛选'), findsOneWidget);
    expect(find.byType(OutlinedButton), findsOneWidget);

    await tester.tap(find.byType(OutlinedButton));
    expect(cleared, 1);
  });

  testWidgets('空结果态：无筛选时不显示清除按钮', (tester) async {
    LocaleSettings.setLocaleSync(AppLocale.zh);
    await tester.pumpWidget(_scope(const AtlasEmptyResult()));
    await tester.pump();

    expect(find.text('没有找到匹配的词'), findsOneWidget);
    expect(find.byType(OutlinedButton), findsNothing);
  });
}
