import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_feature_books/src/background_audio.dart';
import 'package:word_atlas_storage/storage.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'src/app.dart';
import 'src/di.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await configureDependencies();
  await appLocator<LocalProgressStore>().initialize();
  try {
    // BK-19：初始化后台媒体会话；失败时前台播放照常，仅无通知栏控件。
    await BooksBackgroundAudio.init();
  } on Object catch (e) {
    debugPrint('BooksBackgroundAudio.init failed: $e');
  }
  runApp(const ProviderScope(child: WordAtlasApp()));
}
