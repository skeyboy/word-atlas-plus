import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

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
    return TranslationProvider(
      child: MaterialApp.router(
        title: '词光 · Word Atlas',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightOf(settings.theme),
        darkTheme: AppTheme.darkOf(settings.theme),
        themeMode: mode,
        builder: (context, child) =>
            TourOverlay(child: child ?? const SizedBox.shrink()),
        routerConfig: router.config(),
      ),
    );
  }
}
