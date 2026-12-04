import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_practice/feature_practice.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

/// 固定几道 5 字符单词，方便按 WPM = (字符/5)/(秒/60) 推算正常区间。
const List<String> _kWords = <String>['apple', 'beach', 'cloud'];

class _ClockAtlasSource implements AtlasSource {
  const _ClockAtlasSource(this.words);

  final List<String> words;

  @override
  Future<AtlasInfo> loadIndex() async => AtlasInfo(
        id: 'clock-test',
        name: 'clock-test',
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

class _ClockProgressStore implements ProgressStore {
  _ClockProgressStore(this.words)
      : progress = Progress(
          cards: {
            for (var i = 0; i < words.length; i++)
              'w$i': CardState(due: 0, seen: 1, last: i + 1),
          },
        );

  final List<String> words;
  Progress progress;
  int saveCalls = 0;

  @override
  AppSettings get settings => const AppSettings();

  @override
  Future<void> saveProgress(Progress value) async {
    saveCalls++;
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

class _NoopParaphraseSource implements ParaphraseSource {
  @override
  Future<List<ParaphraseLevel>> load() async => const <ParaphraseLevel>[];

  @override
  void invalidate() {}
}

class _NoopConfusableSource implements ConfusableSource {
  @override
  Future<List<ConfusableGroup>> load() async => const <ConfusableGroup>[];

  @override
  void invalidate() {}
}

ProviderContainer _containerFor(_ClockProgressStore store) => ProviderContainer(
      overrides: [
        progressStoreProvider.overrideWithValue(store),
        atlasSourceProvider.overrideWithValue(_ClockAtlasSource(store.words)),
        paraphraseSourceProvider.overrideWithValue(_NoopParaphraseSource()),
        confusableSourceProvider.overrideWithValue(_NoopConfusableSource()),
      ],
    );

String get _providerKey =>
    practiceKey(PracticeMode.word, PracticeScope.recent);

Future<PracticeController> _buildNotifier(ProviderContainer container) async {
  final provider = practiceControllerProvider(_providerKey);
  final notifier = container.read(provider.notifier);
  await container.read(provider.future);
  return notifier;
}

const PracticeItem _item = PracticeItem(
  id: 'a',
  word: 'hello',
  zh: '你好',
  ipa: '',
  media: 0,
  target: 'hello',
);

/// 从工作目录向上找源码文件，兼容从仓库根或包目录运行 flutter test。
String _readSource(String fileName) {
  final relatives = <String>[
    'lib/src/$fileName',
    'packages/feature_practice/lib/src/$fileName',
    '../feature_practice/lib/src/$fileName',
  ];
  var dir = Directory.current;
  for (var i = 0; i < 8; i++) {
    for (final rel in relatives) {
      final file = File('${dir.path}/$rel');
      if (file.existsSync()) return file.readAsStringSync();
    }
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  throw StateError('找不到源码文件 $fileName（cwd=${Directory.current.path}）');
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  group('后台时长不再污染计时', () {
    test('后台 10 分钟后 resyncClock 把进行中题的起点重置为当前时间', () async {
      final container = _containerFor(_ClockProgressStore(_kWords));
      addTearDown(container.dispose);
      final notifier = await _buildNotifier(container);

      final past =
          DateTime.now().millisecondsSinceEpoch - 10 * 60 * 1000;
      notifier.state = AsyncData(
        notifier.state.value!.copyWith(currentStartMs: past),
      );
      // 未校准时实时用时被 90s 上限截断，而不是 600s。
      expect(notifier.state.value!.liveElapsedMs, kPracticeLiveElapsedCapMs);

      final beforeCall = DateTime.now().millisecondsSinceEpoch;
      notifier.resyncClock();
      final after = notifier.state.value!.currentStartMs;
      expect(after, greaterThanOrEqualTo(beforeCall));
      expect(after - beforeCall, lessThan(2000));
      expect(notifier.state.value!.liveElapsedMs, lessThan(2000));
    });

    test('已完成题调用 resyncClock 不重置起点（幂等）', () async {
      final container = _containerFor(_ClockProgressStore(_kWords));
      addTearDown(container.dispose);
      final notifier = await _buildNotifier(container);

      final fixed = DateTime.now().millisecondsSinceEpoch - 10 * 60 * 1000;
      notifier.state = AsyncData(
        notifier.state.value!.copyWith(currentStartMs: fixed, finished: true),
      );
      notifier.resyncClock();
      notifier.resyncClock();
      expect(notifier.state.value!.currentStartMs, fixed);
      expect(notifier.state.value!.liveElapsedMs, 0);
    });

    test('进行中题重复 resyncClock 始终保持在最近一次调用时刻附近', () async {
      final container = _containerFor(_ClockProgressStore(_kWords));
      addTearDown(container.dispose);
      final notifier = await _buildNotifier(container);

      final first = DateTime.now().millisecondsSinceEpoch;
      notifier.resyncClock();
      final t1 = notifier.state.value!.currentStartMs;
      expect(t1, greaterThanOrEqualTo(first));
      notifier.resyncClock();
      final t2 = notifier.state.value!.currentStartMs;
      expect(t2, greaterThanOrEqualTo(t1));
      expect(t2 - first, lessThan(2000));
    });

    test('后台 10 分钟后 resyncClock 再作答，落盘 WPM 正常且用时不含后台时长', () async {
      final container = _containerFor(_ClockProgressStore(_kWords));
      addTearDown(container.dispose);
      final notifier = await _buildNotifier(container);

      // 模拟打字到一半切后台 10 分钟。
      final past = DateTime.now().millisecondsSinceEpoch - 10 * 60 * 1000;
      notifier.state = AsyncData(
        notifier.state.value!.copyWith(currentStartMs: past),
      );
      // 回到前台：生命周期回调会调用 resyncClock。
      notifier.resyncClock();
      expect(notifier.state.value!.currentStartMs, greaterThan(past));

      for (var i = 0; i < _kWords.length; i++) {
        final s = notifier.state.value!;
        notifier.input(s.current!.target);
        // 模拟每题正常作答 1 秒。
        final afterInput = notifier.state.value!;
        notifier.state = AsyncData(
          afterInput.copyWith(
            currentStartMs: DateTime.now().millisecondsSinceEpoch - 1000,
          ),
        );
        await notifier.submit();
      }

      final finalState = notifier.state.value!;
      expect(finalState.finished, isTrue);
      // 3 题 × 约 1s：远小于被后台污染的 600s。
      expect(finalState.elapsedMs, lessThan(10000));
      expect(finalState.elapsedMs, greaterThanOrEqualTo(3 * 1000));
      final record = container
          .read(progressStoreProvider)
          .progress
          .typing
          .single;
      expect(record.items, _kWords.length);
      expect(record.accuracy, 1.0);
      // 15 字符 / 3 秒 ≈ 60 WPM；后台污染会接近 0。
      expect(record.wpm, greaterThan(30));
      expect(record.wpm, lessThan(150));
    });

    test('容器销毁后 resyncClock 受 ref.mounted 保护，不抛异常也不改状态', () async {
      final store = _ClockProgressStore(_kWords);
      final container = _containerFor(store);
      final notifier = await _buildNotifier(container);
      final fixed = DateTime.now().millisecondsSinceEpoch - 60000;
      notifier.state = AsyncData(
        notifier.state.value!.copyWith(currentStartMs: fixed),
      );

      container.dispose();
      expect(() => notifier.resyncClock(), returnsNormally);
      expect(store.saveCalls, 0);
      expect(fixed, lessThan(DateTime.now().millisecondsSinceEpoch));
    });
  });

  group('liveElapsedMs 上限', () {
    test('超过 90 秒截断到上限，正常时长保持原值', () {
      final now = DateTime.now().millisecondsSinceEpoch;
      final capped = PracticeState(
        mode: PracticeMode.word,
        items: const [_item],
        currentStartMs: now - 120 * 1000,
      );
      expect(capped.liveElapsedMs, kPracticeLiveElapsedCapMs);
      expect(kPracticeLiveElapsedCapMs, 90000);

      final normal = PracticeState(
        mode: PracticeMode.word,
        items: const [_item],
        currentStartMs: now - 5000,
      );
      expect(normal.liveElapsedMs, greaterThanOrEqualTo(5000));
      expect(normal.liveElapsedMs, lessThan(6000));
    });

    test('时钟回拨返回 0，已结束题返回 0', () {
      final now = DateTime.now().millisecondsSinceEpoch;
      final rollback = PracticeState(
        mode: PracticeMode.word,
        items: const [_item],
        currentStartMs: now + 60 * 1000,
      );
      expect(rollback.liveElapsedMs, 0);

      final finished = PracticeState(
        mode: PracticeMode.word,
        items: const [_item],
        currentStartMs: now - 120 * 1000,
        finished: true,
      );
      expect(finished.liveElapsedMs, 0);
      expect(finished.totalElapsedMs, 0);
    });
  });

  group('Timer 回调顺序（源码断言）', () {
    test('两个 Timer 回调都先判断 mounted 再 ref.read', () {
      final src = _readSource('practice_page.dart');

      final ticker = src.indexOf('Timer.periodic');
      expect(ticker, greaterThanOrEqualTo(0));
      final tickerGuard = src.indexOf('if (!mounted) return;', ticker);
      final tickerRead = src.indexOf('ref.read(', ticker);
      expect(tickerGuard, greaterThanOrEqualTo(0));
      expect(tickerRead, greaterThan(tickerGuard));

      final auto = src.indexOf('kPracticeAutoAdvanceDelayMs');
      expect(auto, greaterThanOrEqualTo(0));
      final autoGuard = src.indexOf('if (!mounted) return;', auto);
      final autoRead = src.indexOf('ref.read(', auto);
      expect(autoGuard, greaterThanOrEqualTo(0));
      expect(autoRead, greaterThan(autoGuard));
    });

    test('页面混入 WidgetsBindingObserver 且 initState/dispose 成对注册注销', () {
      final src = _readSource('practice_page.dart');
      expect(src, contains('with WidgetsBindingObserver'));
      expect(src, contains('WidgetsBinding.instance.addObserver(this)'));
      expect(src, contains('WidgetsBinding.instance.removeObserver(this)'));
      expect(src, contains('AppLifecycleState.resumed'));
      expect(src, contains('.resyncClock()'));
    });
  });

  group('Widget 层回归', () {
    Future<void> pumpPage(
      WidgetTester tester,
      ProviderContainer container,
    ) async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: TranslationProvider(
            child: MaterialApp(home: PracticePage()),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('回到前台（resumed）会调用 resyncClock 校准进行中题的起点',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(() => tester.view.reset());

      final store = _ClockProgressStore(_kWords);
      final container = _containerFor(store);
      addTearDown(container.dispose);
      await pumpPage(tester, container);

      final notifier =
          container.read(practiceControllerProvider(_providerKey).notifier);
      final past = DateTime.now().millisecondsSinceEpoch - 10 * 60 * 1000;
      notifier.state = AsyncData(
        notifier.state.value!.copyWith(currentStartMs: past),
      );

      // WidgetsBinding 会把 resumed 派发给所有 WidgetsBindingObserver。
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      final after = notifier.state.value!.currentStartMs;
      expect(after, greaterThan(past));
      expect(DateTime.now().millisecondsSinceEpoch - after, lessThan(2000));
      expect(tester.takeException(), isNull);
    });

    testWidgets('页面销毁后继续走时不抛异常、不重建 provider', (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(() => tester.view.reset());

      final store = _ClockProgressStore(_kWords);
      final container = _containerFor(store);
      addTearDown(container.dispose);
      await pumpPage(tester, container);

      final before = store.saveCalls;
      // pop / 切 tab 后页面 dispose；Timer 的 mounted 守卫由源码断言覆盖。
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
      expect(store.saveCalls, before);
    });
  });
}
