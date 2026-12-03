import 'package:flutter/material.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

/// ME-10 独立关于页：从 Me 页 `Navigator.push` 全屏进入，六区块 + 版本。
/// 不新增宿主路由，不依赖 auto_route。
class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final small = Theme.of(context).textTheme.bodySmall;
    final body = Theme.of(context).textTheme.bodyMedium;

    return Scaffold(
      appBar: AppBar(title: Text(t.me.about)),
      body: ContentWidth(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
          children: [
            // 1. 关于
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(t.me.aboutIntro, style: body),
              ),
            ),
            const SizedBox(height: 16),
            // 2. 怎样学习（5 条）
            SectionHeader(title: t.me.aboutHow),
            Card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final line in [
                    t.me.aboutContext,
                    t.me.aboutRecall,
                    t.me.aboutSchedule,
                    t.me.aboutFirstAnswer,
                    t.me.aboutLocal,
                  ])
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 7),
                            child: Icon(Icons.circle, size: 6,
                                color: Theme.of(context).colorScheme.primary),
                          ),
                          const SizedBox(width: 10),
                          Expanded(child: Text(line, style: body)),
                        ],
                      ),
                    ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // 3. 快捷键（学习 / 听书 / 练习分别说明）
            SectionHeader(title: t.me.aboutShortcuts),
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final line in [
                      t.me.aboutShortcutsLearn,
                      t.me.aboutShortcutsListen,
                      t.me.aboutShortcutsPractice,
                    ])
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Text(line, style: body),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            // 4. 内容来源
            SectionHeader(title: t.me.aboutContent),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(t.me.aboutContentBody, style: body),
              ),
            ),
            const SizedBox(height: 16),
            // 5. 给开发者
            SectionHeader(title: t.me.aboutDev),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(t.me.aboutDevBody, style: body),
              ),
            ),
            const SizedBox(height: 16),
            // 6. 开源许可
            SectionHeader(title: t.me.aboutLicenses),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(t.me.aboutLicensesBody, style: body),
              ),
            ),
            const SizedBox(height: 24),
            // 版本
            Center(
              child: Text(
                t.me.aboutVersion.replaceAll('{v}', '1.0.0'),
                style: small,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
