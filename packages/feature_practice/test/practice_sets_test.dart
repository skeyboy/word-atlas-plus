import 'package:test/test.dart';
import 'package:word_atlas_feature_practice/src/practice_sets.dart';

DictationCandidate _candidate(
  int i, {
  bool ieltsAudio = true,
  bool withIelts = true,
}) =>
    DictationCandidate(
      id: 'w$i',
      word: 'word$i',
      zh: '词$i',
      ipa: '',
      media: 0,
      dailyText: 'daily sentence $i',
      dailyZh: '日常 $i',
      ieltsText: withIelts ? 'ielts sentence $i' : '',
      ieltsZh: '雅思 $i',
      hasDailyAudio: true,
      hasIeltsAudio: ieltsAudio,
    );

void main() {
  final candidates = List.generate(20, (i) => _candidate(i));

  group('pickDictationItems', () {
    test('daily 抽 10 题且只用日常例句 + 英音', () {
      final items = pickDictationItems(
        candidates: candidates,
        set: DictationSet.daily,
        seed: 7,
      );
      expect(items, hasLength(10));
      expect(items.every((i) => i.source == DictationSource.daily), isTrue);
      expect(items.every((i) => i.accent == 'uk' && i.audioKind == 'ex'), isTrue);
    });

    test('ielts 抽 10 题且优先有录音的第二例句 + 美音', () {
      final items = pickDictationItems(
        candidates: candidates,
        set: DictationSet.ielts,
        seed: 7,
      );
      expect(items, hasLength(10));
      expect(items.every((i) => i.source == DictationSource.ielts), isTrue);
      expect(items.every((i) => i.accent == 'us' && i.audioKind == 'ex2'), isTrue);
      expect(items.every((i) => i.audioAvailable), isTrue);
    });

    test('mix 为 5 句雅思 + 5 句日常且奇偶交替', () {
      final items = pickDictationItems(
        candidates: candidates,
        set: DictationSet.mix,
        seed: 7,
      );
      expect(items, hasLength(10));
      expect(items.map((i) => i.source), [
        DictationSource.ielts,
        DictationSource.daily,
        DictationSource.ielts,
        DictationSource.daily,
        DictationSource.ielts,
        DictationSource.daily,
        DictationSource.ielts,
        DictationSource.daily,
        DictationSource.ielts,
        DictationSource.daily,
      ]);
    });

    test('同 seed 结果确定，缺雅思文本时不产生 ielts 题', () {
      final a = pickDictationItems(
        candidates: candidates,
        set: DictationSet.ielts,
        seed: 1,
      );
      final b = pickDictationItems(
        candidates: candidates,
        set: DictationSet.ielts,
        seed: 1,
      );
      expect(a.map((i) => i.candidate.id), b.map((i) => i.candidate.id));
      final none = pickDictationItems(
        candidates: List.generate(3, (i) => _candidate(i, withIelts: false)),
        set: DictationSet.ielts,
        seed: 1,
      );
      expect(none, isEmpty);
    });
  });

  group('dictationAudioNotice', () {
    test('日常句集不提示', () {
      expect(
        dictationAudioNotice(
          set: DictationSet.daily,
          ieltsAudioCount: 0,
          itemCount: 10,
          deviceFallback: false,
        ),
        DictationAudioNotice.none,
      );
    });

    test('部分有录音 / 全无录音 / 设备朗读三档', () {
      expect(
        dictationAudioNotice(
          set: DictationSet.ielts,
          ieltsAudioCount: 3,
          itemCount: 10,
          deviceFallback: false,
        ),
        DictationAudioNotice.partialIelts,
      );
      expect(
        dictationAudioNotice(
          set: DictationSet.mix,
          ieltsAudioCount: 0,
          itemCount: 10,
          deviceFallback: true,
        ),
        DictationAudioNotice.deviceFallback,
      );
      expect(
        dictationAudioNotice(
          set: DictationSet.mix,
          ieltsAudioCount: 0,
          itemCount: 10,
          deviceFallback: false,
        ),
        DictationAudioNotice.dailyFallback,
      );
    });
  });
}
