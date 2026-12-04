import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_practice/src/specialty_controller.dart';
import 'package:word_atlas_feature_practice/src/specialty_entries.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

class _FakeProgressStore implements ProgressStore {
  Progress progress = const Progress();

  /// 非空时 saveProgress 会挂起，直到测试主动完成，用来模拟慢盘。
  Completer<void>? gate;

  /// 实际落盘次数，用来断言重复点击不会写两次。
  int saveCalls = 0;

  @override
  AppSettings get settings => const AppSettings();

  @override
  Future<void> saveProgress(Progress value) async {
    saveCalls++;
    final pending = gate;
    if (pending != null) await pending.future;
    progress = value;
  }

  @override
  Future<void> saveSettings(AppSettings value) async {}

  @override
  Future<void> clear() async {}

  @override
  String exportBackup() => '';

  @override
  String exportAllBackups() => '';

  @override
  bool importBackup(String json) => false;

  @override
  int importedDatasetCount() => 0;
}

class _FakeParaphraseSource implements ParaphraseSource {
  _FakeParaphraseSource({this.throwOnLoad = false, this.levels = const []});

  final bool throwOnLoad;
  final List<ParaphraseLevel> levels;

  @override
  Future<List<ParaphraseLevel>> load() async {
    if (throwOnLoad) throw StateError('offline');
    return levels;
  }

  @override
  void invalidate() {}
}

class _FakeConfusableSource implements ConfusableSource {
  _FakeConfusableSource({
    this.throwOnLoad = false,
    this.groups = const <ConfusableGroup>[],
  });

  final bool throwOnLoad;
  final List<ConfusableGroup> groups;

  @override
  Future<List<ConfusableGroup>> load() async {
    if (throwOnLoad) throw StateError('offline');
    return groups;
  }

  @override
  void invalidate() {}
}

