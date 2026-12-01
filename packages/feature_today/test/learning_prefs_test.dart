import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_today/src/learning_prefs.dart';

const _labels = {
  0: 'A1',
  1: 'A2',
  2: 'B1',
  3: 'B2',
  4: 'C1',
  5: 'C2',
};

void main() {
  group('startLevelOptions', () {
    test('六档齐全、顺序与标签正确', () {
      final options = startLevelOptions(
        current: 2,
        cefrLabels: _labels,
        currentNote: '当前起点',
      );

      expect(options, hasLength(6));
      expect(options.map((o) => o.value), [0, 1, 2, 3, 4, 5]);
      expect(options.map((o) => o.label), ['A1', 'A2', 'B1', 'B2', 'C1', 'C2']);
      expect(options.every((o) => o.enabled), isTrue);
    });

    test('cefrLabels 缺失时回退内置 A1–C2 标签', () {
      final options = startLevelOptions(
        current: 0,
        cefrLabels: const {},
        currentNote: '当前起点',
      );

      expect(options.map((o) => o.label), ['A1', 'A2', 'B1', 'B2', 'C1', 'C2']);
    });

    test('current 档标注当前说明，其余无 note', () {
      final options = startLevelOptions(
        current: 4,
        cefrLabels: _labels,
        currentNote: '当前起点',
      );

      expect(options[4].note, '当前起点');
      for (var i = 0; i < 6; i++) {
        if (i != 4) expect(options[i].note, isNull);
      }
    });

    test('current 越界时按 clamp 后的档位标当前', () {
      final options = startLevelOptions(
        current: 9,
        cefrLabels: _labels,
        currentNote: '当前起点',
      );

      expect(options[5].note, '当前起点');
    });

    test('planAuto 开启时低于计划起点的档位禁用并标说明', () {
      final options = startLevelOptions(
        current: 2,
        cefrLabels: _labels,
        currentNote: '当前起点',
        planAuto: true,
        planAutoFrom: 2,
        planAutoNote: '自动计划接管起点',
      );

      expect(options[0].enabled, isFalse);
      expect(options[1].enabled, isFalse);
      expect(options[0].note, '自动计划接管起点');
      expect(options[1].note, '自动计划接管起点');
      expect(
        options.skip(2).every((o) => o.enabled),
        isTrue,
      );
      expect(options[2].note, '当前起点');
    });

    test('planAuto 关闭时全部可用、无禁用说明', () {
      final options = startLevelOptions(
        current: 1,
        cefrLabels: _labels,
        currentNote: '当前起点',
        planAuto: false,
        planAutoFrom: 3,
        planAutoNote: '自动计划接管起点',
      );

      expect(options.every((o) => o.enabled), isTrue);
      expect(options.where((o) => o.note == '自动计划接管起点'), isEmpty);
    });
  });

  group('routeOptions', () {
    test('两项：sequential 与 topic，值固定', () {
      final options = routeOptions(
        sequentialLabel: '按难度顺序',
        topicLabel: '按话题成组',
      );

      expect(options, hasLength(2));
      expect(options[0].value, 'sequential');
      expect(options[0].label, '按难度顺序');
      expect(options[1].value, 'topic');
      expect(options[1].label, '按话题成组');
      expect(options.every((o) => o.enabled), isTrue);
    });
  });

  group('topicOptions', () {
    test('首项为不限话题（value 空），其余按下标顺序', () {
      final options = topicOptions(
        topics: const [
          ['food', '食物'],
          ['travel', '旅行'],
          ['work', '职场'],
        ],
        current: '',
        anyLabel: '不限话题',
        currentNote: '当前起点',
      );

      expect(options, hasLength(4));
      expect(options[0].value, '');
      expect(options[0].label, '不限话题');
      expect(options[0].note, '当前起点');
      expect(options[1].value, '0');
      expect(options[1].label, '食物');
      expect(options[2].value, '1');
      expect(options[2].label, '旅行');
      expect(options[3].value, '2');
      expect(options[3].label, '职场');
    });

    test('话题显示名缺失时回退 key，current 命中标当前', () {
      final options = topicOptions(
        topics: const [
          ['animals'],
          [],
          ['colors', '颜色'],
        ],
        current: '2',
        anyLabel: '不限话题',
        currentNote: '当前起点',
      );

      expect(options[1].label, 'animals');
      expect(options[2].label, '');
      expect(options[3].label, '颜色');
      expect(options[3].note, '当前起点');
      expect(options[0].note, isNull);
    });

    test('话题为空时只有不限一项且标当前', () {
      final options = topicOptions(
        topics: const [],
        current: '',
        anyLabel: '不限话题',
        currentNote: '当前起点',
      );

      expect(options, hasLength(1));
      expect(options[0].value, '');
      expect(options[0].note, '当前起点');
    });
  });

  group('applyLearningPrefs', () {
    test('写回起点、路线与话题', () {
      final next = applyLearningPrefs(
        const AppSettings(),
        startLevel: 3,
        route: 'topic',
        routeTopic: '5',
      );

      expect(next.startLevel, 3);
      expect(next.route, 'topic');
      expect(next.routeTopic, '5');
    });

    test('sequential 路线下话题被强制清空、话题参数被忽略', () {
      final next = applyLearningPrefs(
        const AppSettings(route: 'topic', routeTopic: '4'),
        route: 'sequential',
        routeTopic: '2',
      );

      expect(next.route, 'sequential');
      expect(next.routeTopic, '');
    });

    test('话题路线下允许只改话题、保留路线', () {
      final next = applyLearningPrefs(
        const AppSettings(route: 'topic'),
        routeTopic: '7',
      );

      expect(next.route, 'topic');
      expect(next.routeTopic, '7');
    });

    test('起点越界 clamp 到 0–5', () {
      final low = applyLearningPrefs(const AppSettings(), startLevel: -2);
      final high = applyLearningPrefs(const AppSettings(), startLevel: 9);

      expect(low.startLevel, 0);
      expect(high.startLevel, 5);
    });

    test('copyWith 不误伤其它字段', () {
      const base = AppSettings(
        dailyNew: 20,
        retention: 0.8,
        examDate: '2026-06-01',
        targetBand: 7,
        planAuto: true,
        spell: false,
      );
      final next = applyLearningPrefs(
        base,
        startLevel: 1,
        route: 'topic',
        routeTopic: '0',
      );

      expect(next.dailyNew, 20);
      expect(next.retention, 0.8);
      expect(next.examDate, '2026-06-01');
      expect(next.targetBand, 7);
      expect(next.planAuto, isTrue);
      expect(next.spell, isFalse);
      expect(next.accent, 'uk');
      expect(next.theme, 'system');
    });

    test('切到话题路线但未给话题时保留原话题值', () {
      final next = applyLearningPrefs(
        const AppSettings(routeTopic: '3'),
        route: 'topic',
      );

      expect(next.route, 'topic');
      expect(next.routeTopic, '3');
    });
  });
}
