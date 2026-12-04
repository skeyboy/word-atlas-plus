import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_learn/src/learn_controller.dart';
import 'package:word_atlas_feature_learn/src/learn_page.dart';
import 'package:word_atlas_feature_learn/src/session_intent.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

/// 内存进度端口：直接观察评分后落盘的 DayStat。
class _FakeProgressStore implements ProgressStore {
  _FakeProgressStore(this._progress, {AppSettings settings = const AppSettings()})
      : _settings = settings;

  Progress _progress;
  AppSettings _settings;

  @override
  Progress get progress => _progress;

  @override
  AppSettings get settings => _settings;

  @override
  Future<void> saveProgress(Progress value) async => _progress = value;

  @override
  Future<void> saveSettings(AppSettings value) async => _settings = value;

  @override
  Future<void> clear() async => _progress = const Progress();

  @override
  String exportBackup() => jsonEncode(_progress.toJson());

  @override
  String exportAllBackups() => jsonEncode(<String, dynamic>{
        'word-atlas-open': _progress.toJson(),
      });

  @override
  bool importBackup(String json) => false;

  @override
  int importedDatasetCount() => 0;
}

/// 固定词库：不访问网络。
class _FakeAtlasSource implements AtlasSource {
  _FakeAtlasSource(this.refs);

  final List<WordRef> refs;

  @override
  Future<AtlasInfo> loadIndex() async => AtlasInfo(
        id: 'fixture',
        name: 'Fixture',
        count: refs.length,
        examples: 0,
        illustrated: 0,
        chunk: 100,
        topics: const <List<String>>[],
        cefr: const <String>[],
      );

  @override
  Future<List<WordRef>> loadWordRefs() async => refs;

