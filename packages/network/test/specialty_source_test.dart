import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_network/network.dart';

/// 全部为合成 fixture；线上 paraphrase.json / confusables.json 是未授权私有数据，
/// 绝不写入仓库或测试。
Map<String, dynamic> _paraJson() => <String, dynamic>{
  'v': 1,
  'items': <dynamic>[
    <String, dynamic>{
      'w': 'alpha',
      'src': 'An alpha view.',
      'key': 'alpha',
      'para': 'A primary view.',
      'ans': 0,
      'opts': <dynamic>['primary', 'minor', 'late'],
      'note': 'alpha ≈ primary',
      'cefr': 'B1',
    },
    <String, dynamic>{
      'w': 'alpha',
      'src': 'An alpha role.',
      'key': 'alpha',
      'para': 'A leading role.',
      'ans': 'leading',
      'opts': <dynamic>['minor', 'late', 'slow'],
      'note': 'alpha ≈ leading',
      'cefr': 'B1',
    },
    <String, dynamic>{
      'w': 'beta',
      'src': 'A beta version.',
      'key': 'beta',
      'para': 'A trial version.',
      'ans': 1,
      'opts': <dynamic>['final', 'trial', 'old'],
      'note': 'beta ≈ trial',
      'cefr': 'A2',
    },
  ],
};

Map<String, dynamic> _confJson() => <String, dynamic>{
  'v': 1,
  'groups': <dynamic>[
    <String, dynamic>{
      'id': 'g1',
      'words': <dynamic>[
        <String, dynamic>{'w': 'adapt', 'pos': 'v', 'zh': '适应', 'cefr': 'B2'},
        <String, dynamic>{'w': 'adopt', 'pos': 'v', 'zh': '采纳'},
      ],
      'core': 'adapt vs adopt',
      'points': <dynamic>['adapt to', 'adopt a plan'],
      'ex': <dynamic>[
        <String, dynamic>{'en': 'We adapt.', 'zh': '我们适应。'},
      ],
      'quiz': <dynamic>[
        <String, dynamic>{
          'q': '___ to change',
          'opts': <dynamic>['adapt', 'adopt'],
          'a': 0,
          'why': 'adapt to',
        },
        <String, dynamic>{
          's': '___ a child',
          'o': <dynamic>['adapt', 'adopt'],
          'ans': 'adopt',
        },
      ],
    },
  ],
};

class _FakeParaphraseApi implements ParaphraseApi {
  _FakeParaphraseApi(this.json);

  Object json;
  int calls = 0;

  @override
  Future<dynamic> fetch() async {
    calls++;
    return json;
  }
}

class _FakeConfusablesApi implements ConfusablesApi {
  _FakeConfusablesApi(this.json);

  Object json;
  int calls = 0;

  @override
  Future<dynamic> fetch() async {
    calls++;
    return json;
  }
}

void main() {
  group('Paraphrase DTO / 远程源', () {
    test('扁平 items 按 w 分组为关卡，保留题型字段', () {
      final levels = ParaphraseDto.fromJson(_paraJson()).toDomain();
      expect(levels.map((e) => e.word), <String>['alpha', 'beta']);
      expect(levels.first.questions, hasLength(2));
      expect(levels.first.cefr, 'B1');
      expect(levels.first.questions.first.options, hasLength(3));
      expect(paraphraseCorrectIndex(levels.first.questions.first), 0);
      expect(judgeParaphraseAnswer(levels.last.questions.single, 'trial'), isTrue);
    });

    test('授权开启时加载并缓存；invalidate 后重新拉取', () async {
      final api = _FakeParaphraseApi(_paraJson());
      final source = RemoteParaphraseSource(api);
      source.remoteEnabled = () => true;
      final first = await source.load();
      expect(first, hasLength(2));
      expect(await source.load(), same(first));
      expect(api.calls, 1);
      source.invalidate();
      expect(await source.load(), isNot(same(first)));
      expect(api.calls, 2);
    });

    test('授权关闭时返回空列表且绝不发请求', () async {
      final api = _FakeParaphraseApi(_paraJson());
      final source = RemoteParaphraseSource(api);
      source.remoteEnabled = () => false;
      expect(await source.load(), isEmpty);
      expect(api.calls, 0);
    });

    test('数据非法抛 ParaphraseLoadException 且清缓存以便重试', () async {
      final api = _FakeParaphraseApi(<String, dynamic>{'v': 2});
      final source = RemoteParaphraseSource(api);
      source.remoteEnabled = () => true;
      await expectLater(source.load(), throwsA(isA<ParaphraseLoadException>()));
      api.json = _paraJson();
      expect(await source.load(), hasLength(2));
    });
  });

  group('Confusables DTO / 远程源', () {
    test('组、词、例句与小测按常见字段名归一化', () {
      final groups = ConfusablesDto.fromJson(_confJson()).toDomain();
      expect(groups, hasLength(1));
      final group = groups.single;
      expect(group.id, 'g1');
      expect(group.words, hasLength(2));
      expect(group.cefr, 'B2', reason: '组内缺 cefr 时从词推导');
      expect(group.points, <String>['adapt to', 'adopt a plan']);
      expect(group.examples.single.en, 'We adapt.');
      expect(group.quizzes, hasLength(2));
      expect(confusableCorrectIndex(group.quizzes.first), 0);
      expect(judgeConfusableQuiz(group.quizzes.last, 'adopt'), isTrue);
      expect(group.quizzes.first.raw['q'], '___ to change');
    });

    test('授权开启时加载并缓存；授权关闭时不发请求', () async {
      final api = _FakeConfusablesApi(_confJson());
      final enabled = RemoteConfusableSource(api);
      enabled.remoteEnabled = () => true;
      final groups = await enabled.load();
      expect(groups, hasLength(1));
      expect(await enabled.load(), same(groups));
      expect(api.calls, 1);

      final blockedApi = _FakeConfusablesApi(_confJson());
      final blocked = RemoteConfusableSource(blockedApi);
      blocked.remoteEnabled = () => false;
      expect(await blocked.load(), isEmpty);
      expect(blockedApi.calls, 0);
    });

    test('数据非法抛 ConfusableLoadException', () async {
      final api = _FakeConfusablesApi(<String, dynamic>{'v': 1});
      final source = RemoteConfusableSource(api);
      source.remoteEnabled = () => true;
      await expectLater(source.load(), throwsA(isA<ConfusableLoadException>()));
    });
  });
}
