import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_learn/src/learn_controller.dart';
import 'package:word_atlas_feature_learn/src/session_intent.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

/// 内存版进度端口：测试直接观察 saveProgress 后的最终落盘快照。
class FakeProgressStore implements ProgressStore {
  FakeProgressStore(this._progress, {AppSettings settings = const AppSettings()})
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

/// 固定词库 fixture：不访问网络，干扰项从同一批词中选取。
class FakeAtlasSource implements AtlasSource {
  FakeAtlasSource(this.refs);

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

List<WordRef> fixtureRefs() => const <WordRef>[
      WordRef(id: 'a1', word: 'apple', zh: 'n. 苹果', ipa: '', cefr: 2, topic: 0, media: 0, order: 0),
      WordRef(id: 'a2', word: 'banana', zh: 'n. 香蕉', ipa: '', cefr: 2, topic: 0, media: 0, order: 1),
      WordRef(id: 'a3', word: 'cherry', zh: 'n. 樱桃', ipa: '', cefr: 2, topic: 0, media: 0, order: 2),
      WordRef(id: 'a4', word: 'date', zh: 'n. 枣', ipa: '', cefr: 2, topic: 0, media: 0, order: 3),
      WordRef(id: 'a5', word: 'elder', zh: 'adj. 年长', ipa: '', cefr: 2, topic: 0, media: 0, order: 4),
      WordRef(id: 'a6', word: 'fig', zh: 'n. 无花果', ipa: '', cefr: 2, topic: 0, media: 0, order: 5),
      WordRef(id: 'a7', word: 'grape', zh: 'n. 葡萄', ipa: '', cefr: 2, topic: 0, media: 0, order: 6),
      WordRef(id: 'a8', word: 'honey', zh: 'n. 蜂蜜', ipa: '', cefr: 2, topic: 0, media: 0, order: 7),
    ];

String todayKey() {
  final now = DateTime.now();
  return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
}

ProviderContainer makeContainer(FakeProgressStore store, FakeAtlasSource source) =>
    ProviderContainer(
      overrides: [
        progressStoreProvider.overrideWithValue(store),
        atlasSourceProvider.overrideWithValue(source),
        fsrsSchedulerProvider.overrideWithValue(FsrsScheduler()),
        appSettingsProvider.overrideWithValue(const AppSettings()),
      ],
    );

void main() {
  setUp(PendingSessionIntent.clear);
  tearDown(PendingSessionIntent.clear);

  group('practice exempt 评分记账', () {
    test('exempt=true：cards 不写、r/c/n 不变、t 累加、mistakes 保留', () async {
      final card = FsrsScheduler().newCard(DateTime.now());
      final store = FakeProgressStore(Progress(cards: <String, CardState>{'a1': card}));
      final container = makeContainer(store, FakeAtlasSource(fixtureRefs()));
      addTearDown(container.dispose);
      PendingSessionIntent.set(const SessionIntent(reviewOnly: true, progressExempt: true));

      final provider = learnControllerProvider('a1');
      final initial = await container.read(provider.future);
      expect(initial.session.progressExempt, isTrue);

      // 固定 5 秒用时，避免依赖真实计时；答错以观察错词本更新。
      final notifier = container.read(provider.notifier);
      notifier.state = AsyncData(initial.copyWith(lastElapsedMs: 5000, correct: false));
      await notifier.rate(Rating.good);
      // 答错会插入 retry，因此显式结束后再验证完成分支同样不回写 r/c/n。
      await notifier.finish();

      final saved = store.progress;
      expect(saved.cards['a1'], card, reason: 'practice 不得改写 FSRS 卡片');
      final day = saved.days[todayKey()]!;
      expect(day.n, 0);
      expect(day.r, 0);
      expect(day.c, 0);
      expect(day.t, 5, reason: '真实学习时长照常计入');
      expect(saved.mistakes, <String>['a1']);
      expect(saved.session!.progressExempt, isTrue);
      expect(saved.session!.graded, <String, int>{'a1': Rating.good});
      expect(saved.session!.finished, isNotNull, reason: '单题会话评分后完成，仍需验证完成分支不回写 r/c/n');
    });

    test('exempt=false 对照组：正常写 cards 并按 r/c/n 记账', () async {
      final card = FsrsScheduler().newCard(DateTime.now());
      final store = FakeProgressStore(Progress(cards: <String, CardState>{'a1': card}));
      final container = makeContainer(store, FakeAtlasSource(fixtureRefs()));
      addTearDown(container.dispose);

      final provider = learnControllerProvider('a1');
      final initial = await container.read(provider.future);
      expect(initial.session.progressExempt, isFalse);

      final notifier = container.read(provider.notifier);
      notifier.state = AsyncData(initial.copyWith(lastElapsedMs: 5000, correct: true));
      await notifier.rate(Rating.good);

      final saved = store.progress;
      final reviewed = saved.cards['a1']!;
      expect(reviewed.reps, 1, reason: '普通复习必须推进 FSRS 调度');
      expect(reviewed.st, FsrsScheduler.stateLearning);
      expect(reviewed.due, greaterThan(card.due));
      final day = saved.days[todayKey()]!;
      expect(day.n, 0);
      expect(day.r, 1);
      expect(day.c, 1);
      expect(day.t, 5);
      expect(saved.mistakes, isEmpty, reason: '答对不移入错词本');
    });

    test('答错时两组都保留错词本与 retry，但只有普通会话写 cards', () async {
      for (final exempt in <bool>[true, false]) {
        final card = FsrsScheduler().newCard(DateTime.now());
        final store = FakeProgressStore(Progress(cards: <String, CardState>{'a1': card}));
        final container = makeContainer(store, FakeAtlasSource(fixtureRefs()));
        addTearDown(container.dispose);
        if (exempt) {
          PendingSessionIntent.set(const SessionIntent(reviewOnly: true, progressExempt: true));
        } else {
          PendingSessionIntent.clear();
        }

        final provider = learnControllerProvider('a1');
        final initial = await container.read(provider.future);
        final notifier = container.read(provider.notifier);
        notifier.state = AsyncData(initial.copyWith(lastElapsedMs: 2000, correct: false));
        await notifier.rate(Rating.again);

        final saved = store.progress;
        expect(saved.mistakes, <String>['a1']);
        expect(
          saved.session!.steps.whereType<StudyQuiz>().where((q) => q.retry).length,
          1,
          reason: '答错照常插入换题型 retry',
        );
        expect(saved.session!.finished, isNull);
        final day = saved.days[todayKey()]!;
        expect(day.t, 2);
        if (exempt) {
          expect(saved.cards['a1'], card);
          expect(day.r, 0);
          expect(day.c, 0);
        } else {
          expect(saved.cards['a1']!.reps, 1);
          expect(day.r, 1);
          expect(day.c, 0);
        }
      }
    });
  });

  group('SessionIntent 透传与恢复', () {
    test('progressExempt 落盘 JSON 往返一致，恢复会话保持 exempt', () async {
      final card = FsrsScheduler().newCard(DateTime.now());
      final store = FakeProgressStore(Progress(cards: <String, CardState>{'a1': card}));
      final source = FakeAtlasSource(fixtureRefs());
      PendingSessionIntent.set(const SessionIntent(reviewOnly: true, progressExempt: true));

      final first = makeContainer(store, source);
      addTearDown(first.dispose);
      final started = await first.read(learnControllerProvider('a1').future);
      expect(started.session.progressExempt, isTrue);

      final persisted = store.progress.session!;
      expect(persisted.progressExempt, isTrue);
      final decoded = ActiveSession.fromJson(
        jsonDecode(jsonEncode(persisted.toJson())) as Map<String, dynamic>,
      );
      expect(decoded, persisted);
      expect(decoded.progressExempt, isTrue);
      expect(PendingSessionIntent.peek(), isNull, reason: '意图一次性消费，不泄漏到下一轮');

      // 新容器模拟冷启动：无意图 + 空 key 走恢复分支。
      final second = makeContainer(store, source);
      addTearDown(second.dispose);
      final resumed = await second.read(learnControllerProvider('').future);
      expect(resumed.session.id, persisted.id);
      expect(resumed.session.progressExempt, isTrue);
      expect(resumed.session.index, 0);
      expect(resumed.session.finished, isNull);
    });
  });
}
