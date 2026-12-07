import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_practice/feature_practice.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

/// 听写词条目：例句供 daily 句集使用；audioUrl 恒为 null，
/// 播放路径会落进 _audioError（audioNoRecording），可作为「已触发播放」的探针。
class _KeyboardAtlasSource implements AtlasSource {
  const _KeyboardAtlasSource(this.words);

  final List<String> words;

  @override
  Future<AtlasInfo> loadIndex() async => AtlasInfo(
    id: 'keyboard-test',
    name: 'keyboard-test',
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
        ex: const <Example>[Example(en: 'Hello world.', zh: '你好世界。')],
      ),
  ];

  @override
  String imageUrl(String id, {bool thumb = false}) => '';

  @override
  String? audioUrl(String id, String kind, int mediaFlags) => null;
}

class _KeyboardProgressStore implements ProgressStore {
  _KeyboardProgressStore(this.words)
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

Future<ProviderContainer> _pumpDictation(WidgetTester tester) async {
  final store = _KeyboardProgressStore(const <String>['apple', 'banana']);
  final container = ProviderContainer(
    overrides: [
      progressStoreProvider.overrideWithValue(store),
      atlasSourceProvider.overrideWithValue(_KeyboardAtlasSource(store.words)),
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

  // 切到听写模式，拿到听写题。
  await tester.tap(find.text(t.practice.dictation));
  await tester.pumpAndSettle();
  return container;
}

/// 把焦点收回到页面级 Focus（模拟用户点击页面内非输入框区域后焦点留在页面）。
void _focusPage(WidgetTester tester) {
  final node = tester
      .widget<Focus>(find.byKey(const ValueKey('practice-page-focus')))
      .focusNode;
  node?.requestFocus();
}

Future<void> _ctrlEnter(WidgetTester tester) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pump();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('页面态下 Ctrl+Enter 可重播（输入框未聚焦也能触发）', (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(() => tester.view.reset());
    await _pumpDictation(tester);

    expect(find.byType(TextField), findsOneWidget);
    // 输入框未聚焦，焦点在页面级 Focus 上。
    _focusPage(tester);
    await tester.pump();

    expect(find.text(t.practice.audioNoRecording), findsNothing);
    await _ctrlEnter(tester);
    // 听写词条目无录音 URL，播放路径落到「暂无录音」错误提示，
    // 证明 Ctrl+Enter 在输入框失焦时也能触发重播。
    expect(find.text(t.practice.audioNoRecording), findsOneWidget);
  });

  testWidgets('输入框已有文本时 Space 不播放，输入为空时页面态可播放', (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(() => tester.view.reset());
    await _pumpDictation(tester);

    // 先输入文本，再把焦点移回页面级 Focus（模拟点完输入后焦点离开输入框）。
    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'apple');
    await tester.pump();
    _focusPage(tester);
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    // 输入已有文本：Space 不触发播放（守卫生效），文本也不被改动。
    expect(find.text(t.practice.audioNoRecording), findsNothing);
    expect(find.text('apple'), findsOneWidget);

    // 输入为空（换题后）：页面态 Space 应触发播放。
    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(find.text(t.practice.audioNoRecording), findsOneWidget);
  });

  testWidgets('错误态渲染友好文案与重试按钮，点重试后重新加载', (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(() => tester.view.reset());
    final store = _KeyboardProgressStore(const <String>['apple']);
    final container = ProviderContainer(
      overrides: [
        progressStoreProvider.overrideWithValue(store),
        atlasSourceProvider.overrideWithValue(_ThrowingAtlasSource()),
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

    expect(find.byIcon(Icons.error_outline), findsOneWidget);
    expect(find.text(t.lookup.error), findsOneWidget);
    final retry = find.widgetWithText(FilledButton, t.common.retry);
    expect(retry, findsOneWidget);

    // 点重试：provider 重新加载，错误态依旧（词库仍抛错），但不崩溃。
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
    expect(find.widgetWithText(FilledButton, t.common.retry), findsOneWidget);
  });
}

/// 词库端口直接抛错，用于构造练习页错误态。
class _ThrowingAtlasSource implements AtlasSource {
  @override
  Future<AtlasInfo> loadIndex() => throw StateError('boom');

  @override
  Future<List<WordRef>> loadWordRefs() => throw StateError('boom');

  @override
  Future<List<WordEntry>> loadChunk(int chunkIndex) => throw StateError('boom');

  @override
  String imageUrl(String id, {bool thumb = false}) => '';

  @override
  String? audioUrl(String id, String kind, int mediaFlags) => null;
}
