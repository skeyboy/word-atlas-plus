import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_today/src/today_controller.dart';
import 'package:word_atlas_feature_today/src/today_logic.dart';
import 'package:word_atlas_feature_today/src/today_page.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

/// 可推进的测试时钟：替代 [todayClock]，用来模拟跨零点后台恢复。
class _Clock {
  _Clock(this.now);

  DateTime now;
}

class _FakeSource implements AtlasSource {
  _FakeSource(this.refs);

  final List<WordRef> refs;
  int indexLoads = 0;

  @override
  Future<AtlasInfo> loadIndex() async {
    indexLoads++;
    return const AtlasInfo(
      id: 'word-atlas-open',
      name: 'resume-test',
      count: 12,
      examples: 12,
      illustrated: 12,
      topics: [
        ['weather', 'Weather'],
      ],
      cefr: ['A1', 'B1'],
    );
  }

  @override
  Future<List<WordRef>> loadWordRefs() async => refs;

  @override
  Future<List<WordEntry>> loadChunk(int chunkIndex) async => const <WordEntry>[];

  @override
  String imageUrl(String id, {bool thumb = false}) => 'https://test.local/$id';

  @override
  String? audioUrl(String id, String kind, int mediaFlags) => null;
}

class _FakeStore implements ProgressStore {
  _FakeStore(this.progress);

  @override
  Progress progress;

  @override
  AppSettings settings = const AppSettings(dailyNew: 4, splash: false);

  @override
  Future<void> saveProgress(Progress value) async => progress = value;

  @override
  Future<void> saveSettings(AppSettings value) async => settings = value;

  @override
  Future<void> clear() async {}

  @override
  String exportBackup() => '{}';

  @override
  String exportAllBackups() => '{}';

  @override
  bool importBackup(String json) => false;

  @override
  int importedDatasetCount() => 0;
}

List<WordRef> _refs() => [
      for (var i = 0; i < 12; i++)
        WordRef(
          id: 'w$i',
          word: 'word$i',
          zh: '释义$i',
          ipa: 'ipa',
          cefr: 3,
          topic: 0,
          media: MediaFlag.img,
          order: i,
        ),
    ];

