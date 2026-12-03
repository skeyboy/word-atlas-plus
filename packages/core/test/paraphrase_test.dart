import 'dart:convert';

import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';

/// 全部为合成数据；线上 paraphrase.json 是未授权私有数据，不得入库。
Map<String, dynamic> _item(String w, Object ans, List<String> opts) =>
    <String, dynamic>{
      'w': w,
      'src': 'The $w was striking.',
      'key': 'striking',
      'para': 'The $w was remarkable.',
      'ans': ans,
      'opts': opts,
      'note': 'striking ≈ remarkable',
      'cefr': 'B2',
    };

void main() {
  group('Paraphrase 纯逻辑', () {
    test('星级：4 题全对 3 星 / 错 1 题 2 星 / 错 2 题及以上 1 星', () {
      expect(paraphraseStars(4, 4), 3);
      expect(paraphraseStars(3, 4), 2);
      expect(paraphraseStars(2, 4), 1);
      expect(paraphraseStars(0, 4), 1);
      expect(paraphraseStars(9, 4), 3, reason: '越界按全对处理');
      expect(paraphraseStars(4, 0), 0, reason: '无题不计星');
    });

    test('drill key 为 para:<w>', () {
      expect(paraphraseDrillKey('significant'), 'para:significant');
    });

    test('ans 为下标时直接复用 opts', () {
      final q = ParaphraseQuestion.fromJson(_item('a', 1, [
        'tiny',
        'remarkable',
        'plain',
      ]));
      expect(q.answer, '1', reason: '数字 answer 收敛为字符串');
      expect(paraphraseOptions(q), <String>['tiny', 'remarkable', 'plain']);
      expect(paraphraseCorrectIndex(q), 1);
      expect(judgeParaphraseAnswer(q, 1), isTrue);
      expect(judgeParaphraseAnswer(q, 'B'), isTrue);
      expect(judgeParaphraseAnswer(q, 'remarkable'), isTrue);
      expect(judgeParaphraseAnswer(q, 0), isFalse);
      expect(judgeParaphraseAnswer(q, 'tiny'), isFalse);
    });

    test('ans 为文本时拼接为 4 个选项', () {
      final q = ParaphraseQuestion.fromJson(_item('b', 'obvious', [
        'hidden',
        'clear',
        'strange',
      ]));
      expect(
        paraphraseOptions(q),
        <String>['obvious', 'hidden', 'clear', 'strange'],
      );
      expect(paraphraseCorrectIndex(q), 0);
      expect(judgeParaphraseAnswer(q, 'obvious'), isTrue);
      expect(judgeParaphraseAnswer(q, 3), isFalse);
    });

    test('关卡 JSON 往返保留 4 题与 cefr', () {
      final level = ParaphraseLevel(
        word: 'c',
        questions: [
          for (var i = 0; i < 4; i++)
            ParaphraseQuestion.fromJson(
              _item('c', 0, <String>['one', 'two', 'three']),
            ),
        ],
        cefr: 'B2',
      );
      final decoded = jsonDecode(jsonEncode(level.toJson())) as Map<String, dynamic>;
      final restored = ParaphraseLevel.fromJson(decoded);
      expect(restored, level);
      expect(restored.questions, hasLength(4));
      expect(restored.cefr, 'B2');
    });
  });
}
