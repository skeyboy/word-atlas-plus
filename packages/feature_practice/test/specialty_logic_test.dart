import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_practice/src/specialty_logic.dart';

/// 全部为合成数据；线上专项 JSON 为未授权私有内容，不进测试 fixture。
ParaphraseQuestion _question(int correctIndex) => ParaphraseQuestion(
      word: 'significant',
      source: 'The change was significant.',
      key: 'significant',
      paraphrase: 'The change was remarkable.',
      answer: '$correctIndex',
      options: const <String>['remarkable', 'tiny', 'plain', 'hidden'],
      note: 'significant ≈ remarkable',
      cefr: 'B2',
    );

ParaphraseRun _runWith(List<int> selections) {
  var run = ParaphraseRun(
    questions: [for (var i = 0; i < 4; i++) _question(0)],
  );
  for (final selection in selections) {
    run = run.select(selection).check().next();
  }
  return run;
}

ConfusableQuiz _quiz(String answer) => ConfusableQuiz(
      prompt: '___ to the new rule',
      options: const <String>['adapt', 'adopt'],
      answer: answer,
      explanation: 'adapt to',
    );

ConfusableGroup _group(
  String id, {
  String word = 'adapt',
  String zh = '适应',
  String cefr = '',
}) =>
    ConfusableGroup(
      id: id,
      words: [ConfusableWord(word: word, zh: zh, cefr: cefr)],
      core: '$word vs adopt',
      cefr: cefr,
      quizzes: [
        _quiz('0'),
        _quiz('0'),
        _quiz('0'),
      ],
    );

class _FakeProgressStore implements ProgressStore {
  Progress progress = const Progress();
  AppSettings appSettings = const AppSettings();
  bool failSave = false;

  @override
  Future<void> saveProgress(Progress value) async {
    if (failSave) throw StateError('disk full');
    progress = value;
  }

  @override
  AppSettings get settings => appSettings;

