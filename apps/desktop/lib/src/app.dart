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
    return TranslationProvider(
      child: MaterialApp.router(
        title: '词光 · Word Atlas',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightOf(settings.theme),
        darkTheme: AppTheme.darkOf(settings.theme),
        themeMode: mode,
        builder: (context, child) =>
            TourOverlay(child: child ?? const SizedBox.shrink()),
        routerConfig: AppRouter().config(),
      ),
    );
  }
}