/// 找到一对「今日一词不同」的相邻日期，避免哈希碰撞让断言偶然失效。
(DateTime, DateTime) _twoDaysWithDifferentWotd(List<WordRef> refs) {
  var day = DateTime(2026, 12, 1, 23, 55);
  for (var i = 0; i < 60; i++) {
    final next = day.add(const Duration(days: 1));
    if (wordOfTheDay(refs, day)?.id != wordOfTheDay(refs, next)?.id) {
      return (day, next);
    }
    day = next;
  }
  throw StateError('未找到今日一词不同的相邻日期');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final originalClock = todayClock;
  final refs = _refs();
  final (day1, day2) = _twoDaysWithDifferentWotd(refs);

  late _Clock clock;
  late _FakeSource source;
  late _FakeStore store;
  late ProviderContainer container;

  setUp(() {
    clock = _Clock(day1);
    todayClock = () => clock.now;
    // 第一天新词额度已用完，第二天额度恢复：计划必须随日期变化。
    store = _FakeStore(
      Progress(days: {dayKeyOf(day1): const DayStat(n: 4, r: 2)}),
    );
    source = _FakeSource(refs);
    container = ProviderContainer(
      overrides: [
        progressStoreProvider.overrideWithValue(store),
        atlasSourceProvider.overrideWithValue(source),
        fsrsSchedulerProvider.overrideWithValue(
          FsrsScheduler(enableFuzz: false),
        ),
        todayNowProvider.overrideWith((ref) => clock.now),
      ],
    );
    addTearDown(container.dispose);
  });

  tearDown(() => todayClock = originalClock);

  /// 模拟页面在 resumed 检测到跨天后的失效动作。
  void crossDay() {
    clock.now = day2;
    container.invalidate(todayNowProvider);
    container.invalidate(todayControllerProvider);
  }

  group('跨零点后台恢复', () {
    test('跨天失效后今日一词随新日期重算', () async {
      final before = await container.read(todayControllerProvider.future);
      expect(source.indexLoads, 1);

      crossDay();

      final after = await container.read(todayControllerProvider.future);
      expect(source.indexLoads, 2, reason: '跨天必须真正重建今日控制器');
      expect(after.wordOfDay, isNotNull);
      expect(after.wordOfDay!.id, isNot(before.wordOfDay?.id));
      expect(
        after.wordOfDay!.id,
        wordOfTheDay(refs, day2)!.id,
        reason: '重建后应命中新日期的今日一词',
      );
    });

    test('跨天失效后今日计划按新日期重新生成', () async {
      final before = await container.read(todayControllerProvider.future);
      expect(before.newIds, isEmpty, reason: '第一天新词额度已用完');
      expect(before.weekBars.last.isToday, isTrue);

      crossDay();

      final after = await container.read(todayControllerProvider.future);
      expect(after.newIds, hasLength(4), reason: '第二天恢复每日新词额度');
      expect(after.newIds, isNot(before.newIds));
      expect(
        after.weekBars.last.day,
        DateTime(day2.year, day2.month, day2.day),
        reason: '近 7 天柱状图必须以新日期为今天',
      );
    });
  });

  group('页面生命周期接入', () {
    Future<void> pumpToday(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            progressStoreProvider.overrideWithValue(store),
            atlasSourceProvider.overrideWithValue(source),
            fsrsSchedulerProvider.overrideWithValue(
              FsrsScheduler(enableFuzz: false),
            ),
            todayNowProvider.overrideWith((ref) => clock.now),
          ],
          child: TranslationProvider(
            child: MaterialApp(home: TodayPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    /// 直接分发平台生命周期事件（Flutter test 未提供便捷 API）。
    void resume() {
      // ignore: invalid_use_of_protected_member
      WidgetsBinding.instance
          .handleAppLifecycleStateChanged(AppLifecycleState.paused);
      // ignore: invalid_use_of_protected_member
      WidgetsBinding.instance
          .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    }

    testWidgets('同天 resume 不失效今日控制器，只更新问候语', (tester) async {
      clock.now = DateTime(day1.year, day1.month, day1.day, 10, 30);
      await pumpToday(tester);
      expect(find.text(t.today.greetMorning), findsOneWidget);
      expect(source.indexLoads, 1);

      // 同一天内跨时段：只更新问候语，不重算今日数据。
      clock.now = DateTime(day1.year, day1.month, day1.day, 11, 30);
      resume();
      await tester.pumpAndSettle();

      expect(find.text(t.today.greetNoon), findsOneWidget);
      expect(source.indexLoads, 1, reason: '同天 resumed 不得重复构建今日控制器');
    });

    testWidgets('跨天 resume 使今日页数据随新日期重建', (tester) async {
      await pumpToday(tester);
      final scope = ProviderScope.containerOf(
        tester.element(find.byType(TodayPage)),
        listen: false,
      );
      final before = scope.read(todayControllerProvider).value!;
      expect(source.indexLoads, 1);

      // 锁屏过夜：次日清晨解锁，日期键变化且时段为上午。
      clock.now = DateTime(day2.year, day2.month, day2.day, 8, 5);
      resume();
      // 预取有 800ms 延迟，推进一次假时钟再 settle，避免遗留 pending timer。
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      final after = scope.read(todayControllerProvider).value!;
      expect(source.indexLoads, 2, reason: '跨天 resumed 必须失效今日控制器');
      expect(after.wordOfDay!.id, isNot(before.wordOfDay!.id));
      expect(after.newIds, hasLength(4));
      expect(find.text(t.today.greetMorning), findsOneWidget);
    });

    testWidgets('页面 dispose 后生命周期回调不再触碰 ref', (tester) async {
      await pumpToday(tester);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();

      // 页面已卸载，observer 应已注销；分发事件不得抛异常。
      resume();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
