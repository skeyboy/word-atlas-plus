import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'feature_me.dart';
import 'src/di_standalone.dart';

/// 「我的」模块独立运行入口：可作为单独 App 启动，也可作为宿主 App 的一个 Tab。
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await configureStandalone();
  runApp(const ProviderScope(child: MeStandaloneApp()));
}

class MeStandaloneApp extends ConsumerWidget {
  const MeStandaloneApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final platformDark =
        View.of(context).platformDispatcher.platformBrightness == Brightness.dark;
    return TranslationProvider(
      child: MaterialApp(
        title: '词光 · 我的',
        debugShowCheckedModeBanner: false,
        theme: switch (settings.theme) {
          'light' => AppTheme.light(),
          'dark' => AppTheme.dark(),
          _ => platformDark ? AppTheme.dark() : AppTheme.light(),
        },
        home: const MePage(),
      ),
    );
  }
}
