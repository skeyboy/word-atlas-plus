import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_today/src/exam_banner_logic.dart';

ExamPlan _plan({
  required ExamPlanStatus status,
  int? left,
  int unseen = 10,
  int daily = 10,
}) =>
    ExamPlan(
      status: status,
      daily: daily,
      effectiveDaily: daily,
      unseen: unseen,
      learnDays: 10,
      left: left,
    );

void main() {
  group('bannerKindOf', () {
    test('none → 未设置入口', () {
      expect(bannerKindOf(ExamPlanStatus.none), ExamBannerKind.none);
    });

    test('passed → 已过', () {
      expect(bannerKindOf(ExamPlanStatus.passed), ExamBannerKind.passed);
    });

    test('today → 当天', () {
      expect(bannerKindOf(ExamPlanStatus.today), ExamBannerKind.today);
    });

    test('done / sprint / behind / ontrack 都归入倒计时', () {
      for (final status in [
        ExamPlanStatus.done,
        ExamPlanStatus.sprint,
        ExamPlanStatus.behind,
        ExamPlanStatus.ontrack,
      ]) {
        expect(bannerKindOf(status), ExamBannerKind.countdown, reason: '$status');
      }
    });
  });

  group('examBadgesOf', () {
    test('考前 7 天整 → 冲刺周期标', () {
      final badges = examBadgesOf(_plan(status: ExamPlanStatus.sprint, left: 7));
      expect(badges.sprint, isTrue);
      expect(badges.behind, isFalse);
      expect(badges.any, isTrue);
    });

    test('考前 8 天 → 不显示冲刺标', () {
      expect(examBadgesOf(_plan(status: ExamPlanStatus.ontrack, left: 8)).sprint, isFalse);
    });

    test('当天 / 已过 / 未设置 → 不显示冲刺标', () {
      expect(examBadgesOf(_plan(status: ExamPlanStatus.today, left: 0)).sprint, isFalse);
      expect(examBadgesOf(_plan(status: ExamPlanStatus.passed, left: -3)).sprint, isFalse);
      expect(examBadgesOf(_plan(status: ExamPlanStatus.none)).sprint, isFalse);
    });

    test('behind → 落后标，可与冲刺标并存', () {
      final badges = examBadgesOf(_plan(status: ExamPlanStatus.behind, left: 5));
      expect(badges.behind, isTrue);
      expect(badges.sprint, isTrue);
      expect(badges.any, isTrue);
    });
  });

  group('examProgressRatio', () {
    test('scope 为 0 时不除零', () {
      expect(examProgressRatio(seen: 0, unseen: 0), 0);
    });

    test('已学为 0 → 0，全部学完 → 1', () {
      expect(examProgressRatio(seen: 0, unseen: 10), 0);
      expect(examProgressRatio(seen: 10, unseen: 0), 1);
    });

    test('一半进度 → 0.5', () {
      expect(examProgressRatio(seen: 5, unseen: 5), 0.5);
    });

    test('异常负数不越界', () {
      expect(examProgressRatio(seen: -2, unseen: 0), 0);
      expect(examProgressRatio(seen: 12, unseen: -2), 1);
    });
  });

  group('examRangeLabel', () {
    test('起点 0 + 目标 6 → A1–B2', () {
      expect(examRangeLabel(startLevel: 0, targetBand: 6), 'A1–B2');
    });

    test('目标分边界映射 B2 / C1 / C2 / B1', () {
      expect(examRangeLabel(startLevel: 0, targetBand: 6.5), 'A1–B2');
      expect(examRangeLabel(startLevel: 0, targetBand: 7), 'A1–C1');
      expect(examRangeLabel(startLevel: 0, targetBand: 8), 'A1–C2');
      expect(examRangeLabel(startLevel: 0, targetBand: 5.5), 'A1–B1');
    });

    test('起止相同 → 单档', () {
      expect(examRangeLabel(startLevel: 3, targetBand: 6), 'B2');
      expect(examRangeLabel(startLevel: 5, targetBand: 8), 'C2');
    });

    test('起点高于目标上限 → 只显示起点档', () {
      expect(examRangeLabel(startLevel: 4, targetBand: 6), 'C1');
    });

    test('起点越界收敛到 0–5', () {
      expect(examRangeLabel(startLevel: 9, targetBand: 8), 'C2');
      expect(examRangeLabel(startLevel: -3, targetBand: 6), 'A1–B2');
    });

    test('自定义标签（AtlasInfo.cefr）优先使用', () {
      const labels = ['入门', '基础', '进阶', '中高级', '高级', '熟练'];
      expect(
        examRangeLabel(startLevel: 1, targetBand: 6, cefrLabels: labels),
        '基础–中高级',
      );
    });

    test('标签长度不足时回退 A1–C2', () {
      expect(
        examRangeLabel(startLevel: 0, targetBand: 6, cefrLabels: const ['A1', 'A2']),
        'A1–B2',
      );
    });
  });

  group('examDateLabel', () {
    test('中文日期不带年份与补零', () {
      expect(examDateLabel(DateTime(2026, 12, 1), zh: true), '12月1日');
      expect(examDateLabel(DateTime(2027, 1, 9), zh: true), '1月9日');
    });

    test('英文月份缩写', () {
      expect(examDateLabel(DateTime(2026, 12, 1), zh: false), 'Dec 1');
      expect(examDateLabel(DateTime(2027, 3, 15), zh: false), 'Mar 15');
    });
  });

  group('bandLabel', () {
    test('整数分数省略小数点', () {
      expect(bandLabel(6), '6');
      expect(bandLabel(7.0), '7');
    });

    test('半分保留一位小数', () {
      expect(bandLabel(6.5), '6.5');
      expect(bandLabel(5.5), '5.5');
    });
  });
}
