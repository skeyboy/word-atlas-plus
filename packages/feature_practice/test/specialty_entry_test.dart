import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_practice/src/specialty_controller.dart';
import 'package:word_atlas_feature_practice/src/specialty_entries.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

class _FakeProgressStore implements ProgressStore {
  Progress progress = const Progress();

  @override
  AppSettings get settings => const AppSettings();

  @override
  Future<void> saveProgress(Progress value) async => progress = value;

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
  _FakeConfusableSource({this.throwOnLoad = false});

  final bool throwOnLoad;

  @override
  Future<List<ConfusableGroup>> load() async {
    if (throwOnLoad) throw StateError('offline');
    return const <ConfusableGroup>[];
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
}