  @override
  Future<List<WordEntry>> loadChunk(int chunkIndex) async => [
        for (final r in refs.skip(chunkIndex * 100).take(100))
          WordEntry(
            id: r.id,
            w: r.word,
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

List<WordRef> _refs() => const <WordRef>[
      WordRef(id: 'a1', word: 'apple', zh: 'n. 苹果', ipa: '', cefr: 2, topic: 0, media: 0, order: 0),
      WordRef(id: 'a2', word: 'banana', zh: 'n. 香蕉', ipa: '', cefr: 2, topic: 0, media: 0, order: 1),
    ];

String _todayKey() {
  final now = DateTime.now();
  return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
}

/// 单题手写状态：绕开随机题型，精确控制 startedAt（模拟后台 5 分钟）。
LearnState _quizState({
  required int startedAt,
  QuizKind kind = QuizKind.meaning,
  bool finished = false,
}) {
  final now = DateTime.now().millisecondsSinceEpoch;
  final refs = _refs();
  return LearnState(
    session: ActiveSession(
      id: 'clock-test',
      started: now,
      steps: [
        StudyStep.quiz(
          id: 'a1',
          kind: kind,
          options: kind == QuizKind.spell
              ? const <String>[]
              : const <String>['a1', 'a2'],
        ),
      ],
      index: 0,
      // 手动评分模式：避免 select/submitSpell 触发自动评分的异步定时器。
      finished: finished ? now : null,
    ),
    refs: refs,
    byId: {for (final r in refs) r.id: r},
    entries: const <String, WordEntry>{},
    chunkSize: 100,
    settings: const AppSettings(expertRating: true),
    startedAt: startedAt,
    dayKey: _todayKey(),
    dayBaseline: const DayStat(),
  );
}

ProviderContainer _makeContainer(_FakeProgressStore store) => ProviderContainer(
      overrides: [
        progressStoreProvider.overrideWithValue(store),
        atlasSourceProvider.overrideWithValue(_FakeAtlasSource(_refs())),
        fsrsSchedulerProvider.overrideWithValue(FsrsScheduler()),
        appSettingsProvider.overrideWithValue(const AppSettings()),
      ],
    );

/// 记录真实页面的生命周期回调是否只调用一次 resyncClock。
class _SpyLearnController extends LearnController {
  int resyncCalls = 0;

  @override
  Future<LearnState> build(String key) async => _quizState(
        startedAt: DateTime.now().millisecondsSinceEpoch,
      );

  @override
  void resyncClock() {
    resyncCalls++;
    super.resyncClock();
  }
}

void main() {
  setUp(PendingSessionIntent.clear);
  tearDown(PendingSessionIntent.clear);

  test('后台 5 分钟后 resyncClock() 再作答，推荐等级 good 而非 hard', () async {
    final store = _FakeProgressStore(const Progress());
    final container = _makeContainer(store);
    addTearDown(container.dispose);

    final provider = learnControllerProvider('a1');
    final notifier = container.read(provider.notifier);
    await container.read(provider.future); // 等 build 完成，避免异步覆盖手动状态

    final before = DateTime.now().millisecondsSinceEpoch - 5 * 60 * 1000;
    notifier.state = AsyncData(_quizState(startedAt: before));
    notifier.resyncClock(); // 模拟从后台 resumed

    final resumed = notifier.state.requireValue;
    expect(
      resumed.startedAt,
      greaterThan(DateTime.now().millisecondsSinceEpoch - 5000),
      reason: '恢复时必须把计时起点刷新到当前时刻',
    );

    notifier.select('a1');
    final answered = notifier.state.requireValue;
    expect(answered.correct, isTrue);
    expect(answered.lastElapsedMs, lessThan(5000));
    expect(
      answered.recommendedGrade,
      Rating.good,
      reason: '5 分钟离线时间不能被算成慢答，否则答对也判 hard',
    );

    await notifier.rate(Rating.good);
    final day = store.progress.days[_todayKey()]!;
    expect(day.t, lessThan(10), reason: '恢复后只计真实作答时间，不应顶到 90s');
  });

  test('已完成会话 resyncClock() 不再改状态（幂等）', () async {
    final container = _makeContainer(_FakeProgressStore(const Progress()));
    addTearDown(container.dispose);

    final notifier = container.read(learnControllerProvider('a1').notifier);
    await container.read(learnControllerProvider('a1').future);
    final done = _quizState(
      startedAt: DateTime.now().millisecondsSinceEpoch - 5 * 60 * 1000,
      finished: true,
    );
    notifier.state = AsyncData(done);

    notifier.resyncClock();
    notifier.resyncClock();

    expect(identical(notifier.state.value, done), isTrue);
    expect(notifier.state.requireValue.startedAt, done.startedAt);
  });

  test('未加载或题目未就绪时 resyncClock() 不抛异常也不改状态', () async {
    final container = _makeContainer(_FakeProgressStore(const Progress()));
    addTearDown(container.dispose);

    final notifier = container.read(learnControllerProvider('a1').notifier);
    await container.read(learnControllerProvider('a1').future);

    notifier.state = const AsyncLoading<LearnState>();
    expect(notifier.resyncClock, returnsNormally);
    expect(notifier.state is AsyncLoading<LearnState>, isTrue);

    notifier.state = AsyncError<LearnState>(StateError('boom'), StackTrace.empty);
    expect(notifier.resyncClock, returnsNormally);
    expect(notifier.state is AsyncError<LearnState>, isTrue);
  });

  test('超长耗时的 _elapsed 被 90s 夹住，DayStat.t 不按离线时长累计', () async {
    final store = _FakeProgressStore(const Progress());
    final container = _makeContainer(store);
    addTearDown(container.dispose);

    final provider = learnControllerProvider('a1');
    final notifier = container.read(provider.notifier);
    await container.read(provider.future);

    // 不调用 resyncClock：模拟没有生命周期校正时的极端时长。
    notifier.state = AsyncData(
      _quizState(startedAt: DateTime.now().millisecondsSinceEpoch - 5 * 60 * 1000),
    );
    notifier.select('a1');
    expect(
      notifier.state.requireValue.lastElapsedMs,
      90_000,
      reason: '_elapsed 上限为 90s，不能把 5 分钟离线时间直接交给 gradeFor',
    );

    await notifier.rate(Rating.good);
    final day = store.progress.days[_todayKey()]!;
    expect(day.t, 90, reason: '记账上限为 90s，不能按 300s 累加');
  });

  testWidgets('AppLifecycleState.resumed 触发且仅触发一次时钟校正', (tester) async {
    final spy = _SpyLearnController();
    final container = ProviderContainer(
      overrides: [
        learnControllerProvider.overrideWith2((key) => spy),
        progressStoreProvider.overrideWithValue(_FakeProgressStore(const Progress())),
        atlasSourceProvider.overrideWithValue(_FakeAtlasSource(_refs())),
        fsrsSchedulerProvider.overrideWithValue(FsrsScheduler()),
        appSettingsProvider.overrideWithValue(const AppSettings()),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TranslationProvider(
          child: MaterialApp(home: LearnPage(ids: 'a1')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(spy.resyncCalls, 0, reason: '首帧渲染不应触发恢复校正');
    WidgetsBinding.instance.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    expect(spy.resyncCalls, 0, reason: '进后台不校正，回到前台才校正');
    WidgetsBinding.instance.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(spy.resyncCalls, 1, reason: '一次 resumed 只校正一次');
    WidgetsBinding.instance.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    expect(spy.resyncCalls, 1, reason: '无关生命周期变化不重复校正');
  });

  test('正常作答时长的评分档位不受 90s 上限影响', () async {
    final container = _makeContainer(_FakeProgressStore(const Progress()));
    addTearDown(container.dispose);
    final provider = learnControllerProvider('a1');
    final notifier = container.read(provider.notifier);
    await container.read(provider.future);

    final now = DateTime.now().millisecondsSinceEpoch;
    notifier.state = AsyncData(_quizState(startedAt: now - 3000));
    notifier.select('a1');
    expect(notifier.state.requireValue.recommendedGrade, Rating.good);

    final spellState = _quizState(
      startedAt: DateTime.now().millisecondsSinceEpoch - 10_000,
      kind: QuizKind.spell,
    );
    notifier.state = AsyncData(spellState);
    notifier.submitSpell('apple');
    expect(
      notifier.state.requireValue.recommendedGrade,
      Rating.good,
      reason: '拼写题 10s 在正常区间（6s~20s），仍应为 good',
    );

    notifier.state = AsyncData(
      _quizState(
        startedAt: DateTime.now().millisecondsSinceEpoch - 3000,
        kind: QuizKind.spell,
      ),
    );
    notifier.submitSpell('apple');
    expect(
      notifier.state.requireValue.recommendedGrade,
      Rating.easy,
      reason: '拼写题 3s 的快速作答档位保持不变',
    );
  });
}
