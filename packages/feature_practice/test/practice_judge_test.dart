import 'package:test/test.dart';
import 'package:word_atlas_feature_practice/src/practice_judge.dart';

void main() {
  group('normalizePracticeText / canonicalPracticeSpelling', () {
    test('中英文标点、弯引号、全角与空白归一', () {
      expect(normalizePracticeText('Hello， world！'), 'hello, world!');
      expect(normalizePracticeText('\u201CI\u2019m\u201D ready'), '"i\'m" ready');
      expect(normalizePracticeText('ＡＢ　Ｃ'), 'ab c');
      expect(normalizePracticeText('well-known'), 'well-known');
    });

    test('英美变体双向归一', () {
      expect(canonicalPracticeSpelling('COLOUR'), 'color');
      expect(canonicalPracticeSpelling('color'), 'color');
      expect(canonicalPracticeSpelling('organise'), 'organize');
      expect(canonicalPracticeSpelling('centre'), 'center');
      expect(canonicalPracticeSpelling('travelling'), 'traveling');
    });

    test('扩充表词条双向归一到同一 key（含常见易错词）', () {
      const pairs = <String, String>{
        'colour': 'color',
        'organise': 'organize',
        'centre': 'center',
        'travelling': 'traveling',
        'practise': 'practice',
        'programme': 'program',
        'catalogue': 'catalog',
        'defence': 'defense',
        'offence': 'offense',
        'grey': 'gray',
        'analyse': 'analyze',
        'realise': 'realize',
        'recognise': 'recognize',
        'jewellery': 'jewelry',
        'sceptical': 'skeptical',
        'paediatric': 'pediatric',
        'aluminium': 'aluminum',
        'tyre': 'tire',
        'plough': 'plow',
        'fulfil': 'fulfill',
        'licence': 'license',
        'travelled': 'traveled',
        'cancelled': 'canceled',
        'organisation': 'organization',
      };
      for (final entry in pairs.entries) {
        expect(canonicalPracticeSpelling(entry.key), entry.value,
            reason: '${entry.key} 应归一到 ${entry.value}');
        expect(canonicalPracticeSpelling(entry.value.toUpperCase()), entry.value,
            reason: '${entry.value} 的大写形式应归一到自身');
      }
    });

    test('分词保留原文下标', () {
      final tokens = tokenizePracticeWords('Hi, 世界!');
      expect(tokens.map((t) => t.text), ['Hi', '世界']);
      expect(tokens.first.start, 0);
      expect(tokens.last.start, 4);
    });
  });

  group('judgePracticeWords', () {
    test('完全一致：全 ok、score 1、bestRun 为词数', () {
      final j = judgePracticeWords('hello world', 'hello world');
      expect(j.ops.map((o) => o.kind), [
        PracticeWordOpKind.ok,
        PracticeWordOpKind.ok,
      ]);
      expect(j.correct, 2);
      expect(j.total, 2);
      expect(j.score, 1.0);
      expect(j.bestRun, 2);
      expect(practiceFeedback(j), '词语全部写对了。');
    });

    test('忽略大小写与标点', () {
      final j = judgePracticeWords('Hello, world!', 'hello world');
      expect(j.score, 1.0);
      expect(j.ops.every((o) => o.kind == PracticeWordOpKind.ok), isTrue);
    });

    test('colour / color 算对并标记 variant', () {
      final j = judgePracticeWords('colour', 'color');
      expect(j.correct, 1);
      expect(j.score, 1.0);
      expect(j.ops.single.kind, PracticeWordOpKind.ok);
      expect(j.ops.single.variant, isTrue);
    });

    test('整句英美变体双向判对且仅变体词带 variant', () {
      const wordPairs = [
        ('colour', 'color'),
        ('organise', 'organize'),
        ('centre', 'center'),
        ('travelling', 'traveling'),
      ];
      for (final (british, american) in wordPairs) {
        for (final (target, typed, expectedTarget, expectedTyped) in [
          ('I $british the picture', 'I $american the picture',
              british, american),
          ('I $american the picture', 'I $british the picture',
              american, british),
        ]) {
          final j = judgePracticeWords(target, typed);
          expect(j.total, 4, reason: '$target / $typed');
          expect(j.correct, 4, reason: '$target / $typed');
          expect(j.score, 1.0, reason: '$target / $typed');
          expect(j.allCorrect, isTrue, reason: '$target / $typed');
          final variants = j.ops.where((o) => o.variant).toList();
          expect(variants.length, 1, reason: '$target / $typed');
          expect(variants.single.target, expectedTarget);
          expect(variants.single.typed, expectedTyped);
        }
      }
    });

    test('英美变体不掩盖普通错词', () {
      final j = judgePracticeWords(
        'I colour the picture',
        'I color the pecture',
      );
      expect(j.total, 4);
      expect(j.correct, 3);
      expect(j.score, 0.75);
      expect(j.ops[1].variant, isTrue);
      expect(j.ops.last.kind, PracticeWordOpKind.wrong);
      expect(j.ops.last.variant, isFalse);
      expect(j.ops.last.near, isTrue);
    });

    test('漏空格：两词合并成一词仍算对', () {
      final j = judgePracticeWords('ice cream', 'icecream');
      expect(j.score, 1.0);
      expect(j.correct, 2);
      expect(j.ops.every((o) => o.kind == PracticeWordOpKind.ok), isTrue);
      expect(j.ops.every((o) => o.merged), isTrue);
    });

    test('拼写近似错词标记 near', () {
      final j = judgePracticeWords('beautiful', 'beatiful');
      expect(j.ops.single.kind, PracticeWordOpKind.wrong);
      expect(j.ops.single.near, isTrue);
      expect(j.score, 0.0);
      expect(practiceFeedback(j), '有 1 处拼写需要修改。');
    });

    test('实质错词不标记 near', () {
      final j = judgePracticeWords('cat', 'dog');
      expect(j.ops.single.kind, PracticeWordOpKind.wrong);
      expect(j.ops.single.near, isFalse);
      expect(practiceFeedback(j), '可以慢速再听一次，对照原句核对。');
    });

    test('多写：原词全对但产生 extra', () {
      final j = judgePracticeWords('hello world', 'hello world there');
      expect(j.score, 1.0);
      expect(j.hasExtra, isTrue);
      expect(practiceFeedback(j), '原句的词都写对了，还有多写的内容。');
    });

    test('漏词：missed 降低 score', () {
      final j = judgePracticeWords('hello big world', 'hello world');
      expect(j.hasMissed, isTrue);
      expect(j.missedCount, 1);
      expect(j.score, closeTo(2 / 3, 1e-9));
    });

    test('空目标 score 为 1', () {
      final j = judgePracticeWords('', '');
      expect(j.total, 0);
      expect(j.score, 1.0);
      expect(j.ops, isEmpty);
    });

    test('最长连续正确 run 在错词后重置', () {
      final j = judgePracticeWords('a b c d', 'a x c d');
      expect(j.bestRun, 2);
      expect(j.correct, 3);
    });
  });

  group('英美变体表扩展与注入', () {
    test('内置表超过 60 条且覆盖常见词族', () {
      expect(kPracticeVariantPairs.length, greaterThanOrEqualTo(60));
      expect(canonicalPracticeSpelling('organise'), 'organize');
      expect(canonicalPracticeSpelling('flavour'), 'flavor');
      expect(canonicalPracticeSpelling('paediatric'), 'pediatric');
      expect(canonicalPracticeSpelling('tyre'), 'tire');
      expect(canonicalPracticeSpelling('programme'), 'program');
      expect(canonicalPracticeSpelling('sceptical'), 'skeptical');
    });

    test('内置表已补齐线上原表全部词条（395 条，无自映射/空串/冲突）', () {
      expect(kPracticeVariantPairs.length, greaterThanOrEqualTo(395));
      for (final entry in kPracticeVariantPairs.entries) {
        expect(entry.key, isNotEmpty);
        expect(entry.value, isNotEmpty);
        expect(entry.key, entry.key.toLowerCase());
        expect(entry.value, entry.value.toLowerCase());
        expect(entry.key == entry.value, isFalse,
            reason: '${entry.key} 不应自映射');
      }
      // 线上原表的易漏词形（-s / -d / -ing / 复数 / 词族）。
      for (final entry in {
        'colours': 'colors',
        'colourless': 'colorless',
        'organises': 'organizes',
        'organised': 'organized',
        'organising': 'organizing',
        'organiser': 'organizer',
        'centred': 'centered',
        'centring': 'centering',
        'practised': 'practiced',
        'practising': 'practicing',
        'analysing': 'analyzing',
        'travellers': 'travelers',
        'programmes': 'programs',
        'cancelled': 'canceled',
        'catalogues': 'catalogs',
        'generalisation': 'generalization',
      }.entries) {
        expect(canonicalPracticeSpelling(entry.key), entry.value,
            reason: '${entry.key} 应归一到 ${entry.value}');
        expect(canonicalPracticeSpelling(entry.value), entry.value);
      }
    });

    test('judge 可注入私有变体表', () {
      const custom = {'wcolour': 'wcolor'};
      final j = judgePracticeWords(
        'wcolour shape',
        'wcolor shape',
        variantPairs: custom,
      );
      expect(j.score, 1.0);
      expect(j.ops.first.variant, isTrue);
      // 注入表整体替换内置表：colour/color 不再算变体。
      final other = judgePracticeWords(
        'colour',
        'color',
        variantPairs: custom,
      );
      expect(other.score, 0.0);
    });
  });
}
