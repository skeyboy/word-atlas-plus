import 'package:test/test.dart';
import 'package:word_atlas_ui_kit/src/onboarding/tour_pages.dart';

void main() {
  test('六页：欢迎页在首、五个 tab 按导航顺序排列', () {
    expect(tourPages.length, 6);
    expect(tourPages.map((p) => p.id).toList(), <String>[
      'welcome',
      'today',
      'atlas',
      'read',
      'practice',
      'me',
    ]);
    expect(tourPages.first.id, 'welcome');
    expect(tourPages.last.id, 'me');
  });

  test('每页图标互不相同，避免视觉重复', () {
    expect(tourPages.map((p) => p.icon).toSet().length, tourPages.length);
    expect(tourPages.first.icon, TourIcon.welcome);
    expect(tourPages.last.icon, TourIcon.me);
  });

  test('标题/正文键成对且唯一，全部落在 tour.* 命名空间', () {
    expect(tourPages.map((p) => p.titleKey).toSet().length, tourPages.length);
    expect(tourPages.map((p) => p.bodyKey).toSet().length, tourPages.length);
    for (final page in tourPages) {
      expect(page.titleKey, startsWith('tour.'));
      expect(page.bodyKey, startsWith('tour.'));
      expect(page.titleKey, endsWith('Title'));
      expect(page.bodyKey, endsWith('Body'));
      expect(
        page.titleKey.replaceAll('Title', ''),
        page.bodyKey.replaceAll('Body', ''),
      );
    }
    expect(tourPages.first.titleKey, 'tour.welcomeTitle');
    expect(tourPages.first.bodyKey, 'tour.welcomeBody');
    expect(tourPages.last.titleKey, 'tour.meTitle');
    expect(tourPages.last.bodyKey, 'tour.meBody');
  });

  test('步骤文案插值：{i} 从 1 起计，{n} 为总页数', () {
    expect(tourStepLabel('第 {i} / {n} 步', 0, 6), '第 1 / 6 步');
    expect(tourStepLabel('第 {i} / {n} 步', 5, 6), '第 6 / 6 步');
    expect(tourStepLabel('Step {i} of {n}', 2, 6), 'Step 3 of 6');
    expect(tourStepLabel('第 {i} / {n} 步', 0, tourPages.length), '第 1 / 6 步');
  });

  test('最后一页才用 done，其余用 next', () {
    for (var i = 0; i < tourPages.length - 1; i++) {
      expect(isTourLastStep(i), isFalse, reason: '第 ${i + 1} 页不应是末页');
    }
    expect(isTourLastStep(tourPages.length - 1), isTrue);
  });
}