  @override
  Future<void> saveSettings(AppSettings value) async => appSettings = value;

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

class _ReadOnlyProgressStore extends _FakeProgressStore {
  @override
  Future<void> saveProgress(Progress value) async {}
}

void main() {
  group('同义替换逐题作答', () {
    test('空数据：0 题 0 星，不会越界', () {
      final run = ParaphraseRun(questions: const <ParaphraseQuestion>[]);
      expect(run.total, 0);
      expect(run.correctCount, 0);
      expect(run.stars, 0);
      expect(run.current, isNull);
      expect(run.wrongIndices, isEmpty);
      expect(paraphraseLevelStars(null), 0);
    });

    test('全对：4 题 3 星且无错题', () {
      final run = _runWith(const [0, 0, 0, 0]);
      expect(run.correctCount, 4);
      expect(run.stars, 3);
      expect(run.wrongIndices, isEmpty);
      expect(ParaphraseRun.onlyWrong(run).total, 0);
    });

    test('错 1 题：2 星，错题重练只剩 1 题', () {
      final run = _runWith(const [0, 0, 0, 1]);
      expect(run.correctCount, 3);
      expect(run.stars, 2);
      expect(run.wrongIndices, <int>[3]);
      expect(ParaphraseRun.onlyWrong(run).total, 1);
    });

    test('错 2 题：1 星', () {
      final run = _runWith(const [0, 0, 2, 3]);
      expect(run.correctCount, 2);
      expect(run.stars, 1);
      expect(run.wrongIndices, <int>[2, 3]);
    });

    test('未作答不判对，选项来自 paraphraseOptions', () {
      final run = ParaphraseRun(questions: [_question(0)]);
      expect(run.isCorrectAt(0), isFalse);
      expect(run.optionsOf(_question(0)).first, 'remarkable');
      expect(run.select(0).currentSelection, 0);
    });

    test('check() 未作答不生效、重复调用幂等；next() 到末尾不再越界', () {
      var run = ParaphraseRun(
        questions: [_question(0), _question(0)],
      );
      expect(run.check().checked, isFalse);

      run = run.select(0).check();
      final again = run.check();
      expect(again.checked, isTrue);
      expect(again.index, run.index);
      expect(again.selections, run.selections);

      run = run.next();
      expect(run.index, 1);
      expect(run.finished, isFalse);
      run = run.select(0).check().next();
      expect(run.index, 2);
      expect(run.finished, isTrue);
      expect(run.hasCurrent, isFalse);
      expect(run.current, isNull);

      final beyond = run.next();
      expect(beyond.index, 2);
      expect(beyond.finished, isTrue);
      expect(run.select(0), same(run));
    });
  });

  group('易混词小测与筛选', () {
    test('全对并通过；错 1 题不足以通过', () {
      final allRight = ConfusableQuizRun(
        questions: [_quiz('0'), _quiz('0'), _quiz('0')],
      );
      var done = allRight;
      for (var i = 0; i < 3; i++) {
        done = done.select(0).check().next();
      }
      expect(done.correctCount, 3);
      expect(confusablePassed(DrillRecord(n: 1, c: done.correctCount, last: 0)),
          isTrue);

      var oneWrong = ConfusableQuizRun(
        questions: [_quiz('0'), _quiz('0'), _quiz('0')],
      );
      oneWrong = oneWrong.select(0).check().next();
      oneWrong = oneWrong.select(1).check().next();
      oneWrong = oneWrong.select(0).check().next();
      expect(oneWrong.correctCount, 2);
      expect(confusablePassed(DrillRecord(n: 1, c: 2, last: 0)), isFalse);
      expect(ConfusableQuizRun.onlyWrong(oneWrong).total, 1);
    });

    test('全对时 wrongIndices 为空，onlyWrong 得到 0 题（由 UI 决定整组重做）', () {
      var allRight = ConfusableQuizRun(questions: [_quiz('0'), _quiz('0')]);
      allRight = allRight.select(0).check().next();
      allRight = allRight.select(0).check().next();
      expect(allRight.correctCount, 2);
      expect(allRight.wrongIndices, isEmpty);
      expect(ConfusableQuizRun.onlyWrong(allRight).total, 0);
    });

    test('ConfusableQuizRun 的 check 幂等、next 到末尾不越界', () {
      var run = ConfusableQuizRun(questions: [_quiz('0')]);
      expect(run.check().checked, isFalse);
      run = run.select(0).check();
      expect(run.check().checked, isTrue);
      run = run.next();
      expect(run.finished, isTrue);
      expect(run.hasCurrent, isFalse);
      final beyond = run.next();
      expect(beyond.index, 1);
      expect(beyond.finished, isTrue);
      expect(run.select(0), same(run));
    });

    test('搜索按词形 / 中文，状态与 CEFR 筛选生效', () {
      final groups = <ConfusableGroup>[
        _group('g1', cefr: 'A2'),
        _group('g2', word: 'effect', zh: '效果', cefr: 'B2'),
        _group('g3', word: 'rise', zh: '上升'),
      ];
      final drills = <String, DrillRecord>{
        'conf:g1': DrillRecord(n: 1, c: 3, last: 0),
      };
      expect(searchConfusableGroups(groups).map((g) => g.id),
          <String>['g1', 'g2', 'g3']);
      expect(searchConfusableGroups(groups, query: '适应').map((g) => g.id),
          <String>['g1']);
      expect(searchConfusableGroups(groups, query: 'EFFECT').map((g) => g.id),
          <String>['g2']);
      expect(
        searchConfusableGroups(
          groups,
          drills: drills,
          status: ConfusableStatusFilter.passed,
        ).map((g) => g.id),
        <String>['g1'],
      );
      expect(
        searchConfusableGroups(
          groups,
          drills: drills,
          status: ConfusableStatusFilter.pending,
        ).map((g) => g.id),
        <String>['g2', 'g3'],
      );
      expect(
        searchConfusableGroups(groups, cefrLevels: <int>{3}).map((g) => g.id),
        <String>['g2'],
      );
      expect(searchConfusableGroups(groups, query: '不存在'), isEmpty);
    });
  });

  group('专项 drill 写入', () {
    test('para / conf 跨库 key 不混淆，只写 drills', () async {
      final store = _FakeProgressStore();
      final writer = SpecialtyDrillWriter(store);
      await writer.write(paraphraseDrillKey('significant'),
          correct: 3, total: 4, now: 100);
      await writer.write(confusableDrillKey('g1'),
          correct: 3, total: 3, now: 200);

      expect(store.progress.drills, <String, DrillRecord>{
        'para:significant': DrillRecord(n: 1, c: 3, last: 100),
        'conf:g1': DrillRecord(n: 1, c: 3, last: 200),
      });
      expect(confusableGroupPassed(store.progress.drills, 'g1'), isTrue);
      expect(confusableGroupPassed(store.progress.drills, 'significant'),
          isFalse);
      expect(paraphraseLevelStars(store.progress.drills['para:significant']), 2);
      expect(store.progress.cards, isEmpty);
      expect(store.progress.days, isEmpty);
      expect(store.progress.mistakes, isEmpty);
      expect(store.progress.version, 2);
    });

    test('重复作答累加轮次与答对数', () async {
      final store = _FakeProgressStore();
      final writer = SpecialtyDrillWriter(store);
      await writer.write('para:w', correct: 4, total: 4, now: 100);
      await writer.write('para:w', correct: 4, total: 4, now: 200);
      expect(store.progress.drills['para:w'],
          DrillRecord(n: 2, c: 8, last: 200));
      expect(paraphraseLevelStars(store.progress.drills['para:w']), 3);
    });

    test('保存失败返回 null 且不抛异常', () async {
      final store = _FakeProgressStore()..failSave = true;
      final writer = SpecialtyDrillWriter(store);
      expect(
        await writer.write('conf:g', correct: 3, total: 3, now: 1),
        isNull,
      );
      expect(store.progress.drills, isEmpty);
    });

    test('只读端口静默忽略写入时返回 null', () async {
      final store = _ReadOnlyProgressStore();
      final writer = SpecialtyDrillWriter(store);
      expect(
        await writer.write('conf:g', correct: 3, total: 3, now: 1),
        isNull,
      );
      expect(store.progress.drills, isEmpty);
    });

    test('已有进度里的 cards / days / mistakes / typing 原样保留', () async {
      final store = _FakeProgressStore()
        ..progress = Progress(
          version: 2,
          datasetId: 'word-atlas-private',
          cards: <String, CardState>{
            'w1': const CardState(due: 1000, reps: 3, seen: 2),
          },
          bookmarks: const <String>['w2'],
          days: <String, DayStat>{
            '2026-12-01': const DayStat(n: 5, r: 4, c: 3, t: 60),
          },
          typing: [
            TypingRound(at: 1, mode: 'word', items: 2, wpm: 30, accuracy: 0.9),
          ],
          mistakes: const <String>['w3'],
          drills: <String, DrillRecord>{
            'conf:old': const DrillRecord(n: 1, c: 1, last: 5),
          },
        );
      final writer = SpecialtyDrillWriter(store);
      final record = await writer.write('para:w', correct: 4, total: 4, now: 9);

      expect(record, const DrillRecord(n: 1, c: 4, last: 9));
      expect(
        store.progress.drills.keys,
        unorderedEquals(<String>['conf:old', 'para:w']),
      );
      expect(
        store.progress.drills['conf:old'],
        const DrillRecord(n: 1, c: 1, last: 5),
      );
      expect(store.progress.cards.keys, <String>['w1']);
      expect(store.progress.days.keys, <String>['2026-12-01']);
      expect(store.progress.mistakes, <String>['w3']);
      expect(store.progress.bookmarks, <String>['w2']);
      expect(store.progress.typing, hasLength(1));
      expect(store.progress.datasetId, 'word-atlas-private');
      expect(store.progress.version, 2);
    });

    test('空数据写入 0 答对也不会产生负星', () async {
      final store = _FakeProgressStore();
      final writer = SpecialtyDrillWriter(store);
      await writer.write('para:none', correct: 0, total: 0, now: 1);
      expect(store.progress.drills['para:none'],
          DrillRecord(n: 1, c: 0, last: 1));
      expect(paraphraseLevelStars(null), 0);
      expect(paraphraseLevelStars(store.progress.drills['para:none']), 1);
    });
  });
}
