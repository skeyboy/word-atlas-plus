import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'settings/appearance_section.dart';
import 'settings/data_section.dart';
import 'settings/exam_section.dart';
import 'settings/learning_section.dart';

/// ME-13 独立设置页：从 Me 页拆出外观 / 学习 / 考试 / 数据四块设置。
/// 自带 Scaffold + AppBar，由宿主注册为根栈全屏路由 `/settings`。
@RoutePage()
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.me.settings)),
      body: ContentWidth(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
          children: const [
            AppearanceSection(),
            SizedBox(height: 8),
            LearningSection(),
            SizedBox(height: 16),
            ExamSection(),
            SizedBox(height: 16),
            DataSection(),
          ],
        ),
      ),
    );
  }
}

/// feature_me 内部跳转用的路由描述：auto_route 只按 route name 匹配，
/// 与宿主 routes.dart 中注册的 `SettingsRoute`（name = 'Settings'）对应，
/// 因此这里不需要也不应该引用宿主包。
class SettingsRoute extends PageRouteInfo<void> {
  const SettingsRoute() : super(name);

  static const String name = 'Settings';
  static PageInfo page = PageInfo(name, builder: (_) => const SettingsPage());
}
