import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import '../me_controller.dart';
import 'settings_widgets.dart';

/// ME-06/07/12 外观设置：主题（5 套配色）、插画风格、英文字体、开屏动画。
/// 主题与字体只写回设置值，配色/字体解析由宿主（AppTheme/AppFonts）响应。
class AppearanceSection extends ConsumerWidget {
  const AppearanceSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Translations.of(context);
    final settings = ref.watch(appSettingsProvider);
    final actions = ref.read(meActionsProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(title: t.me.settings),
        Card(
          child: Column(
            children: [
              ChoiceRow(
                icon: Icons.palette,
                title: t.me.theme,
                value: settings.theme,
                options: [
                  for (final v in AppTheme.options)
                    (
                      v,
                      switch (v) {
                        AppTheme.system => t.theme.system,
                        AppTheme.lightTheme => t.theme.light,
                        AppTheme.darkTheme => t.theme.dark,
                        AppTheme.aurora => t.theme.aurora,
                        _ => t.theme.starlight,
                      }
                    ),
                ],
                onChanged: actions.setTheme,
              ),
              // 英文字体：当前选中字体实时预览示例单词。
              ListTile(
                leading: const Icon(Icons.font_download),
                title: Text(t.me.wordFont),
                isThreeLine: true,
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(
                        'serendipity',
                        style: AppFonts.wordStyle(
                          settings.wordFont,
                          fontSize: 24,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final v in AppFonts.options)
                          ChoiceChip(
                            label: Text(switch (v) {
                              AppFonts.serif => t.me.fontSerif,
                              AppFonts.classic => t.me.fontClassic,
                              _ => t.me.fontSans,
                            }),
                            selected: settings.wordFont == v,
                            onSelected: (_) => actions.setWordFont(v),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              ChoiceRow(
                icon: Icons.image,
                title: t.me.illus,
                value: settings.illus,
                options: [
                  ('atlas', t.me.illusAtlas),
                  ('classic', t.me.illusClassic),
                ],
                onChanged: actions.setIllus,
              ),
              // 界面语言：system 跟随系统，其余为显式语言；写回设置后由宿主
              // 同步到 slang 单例并驱动 MaterialApp 的 locale。
              ChoiceRow(
                icon: Icons.language,
                title: t.me.language,
                value: settings.locale,
                options: [
                  ('system', t.me.localeSystem),
                  ('zh', localeDisplayName('zh')),
                  ('en', localeDisplayName('en')),
                ],
                onChanged: actions.setLocale,
              ),
              SwitchTile(
                icon: Icons.wb_sunny,
                title: t.me.splash,
                value: settings.splash,
                onChanged: actions.setSplash,
              ),
              // 音效总开关保留在 Me 页；环境音与音量已迁到书房（ME-12）。
              SwitchTile(
                icon: Icons.music_note,
                title: '音效',
                value: settings.sfx,
                onChanged: actions.setSfx,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
