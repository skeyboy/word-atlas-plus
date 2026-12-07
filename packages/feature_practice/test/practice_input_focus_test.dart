import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_practice/feature_practice.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

class _InputAtlasSource implements AtlasSource {
  const _InputAtlasSource(this.words);

  final List<String> words;

  @override
  Future<AtlasInfo> loadIndex() async => AtlasInfo(
        id: 'input-focus-test',
        name: 'input-focus-test',
        count: words.length,
        examples: words.length,
        illustrated: 0,
        chunk: 100,
        topics: const <List<String>>[],
        cefr: const <String>[],
      );

  @override
  Future<List<WordRef>> loadWordRefs() async => [
        for (var i = 0; i < words.length; i++)
          WordRef(
            id: 'w$i',
            word: words[i],
            zh: '测试',
            ipa: '',
            cefr: 0,
            topic: 0,
            media: 0,
            order: i,
          ),
      ];

  @override
  Future<List<WordEntry>> loadChunk(int chunkIndex) async => [
        for (var i = 0; i < words.length; i++)
          WordEntry(
            id: 'w$i',
            w: words[i],
            uk: '',
            us: '',
            senses: const <Sense>[],
            ex: const <Example>[],
          ),
      ];

  @override
  String imageUrl(String id, {bool thumb = false}) => '';

  @override
  String? audioUrl(String id, String kind, int mediaFlags) => null;
}

class _InputProgressStore implements ProgressStore {
  _InputProgressStore(this.words)
      : progress = Progress(
          cards: {
            for (var i = 0; i < words.length; i++)
              'w$i': CardState(due: 0, seen: 1, last: i + 1),
          },
        );

  final List<String> words;
  Progress progress;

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

class _NoopParaphrase implements ParaphraseSource {
  @override
  Future<List<ParaphraseLevel>> load() async => const <ParaphraseLevel>[];

  @override
  void invalidate() {}
}

class _NoopConfusables implements ConfusableSource {
  @override
  Future<List<ConfusableGroup>> load() async => const <ConfusableGroup>[];

  @override
  void invalidate() {}
}

Future<void> _pump(WidgetTester tester) async {
  final store = _InputProgressStore(const <String>['hello', 'world']);
  final container = ProviderContainer(
    overrides: [
      progressStoreProvider.overrideWithValue(store),
      atlasSourceProvider.overrideWithValue(_InputAtlasSource(store.words)),
      paraphraseSourceProvider.overrideWithValue(_NoopParaphrase()),
      confusableSourceProvider.overrideWithValue(_NoopConfusables()),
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

  testWidgets('练习输入框不自动获焦，手动点击后才获得焦点', (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(() => tester.view.reset());
    await _pump(tester);

    final finder = find.byType(TextField);
    expect(finder, findsOneWidget);
    TextField field = tester.widget<TextField>(finder);
    expect(field.autofocus, isFalse);
    expect(field.focusNode?.hasFocus, isFalse);

    await tester.tap(finder);
    await tester.pump();
    field = tester.widget<TextField>(finder);
    expect(field.focusNode?.hasFocus, isTrue);
  });

  testWidgets('练习输入框只接受可打印 ASCII，中文候选不会写入答案', (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(() => tester.view.reset());
    await _pump(tester);

    final finder = find.byType(TextField);
    await tester.tap(finder);
    await tester.pump();
    await tester.enterText(finder, '你好 hello, world!');
    await tester.pump();

    final field = tester.widget<TextField>(finder);
    expect(field.controller?.text, ' hello, world!');
    expect(field.autocorrect, isFalse);
    expect(field.enableSuggestions, isFalse);
  });
}
