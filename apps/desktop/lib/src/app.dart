import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_feature_me/feature_me.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'desktop_shell/bootstrap.dart';
import 'router.dart';

class WordAtlasApp extends ConsumerWidget {
  const WordAtlasApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final mode = AppTheme.modeOf(settings.theme);
    // router 必须是应用级单例：settings 变更会重建本 widget，但 router 与
    // 其 delegate 必须是同一个实例，否则 MaterialApp.router 会新建 Navigator，
    // 导致导航栈/tab/滚动位置被重置。详见 appRouterProvider 的说明。
    final router = ref.watch(appRouterProvider);
    // AppLocaleScope 必须在 TranslationProvider 之上：它在首帧构建前把
    // AppSettings.locale 同步到 slang 单例，避免先渲染一帧中文再跳英文。
    return AppLocaleScope(
      locale: settings.locale,
      child: TranslationProvider(
        child: MaterialApp.router(
          title: '词光 · Word Atlas',
          debugShowCheckedModeBanner: false,
          // 显式语言用设置值，system 交给平台按 supportedAppLocales 解析。
          locale: materialLocaleOf(settings.locale),
          supportedLocales: supportedAppLocales,
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: AppTheme.lightOf(settings.theme),
          darkTheme: AppTheme.darkOf(settings.theme),
          themeMode: mode,
          builder: (context, child) => UpdateAutoCheck(
            child: DesktopShellLocaleSync(
              child: TourOverlay(child: child ?? const SizedBox.shrink()),
            ),
          ),
          // 冷启动（根路径）先走启动页；带路径的深链直达目标页。
          routerConfig: router.config(deepLinkBuilder: startupDeepLinkBuilder),
        ),
      ),
    );
  }
}
