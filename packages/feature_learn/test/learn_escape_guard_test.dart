import 'package:auto_route/auto_route.dart';
// 测试桩需要 RouteMatcher 类型；该类未由 auto_route 公开导出。
// ignore: implementation_imports
import 'package:auto_route/src/matcher/route_matcher.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_learn/src/learn_controller.dart';
import 'package:word_atlas_feature_learn/src/learn_page.dart';
import 'package:word_atlas_feature_learn/src/session_intent.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

class _FakeProgressStore implements ProgressStore {
  _FakeProgressStore(this._progress);

  Progress _progress;

  @override
  Progress get progress => _progress;

  @override
  AppSettings get settings => const AppSettings();

  @override
  Future<void> saveProgress(Progress value) async => _progress = value;

  @override
  Future<void> saveSettings(AppSettings value) async {}

  @override
  Future<void> clear() async => _progress = const Progress();

  @override
  String exportBackup() => '';

  @override
  String exportAllBackups() => '';

  @override
  bool importBackup(String json) => false;

  @override
  int importedDatasetCount() => 0;
}

class _FakeAtlasSource implements AtlasSource {
  @override
  Future<AtlasInfo> loadIndex() async => AtlasInfo(
    id: 'fixture',
    name: 'Fixture',
    count: 2,
    examples: 0,
    illustrated: 0,
    chunk: 100,
    topics: const <List<String>>[],
    cefr: const <String>[],
  );

  @override
  Future<List<WordRef>> loadWordRefs() async => _refs();

  @override
  Future<List<WordEntry>> loadChunk(int chunkIndex) async => const [];

  @override
  String imageUrl(String id, {bool thumb = false}) => '';

  @override
  String? audioUrl(String id, String kind, int mediaFlags) => null;
}

/// 词库端口抛错：学习页 build 失败，落到错误态。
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

List<WordRef> _refs() => const <WordRef>[
  WordRef(
    id: 'a1',
    word: 'apple',
    zh: 'n. 苹果',
    ipa: '',
    cefr: 2,
    topic: 0,
    media: 0,
    order: 0,
  ),
  WordRef(
    id: 'a2',
    word: 'banana',
    zh: 'n. 香蕉',
    ipa: '',
    cefr: 2,
    topic: 0,
    media: 0,
    order: 1,
  ),
];

/// 拼写题单步会话。
LearnState _spellState() {
  final now = DateTime.now().millisecondsSinceEpoch;
  final refs = _refs();
  return LearnState(
    session: ActiveSession(
      id: 'esc-test',
      started: now,
      steps: [
        StudyStep.quiz(
          id: 'a1',
          kind: QuizKind.spell,
          options: const <String>[],
        ),
      ],
      index: 0,
      finished: null,
    ),
    refs: refs,
    byId: {for (final r in refs) r.id: r},
    entries: const <String, WordEntry>{},
    chunkSize: 100,
    settings: const AppSettings(expertRating: true),
    startedAt: now,
    dayKey:
        '${DateTime.now().year}-${DateTime.now().month.toString().padLeft(2, '0')}-${DateTime.now().day.toString().padLeft(2, '0')}',
    dayBaseline: const DayStat(),
  );
}

/// 只记录 pop 调用的测试路由；ESC 守卫生效时 pop 永远不会被调用。
class _RecordingStackRouter extends StackRouter {
  _RecordingStackRouter()
    : super(
        key: const ValueKey<String>('learn-test-router'),
        matchId: const ValueKey<String>('learn-test-router'),
      );

  int popCalls = 0;

  @override
  RouteCollection get routeCollection => throw UnimplementedError();

  @override
  RouteMatcher get matcher => throw UnimplementedError();

  @override
  bool get managedByWidget => true;

  @override
  RouteData get routeData => throw UnimplementedError();

  @override
  void updateRouteData(RouteData data) => throw UnimplementedError();

  @override
  void pop<T extends Object?>([T? result]) => popCalls++;
}

ProviderContainer _makeContainer(AtlasSource source) => ProviderContainer(
  overrides: [
    progressStoreProvider.overrideWithValue(
      _FakeProgressStore(const Progress()),
    ),
    atlasSourceProvider.overrideWithValue(source),
    fsrsSchedulerProvider.overrideWithValue(FsrsScheduler()),
    appSettingsProvider.overrideWithValue(const AppSettings()),
  ],
);

Future<void> _pumpSpellPage(
  WidgetTester tester,
  _RecordingStackRouter router,
  ProviderContainer container,
) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TranslationProvider(
        child: MaterialApp(
          home: StackRouterScope(
            controller: router,
            stateHash: 0,
            child: const LearnPage(ids: 'a1'),
          ),
        ),
      ),
    ),
  );
  await container.read(learnControllerProvider('a1').future);
  // 等真实 controller build 完成后覆盖为拼写题状态，绕开随机题型。
  container.read(learnControllerProvider('a1').notifier).state = AsyncData(
    _spellState(),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(PendingSessionIntent.clear);
  tearDown(PendingSessionIntent.clear);

  testWidgets('拼写输入中按 ESC 不关闭页面（守卫生效）', (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(() => tester.view.reset());
    final router = _RecordingStackRouter();
    final container = _makeContainer(_FakeAtlasSource());
    addTearDown(container.dispose);
    await _pumpSpellPage(tester, router, container);

    expect(find.byType(TextField), findsOneWidget);
    await tester.tap(find.byType(TextField));
    await tester.pump();
    // 输入框聚焦后，页面级快捷键判定为「正在输入」。
    expect(isEditableTextFocused(), isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(router.popCalls, 0, reason: '拼写输入中 ESC 不得 pop 丢会话进度');
    expect(find.byType(TextField), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('输入框未聚焦时 ESC 仍可关闭页面', (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(() => tester.view.reset());
    final router = _RecordingStackRouter();
    final container = _makeContainer(_FakeAtlasSource());
    addTearDown(container.dispose);
    await _pumpSpellPage(tester, router, container);

    // 页面级 Focus autofocus 持有焦点，未处于输入态。
    expect(isEditableTextFocused(), isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(router.popCalls, 1, reason: '非输入态 ESC 仍应关闭页面');
  });

  testWidgets('错误态渲染友好文案、重试按钮与异常详情', (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(() => tester.view.reset());
    final container = _makeContainer(_ThrowingAtlasSource());
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TranslationProvider(
          child: MaterialApp(
            home: StackRouterScope(
              controller: _RecordingStackRouter(),
              stateHash: 0,
              child: const LearnPage(ids: 'a1'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.error_outline), findsOneWidget);
    expect(find.text(t.lookup.error), findsOneWidget);
    final retry = find.widgetWithText(FilledButton, t.common.retry);
    expect(retry, findsOneWidget);
    // 原始异常降级为次要详情。
    expect(find.textContaining('boom'), findsOneWidget);

    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
    expect(find.widgetWithText(FilledButton, t.common.retry), findsOneWidget);
  });
}
