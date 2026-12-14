import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_feature_books/src/background_audio.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_me/feature_me.dart';
import 'package:word_atlas_network/network.dart';
import 'package:word_atlas_storage/storage.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'src/app.dart';
import 'src/di.dart';
import 'src/update/background_update_downloader.dart';
import 'src/update/mobile_update_installer.dart';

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
  final platform = defaultTargetPlatform == TargetPlatform.android
      ? UpdatePlatform.android
      : UpdatePlatform.ios;
  final dio = appLocator<Dio>();
  // Releases API 必须走 api.github.com；复用词库 Dio 会把 /repos/... 拼到
  // 词库域名上，404 被吞成网络失败，表现为永远检测不到新版本。
  final updateDio = createGitHubApiDio();
  runApp(
    ProviderScope(
      overrides: [
        updatePlatformProvider.overrideWithValue(platform),
        updateSourceProvider.overrideWithValue(GitHubUpdateSource(updateDio)),
        updateDownloaderProvider.overrideWithValue(
          platform == UpdatePlatform.android
              ? BackgroundUpdateDownloader()
              : DioUpdateDownloader(dio),
        ),
        updatePreferencesProvider.overrideWithValue(LocalUpdatePreferences()),
        updateInstallerProvider.overrideWithValue(
          MobileUpdateInstaller(platform),
        ),
        // 冷启动停留 2 秒的启动页；测试默认 Duration.zero 立即放行。
        startupDurationProvider.overrideWithValue(kStartupSplashDuration),
      ],
      child: const WordAtlasApp(),
    ),
  );
}
