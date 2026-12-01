// GAL-04 星座判定与海报布局纯逻辑单测：不依赖 Flutter。
import 'package:test/test.dart';
import 'package:word_atlas_feature_galaxy/src/constellation.dart';
import 'package:word_atlas_feature_galaxy/src/constellation_poster_layout.dart';

void main() {
  ConstellationStar star(int topic, {required bool learned}) =>
      ConstellationStar(topic: topic, learned: learned);

  group('80% 点亮边界', () {
    test('79.9% 不亮、80% 亮、100% 亮', () {
      // 10 颗中 7 学：70% 不亮。
      final c70 = Constellation(topic: 0, name: 'A', total: 10, learned: 7);
      expect(c70.lit, isFalse);

      // 79.9% ≈ 10 中 7.99 → 用 1000 中 799 模拟精确边界之下。
      final c799 = Constellation(topic: 0, name: 'A', total: 1000, learned: 799);
      expect(c799.lit, isFalse);

      // 恰好 80% 亮。
      final c80 = Constellation(topic: 0, name: 'A', total: 10, learned: 8);
      expect(c80.lit, isTrue);

      // 100% 亮。
      final c100 = Constellation(topic: 0, name: 'A', total: 5, learned: 5);
      expect(c100.lit, isTrue);

      // 空话题不亮。
      const cEmpty = Constellation(topic: 0, name: 'A', total: 0, learned: 0);
      expect(cEmpty.lit, isFalse);
    });

    test('阈值常量为 0.8', () {
      expect(kConstellationLitThreshold, 0.8);
    });
  });

  group('buildConstellations', () {
    test('空话题（无星）不出现', () {
      final list = buildConstellations(
        stars: [star(0, learned: true)],
        topicNames: ['T0', 'T1'],
      );
      expect(list, hasLength(1));
      expect(list.single.topic, 0);
    });

    test('total > 0 但 learned = 0 的座保留且不亮', () {
      final list = buildConstellations(
        stars: [star(1, learned: false), star(1, learned: false)],
      );
      expect(list, hasLength(1));
      expect(list.single.learned, 0);
      expect(list.single.lit, isFalse);
    });

    test('learned 判定排除 Dust（learned=false 即星尘）', () {
      final list = buildConstellations(
        stars: [
          star(0, learned: true),
          star(0, learned: false), // dust
          star(0, learned: true),
        ],
      );
      expect(list.single.total, 3);
      expect(list.single.learned, 2);
      expect(list.single.lit, isFalse); // 66.7% < 80%
    });

    test('排序：learned 比例降序，再 total 降序，同分按 topic 升序（稳定）', () {
      final stars = <ConstellationStar>[
        // topic 0：1/2 = 50%
        star(0, learned: true),
        star(0, learned: false),
        // topic 1：4/4 = 100%
        star(1, learned: true),
        star(1, learned: true),
        star(1, learned: true),
        star(1, learned: true),
        // topic 2：2/4 = 50%（与 topic 0 同比例但 total 更大）
        star(2, learned: true),
        star(2, learned: true),
        star(2, learned: false),
        star(2, learned: false),
        // topic 3：0/2 = 0%
        star(3, learned: false),
        star(3, learned: false),
        // topic 4：3/3 = 100%（与 topic 1 同比例同 total，稳定并列）
        star(4, learned: true),
        star(4, learned: true),
        star(4, learned: true),
      ];
      final list = buildConstellations(stars: stars);
      expect(list.map((c) => c.topic).toList(), [1, 4, 2, 0, 3]);
    });

    test('话题名映射：越界/缺失用 #<topic>', () {
      final list = buildConstellations(
        stars: [star(0, learned: true), star(7, learned: true)],
        topicNames: ['动物'],
      );
      expect(list.firstWhere((c) => c.topic == 0).name, '动物');
      expect(list.firstWhere((c) => c.topic == 7).name, '#7');
    });

    test('litCountOf 统计点亮数', () {
      final list = buildConstellations(
        stars: [
          star(0, learned: true),
          star(0, learned: true),
          star(0, learned: true),
          star(0, learned: true), // 4/4 亮
          star(1, learned: true),
          star(1, learned: false), // 1/2 不亮
        ],
      );
      expect(litCountOf(list), 1);
    });

    test('progressPermille / progressPercent 四舍五入', () {
      final c = Constellation(topic: 0, name: 'A', total: 3, learned: 1);
      expect(c.progressPermille, 333);
      expect(c.progressPercent, 33);
      const cEmpty = Constellation(topic: 0, name: 'A', total: 0, learned: 0);
      expect(cEmpty.progressPermille, 0);
    });
  });

  group('posterLayout（1080×1350 海报布局）', () {
    test('尺寸固定为 1080×1350', () {
      final l = posterLayout(
        total: 10,
        learned: 8,
        stars: const [PosterStarInput(x: 0.5, y: 0.5, learned: true)],
      );
      expect(l.width, 1080);
      expect(l.height, 1350);
    });

    test('星点映射落在星点区域内', () {
      final stars = List.generate(
        20,
        (i) => PosterStarInput(
          x: (i % 5) / 4,
          y: (i ~/ 5) / 3,
          learned: i.isEven,
        ),
      );
      final l = posterLayout(total: 20, learned: 10, stars: stars);
      for (final s in l.stars) {
        expect(s.dx, inInclusiveRange(l.starFieldLeft, l.starFieldRight));
        expect(s.dy, inInclusiveRange(l.starFieldTop, l.starFieldBottom));
      }
      expect(l.stars, hasLength(20));
      expect(l.stars.where((s) => s.learned), hasLength(10));
    });

    test('越界坐标钳制到 0..1，非法值回退 0.5', () {
      final l = posterLayout(total: 3, learned: 1, stars: const [
        PosterStarInput(x: -5, y: 2, learned: true),
        PosterStarInput(x: double.nan, y: double.infinity, learned: false),
      ]);
      for (final s in l.stars) {
        expect(s.dx, inInclusiveRange(l.starFieldLeft, l.starFieldRight));
        expect(s.dy, inInclusiveRange(l.starFieldTop, l.starFieldBottom));
      }
    });

    test('进度百分比与进度值', () {
      final l = posterLayout(total: 10, learned: 8, stars: const []);
      expect(l.progressPercent, 80);
      expect(l.progressValue, closeTo(0.8, 1e-9));

      final lEmpty = posterLayout(total: 0, learned: 0, stars: const []);
      expect(lEmpty.progressPercent, 0);
      expect(lEmpty.progressValue, 0);
    });

    test('进度环几何在画布内', () {
      final l = posterLayout(total: 5, learned: 4, stars: const []);
      expect(l.ringCenterDx, 540);
      expect(l.ringCenterDy - l.ringRadius, greaterThan(0));
      expect(l.ringCenterDy + l.ringRadius, lessThan(l.starFieldTop));
    });
  });
}
