/// 功能导览的纯数据描述（不依赖 Flutter / 本地化实现），便于单测。
library;

/// 每页图标的语义键，由 widget 层映射到具体 Material 图标。
enum TourIcon { welcome, today, atlas, read, practice, me }

/// 一页导览：文案键 + 图标。文案统一走 `tour.*`，由 widget 层解析。
class TourPage {
  const TourPage({
    required this.id,
    required this.icon,
    required this.titleKey,
    required this.bodyKey,
  });

  /// 稳定标识，同时用作测试断言与动画 key。
  final String id;

  final TourIcon icon;

  /// 形如 `tour.welcomeTitle` 的本地化键。
  final String titleKey;

  /// 形如 `tour.welcomeBody` 的本地化键。
  final String bodyKey;
}

/// 六页：欢迎 + 五个 tab，顺序与底部导航一致。
const List<TourPage> tourPages = <TourPage>[
  TourPage(
    id: 'welcome',
    icon: TourIcon.welcome,
    titleKey: 'tour.welcomeTitle',
    bodyKey: 'tour.welcomeBody',
  ),
  TourPage(
    id: 'today',
    icon: TourIcon.today,
    titleKey: 'tour.todayTitle',
    bodyKey: 'tour.todayBody',
  ),
  TourPage(
    id: 'atlas',
    icon: TourIcon.atlas,
    titleKey: 'tour.atlasTitle',
    bodyKey: 'tour.atlasBody',
  ),
  TourPage(
    id: 'read',
    icon: TourIcon.read,
    titleKey: 'tour.readTitle',
    bodyKey: 'tour.readBody',
  ),
  TourPage(
    id: 'practice',
    icon: TourIcon.practice,
    titleKey: 'tour.practiceTitle',
    bodyKey: 'tour.practiceBody',
  ),
  TourPage(
    id: 'me',
    icon: TourIcon.me,
    titleKey: 'tour.meTitle',
    bodyKey: 'tour.meBody',
  ),
];

/// 步骤文案插值：`{i}` 从 1 起计，`{n}` 为总页数。
String tourStepLabel(String template, int index, int total) =>
    template.replaceAll('{i}', '${index + 1}').replaceAll('{n}', '$total');

/// 是否最后一页（按钮文案从「下一步」切到「开始学习」）。
bool isTourLastStep(int index) => index >= tourPages.length - 1;
