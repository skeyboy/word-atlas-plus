import 'package:test/test.dart';
import 'package:word_atlas_feature_practice/src/practice_controller.dart';
import 'package:word_atlas_feature_practice/src/practice_judge.dart';
import 'package:word_atlas_feature_practice/src/practice_selection.dart';
import 'package:word_atlas_feature_practice/src/practice_sets.dart';

PracticeItem _item(String target) => PracticeItem(
      id: 'a',
      word: 'hello',
      zh: '你好',
      ipa: '',
      media: 0,
      target: target,
    );

void main() {
  group('practiceKey / parsePracticeKey', () {
    test('句集编码进 provider key 并可解析', () {
      final key = practiceKey(PracticeMode.dictation, PracticeScope.mistakes,
          DictationSet.mix);
      expect(key, 'dictation:mistakes:mix');
      final args = parsePracticeKey(key);
      expect(args.mode, PracticeMode.dictation);
      expect(args.scope, PracticeScope.mistakes);
      expect(args.set, DictationSet.mix);
    });

    test('旧两位 key 兼容', () {
      final args = parsePracticeKey('word:recent');
      expect(args.mode, PracticeMode.word);
      expect(args.set, DictationSet.daily);
    });
  });

  group('PracticeState 判定接入', () {
    test('听写状态取词级 score / 连对 / 播放次数', () {
      final state = PracticeState(
        mode: PracticeMode.dictation,
        set: DictationSet.mix,
        items: [_item('hello world')],
        inputs: const ['hello world'],
        judgements: [judgePracticeWords('hello world', 'hello world')],
        playCounts: const [2],
        elapsedMs: 10000,
        currentStartMs: 0,
        finished: true,
      );
      expect(state.accuracy, 1.0);
      expect(state.wpm, closeTo(2.4, 1e-9));
      expect(state.bestRun, 2);
      expect(state.perfectSentences, 1);
      expect(state.totalCorrectWords, 2);
    });

    test('打字状态按输入字符算准确率，用时不足 1 秒 WPM 为 0', () {
      final state = PracticeState(
        mode: PracticeMode.word,
        items: [_item('hello')],
        inputs: const ['hello'],
        frozenCorrect: const [5],
        frozenTyped: const [5],
        judgements: [judgePracticeWords('hello', 'hello')],
        elapsedMs: 500,
        currentStartMs: 0,
        finished: true,
      );
      expect(state.accuracy, 1.0);
      expect(state.wpm, 0.0);
      expect(state.judgements.single!.score, 1.0);
      expect(state.copyWith(index: 0).judgements, hasLength(1));
    });
  });
}