Future<void> _pumpEntries(
  WidgetTester tester, {
  ParaphraseSource? paraphraseSource,
  ConfusableSource? confusableSource,
  ProgressStore? store,
}) async {
  final container = ProviderContainer(
    overrides: [
      progressStoreProvider.overrideWithValue(store ?? _FakeProgressStore()),
      paraphraseSourceProvider.overrideWithValue(
        paraphraseSource ?? _FakeParaphraseSource(),
      ),
      confusableSourceProvider.overrideWithValue(
        confusableSource ?? _FakeConfusableSource(),
      ),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TranslationProvider(
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: SpecialtyEntryButtons()),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

ParaphraseLevel _paraLevel({int questions = 4}) => ParaphraseLevel(
      word: 'significant',
      questions: [
        for (var i = 0; i < questions; i++)
          ParaphraseQuestion(
            word: 'significant',
            source: 'Sentence $i',
            key: 'significant',
            paraphrase: 'Rewrite $i',
            answer: '0',
            options: const <String>['remarkable', 'tiny', 'plain', 'hidden'],
          ),
      ],
    );

/// 只有 2 题：全对也只有累计 2 个答对，低于通过线（3），
/// 用来覆盖「没有错题可重练」的边界。
ConfusableGroup _shortConfusableGroup() => const ConfusableGroup(
      id: 'g-short',
      words: [ConfusableWord(word: 'adapt', zh: '适应')],
      core: 'adapt vs adopt',
      cefr: 'B1',
      quizzes: [
        ConfusableQuiz(
          prompt: '___ to the new rule',
          options: <String>['adapt', 'adopt'],
          answer: '0',
          explanation: 'adapt to',
        ),
        ConfusableQuiz(
          prompt: '___ the new plan',
          options: <String>['adapt', 'adopt'],
          answer: '0',
          explanation: 'adopt the plan',
        ),
      ],
    );

void main() {
  testWidgets('两个专项入口可见；同义入口无数据可点开且不崩', (tester) async {
    await _pumpEntries(tester);
    expect(
      find.widgetWithText(OutlinedButton, t.practice.synonymEntry),
      findsOneWidget,
    );
    expect(
      find.widgetWithText(OutlinedButton, t.practice.confusableEntry),
      findsOneWidget,
    );

    await tester.tap(
      find.widgetWithText(OutlinedButton, t.practice.synonymEntry),
    );
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text(t.practice.paraphraseTitle),
      ),
      findsOneWidget,
    );
    expect(find.text(t.practice.paraphraseNoData), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('易混词入口可点开；搜索面板与空态不崩', (tester) async {
    await _pumpEntries(tester);
    await tester.tap(
      find.widgetWithText(OutlinedButton, t.practice.confusableEntry),
    );
    await tester.pumpAndSettle();

    expect(find.text(t.practice.confusableGroups), findsOneWidget);
    expect(find.text(t.practice.confusableNoMatch), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('关卡地图 → 作答 4 题 → 三星结果写入 drills', (tester) async {
    tester.view.physicalSize = const Size(1200, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(() => tester.view.reset());
    final level = ParaphraseLevel(
      word: 'significant',
      questions: [
        for (var i = 0; i < 4; i++)
          ParaphraseQuestion(
            word: 'significant',
            source: 'Sentence $i',
            key: 'significant',
            paraphrase: 'Rewrite $i',
            answer: '0',
            options: const <String>['remarkable', 'tiny', 'plain', 'hidden'],
          ),
      ],
    );
    final store = _FakeProgressStore();
    await _pumpEntries(
      tester,
      paraphraseSource: _FakeParaphraseSource(levels: <ParaphraseLevel>[level]),
      store: store,
    );

    await tester.tap(
      find.widgetWithText(OutlinedButton, t.practice.synonymEntry),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'significant').first);
    await tester.pumpAndSettle();
    expect(find.text('1. remarkable'), findsOneWidget);

    for (var i = 0; i < 4; i++) {
      await tester.tap(find.text('1. remarkable'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(FilledButton, t.practice.paraphraseCheck),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(
          FilledButton,
          i == 3 ? t.practice.paraphraseResult : t.quiz.next,
        ),
      );
      await tester.pumpAndSettle();
    }

    expect(find.text(t.practice.paraphraseResult), findsOneWidget);
    expect(
      find.text(t.practice.paraphraseStars.replaceAll('{n}', '3')),
      findsOneWidget,
    );
    final record = store.progress.drills['para:significant'];
    expect(record, isNotNull);
    expect(record!.n, 1);
    expect(record.c, 4);
    expect(tester.takeException(), isNull);
  });

  testWidgets('数据源抛错时入口仍打开空态，不抛未捕获异常', (tester) async {
    await _pumpEntries(
      tester,
      paraphraseSource: _FakeParaphraseSource(throwOnLoad: true),
      confusableSource: _FakeConfusableSource(throwOnLoad: true),
    );
    await tester.tap(
      find.widgetWithText(OutlinedButton, t.practice.synonymEntry),
    );
    await tester.pumpAndSettle();
    expect(find.text(t.practice.paraphraseNoData), findsOneWidget);

    await tester.tap(find.byTooltip(t.common.close));
    await tester.pumpAndSettle();

    await tester.tap(
      find.widgetWithText(OutlinedButton, t.practice.confusableEntry),
    );
    await tester.pumpAndSettle();
    expect(find.text(t.practice.confusableNoMatch), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('窄屏走贴底抽屉，宽屏走有界弹窗，系统返回 / 关闭按钮都能退出', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(() => tester.view.reset());

    tester.view.physicalSize = const Size(390, 844);
    await _pumpEntries(tester);
    await tester.tap(
      find.widgetWithText(OutlinedButton, t.practice.synonymEntry),
    );
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsNothing);
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text(t.practice.paraphraseTitle),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    // 贴底抽屉禁用了遮罩关闭（isDismissible:false），桌面 ESC 随之失效；
    // 移动端系统返回走 platform popRoute，不受 barrierDismissible 影响。
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);

    // 窄屏下的易混词列表（搜索 + 三档筛选 + CEFR chips）也不应溢出。
    await tester.tap(
      find.widgetWithText(OutlinedButton, t.practice.confusableEntry),
    );
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip(t.common.close));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);

    tester.view.physicalSize = const Size(1200, 900);
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(OutlinedButton, t.practice.synonymEntry),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);

    // 点击遮罩同样关闭。
    await tester.tap(
      find.widgetWithText(OutlinedButton, t.practice.synonymEntry),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    await tester.tapAt(const Offset(8, 8));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('关卡中途关闭弹层后再打开，回到关卡地图而不是停在原题', (tester) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(() => tester.view.reset());
    await _pumpEntries(
      tester,
      paraphraseSource: _FakeParaphraseSource(levels: [_paraLevel()]),
    );

    await tester.tap(
      find.widgetWithText(OutlinedButton, t.practice.synonymEntry),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'significant').first);
    await tester.pumpAndSettle();
    expect(find.text('1. remarkable'), findsOneWidget);

    await tester.tap(find.byTooltip(t.common.close));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);

    await tester.tap(
      find.widgetWithText(OutlinedButton, t.practice.synonymEntry),
    );
    await tester.pumpAndSettle();
    expect(find.text(t.practice.paraphraseLevelMap), findsOneWidget);
    expect(find.text('1. remarkable'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('最后一题连续点击只结算一轮', (tester) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(() => tester.view.reset());
    final store = _FakeProgressStore();
    await _pumpEntries(
      tester,
      paraphraseSource: _FakeParaphraseSource(levels: [_paraLevel()]),
      store: store,
    );

    await tester.tap(
      find.widgetWithText(OutlinedButton, t.practice.synonymEntry),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'significant').first);
    await tester.pumpAndSettle();

    for (var i = 0; i < 4; i++) {
      await tester.tap(find.text('1. remarkable'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(FilledButton, t.practice.paraphraseCheck),
      );
      await tester.pumpAndSettle();
      if (i < 3) {
        await tester.tap(find.widgetWithText(FilledButton, t.quiz.next));
        await tester.pumpAndSettle();
      }
    }

    // 最后一题结算挂起（模拟慢盘），期间重复点击不应再写一条。
    store.gate = Completer<void>();
    final finish = find.widgetWithText(
      FilledButton,
      t.practice.paraphraseResult,
    );
    await tester.tap(finish);
    await tester.tap(finish);
    await tester.pump();
    store.gate!.complete();
    await tester.pumpAndSettle();

    expect(find.text(t.practice.paraphraseResult), findsOneWidget);
    expect(store.saveCalls, 1);
    final record = store.progress.drills['para:significant'];
    expect(record, isNotNull);
    expect(record!.n, 1);
    expect(record.c, 4);
    expect(tester.takeException(), isNull);
  });

  testWidgets('易混词全部答对但仍未通过时，重练是整组重做而不是空白页', (tester) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(() => tester.view.reset());
    await _pumpEntries(
      tester,
      confusableSource: _FakeConfusableSource(
        groups: [_shortConfusableGroup()],
      ),
    );

    await tester.tap(
      find.widgetWithText(OutlinedButton, t.practice.confusableEntry),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'adapt').first);
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(FilledButton, t.practice.confusableQuiz),
    );
    await tester.pumpAndSettle();

    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text('1. adapt'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, t.quiz.check));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(
          FilledButton,
          i == 1 ? t.common.done : t.quiz.next,
        ),
      );
      await tester.pumpAndSettle();
    }

    expect(find.text(t.practice.confusableQuizFailed), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, t.practice.again));
    await tester.pumpAndSettle();

    expect(find.text(t.practice.confusableNoMatch), findsNothing);
    expect(find.text('___ to the new rule'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
