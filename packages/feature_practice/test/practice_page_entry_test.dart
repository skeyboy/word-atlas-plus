import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_practice/feature_practice.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

/// 空词库：练习页会落到「暂无练习」空态，但底部专项入口仍应正常渲染。
class _EmptyAtlasSource implements AtlasSource {
  @override
  Future<AtlasInfo> loadIndex() async => const AtlasInfo(
    id: 'word-atlas-open',
    name: 'empty',
    count: 0,
    examples: 0,
    illustrated: 0,
    topics: <List<String>>[],
    cefr: <String>[],
  );

  @override
  Future<List<WordRef>> loadWordRefs() async => const <WordRef>[];

  @override
  Future<List<WordEntry>> loadChunk(int chunkIndex) async =>
      const <WordEntry>[];

  @override
  String imageUrl(String id, {bool thumb = false}) => '';

  @override
  String? audioUrl(String id, String kind, int mediaFlags) => null;
}

class _FakeParaphraseSource implements ParaphraseSource {
  @override
  Future<List<ParaphraseLevel>> load() async => const <ParaphraseLevel>[];

  @override
  void invalidate() {}
}

class _FakeConfusableSource implements ConfusableSource {
  @override
  Future<List<ConfusableGroup>> load() async => const <ConfusableGroup>[];

  @override
  void invalidate() {}
}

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

Future<void> _pumpPracticePage(WidgetTester tester) async {
  final container = ProviderContainer(
    overrides: [
      progressStoreProvider.overrideWithValue(_FakeProgressStore()),
      atlasSourceProvider.overrideWithValue(_EmptyAtlasSource()),
      paraphraseSourceProvider.overrideWithValue(_FakeParaphraseSource()),
      confusableSourceProvider.overrideWithValue(_FakeConfusableSource()),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TranslationProvider(
        child: const MaterialApp(home: PracticePage()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('真实练习页底部渲染专项入口，宽屏弹窗 / 窄屏抽屉都能打开和关闭', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(() => tester.view.reset());
    tester.view.physicalSize = const Size(1200, 1600);
    await _pumpPracticePage(tester);

    final synonym = find.widgetWithText(
      OutlinedButton,
      t.practice.synonymEntry,
    );
    final confusable = find.widgetWithText(
      OutlinedButton,
      t.practice.confusableEntry,
    );
    expect(synonym, findsOneWidget);
    expect(confusable, findsOneWidget);

    await tester.ensureVisible(synonym);
    await tester.tap(synonym);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text(t.practice.paraphraseNoData), findsOneWidget);

    await tester.tap(find.byTooltip(t.common.close));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(tester.takeException(), isNull);

    // 窄屏（<600）：同一入口应改为贴底抽屉。
    tester.view.physicalSize = const Size(420, 900);
    await tester.pumpAndSettle();
    await tester.ensureVisible(confusable);
    await tester.tap(confusable);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.byType(Dialog), findsNothing);
    expect(find.text(t.practice.confusableNoMatch), findsOneWidget);

    await tester.tap(find.byTooltip(t.common.close));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
