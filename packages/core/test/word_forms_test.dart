import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';

void main() {
  // 模拟词库索引：小写原形 → 词条 id。
  final index = <String, String>{
    'decline': 'decline',
    'study': 'study',
    'box': 'box',
    'watch': 'watch',
    'try': 'try',
    'stop': 'stop',
    'make': 'make',
    'run': 'run',
    'big': 'big',
    'quick': 'quick',
    'happy': 'happy',
    'car': 'car',
    'call': 'call',
    'pass': 'pass',
  };

  group('词形候选', () {
    test('原样归一化排在最前', () {
      expect(wordFormCandidates('Decline')[0], 'decline');
      expect(wordFormCandidates("learner's")[0], 'learners');
    });

    test('空输入与纯标点返回空列表', () {
      expect(wordFormCandidates(''), isEmpty);
      expect(wordFormCandidates('   '), isEmpty);
      expect(wordFormCandidates('!!!'), isEmpty);
    });

    test('同一输入结果稳定且无重复', () {
      final a = wordFormCandidates('declined');
      expect(a, wordFormCandidates('declined'));
      expect(a.toSet().length, a.length);
    });
  });

  group('例句单词回落到词库原形', () {
    test('复数与三单', () {
      expect(resolveWordId('studies', index), 'study');
      expect(resolveWordId('boxes', index), 'box');
      expect(resolveWordId('cars', index), 'car');
    });

    test('过去式与过去分词', () {
      expect(resolveWordId('declined', index), 'decline');
      expect(resolveWordId('watched', index), 'watch');
      expect(resolveWordId('tried', index), 'try');
      expect(resolveWordId('stopped', index), 'stop');
    });

    test('现在分词补 e 与双写辅音还原', () {
      expect(resolveWordId('declining', index), 'decline');
      expect(resolveWordId('making', index), 'make');
      expect(resolveWordId('running', index), 'run');
    });

    test('比较级最高级与副词', () {
      expect(resolveWordId('bigger', index), 'big');
      expect(resolveWordId('biggest', index), 'big');
      expect(resolveWordId('quickly', index), 'quick');
      expect(resolveWordId('happily', index), 'happy');
    });

    test('原样命中优先于后缀剥离', () {
      expect(resolveWordId('pass', index), 'pass');
      expect(resolveWordId('call', index), 'call');
    });

    test('词库外与不规则形式返回 null', () {
      expect(resolveWordId('the', index), isNull);
      expect(resolveWordId('went', index), isNull);
      expect(resolveWordId("don't", index), isNull);
      expect(resolveWordId('decline', const <String, String>{}), isNull);
    });
  });
}
