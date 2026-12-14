import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_feature_me/feature_me.dart';
import 'package:word_atlas_network/network.dart';
import 'package:word_atlas_storage/storage.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'src/app.dart';
import 'src/desktop_shell/bootstrap.dart';
import 'src/di.dart';
import 'src/update/desktop_update_installer.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await configureDependencies();
  await appLocator<LocalProgressStore>().initialize();

  // 桌面端更新装配：平台探测与安装包动作只在宿主决定，feature_me 只处理
  // 检测/展示/下载，遵循 PC 与 mobile 各自更新逻辑的原则。
  final platform = await detectDesktopUpdatePlatform();
  final dio = appLocator<Dio>();
  // Releases API 必须走 api.github.com；复用词库 Dio 会把 /repos/... 拼到
  // 词库域名上，404 被吞成网络失败，表现为永远检测不到新版本。
  final updateDio = createGitHubApiDio();
  runApp(
    ProviderScope(
      overrides: [
        updatePlatformProvider.overrideWithValue(platform),
        updateSourceProvider.overrideWithValue(GitHubUpdateSource(updateDio)),
        updateDownloaderProvider.overrideWithValue(DioUpdateDownloader(dio)),
        updatePreferencesProvider.overrideWithValue(LocalUpdatePreferences()),
        updateInstallerProvider.overrideWithValue(
          DesktopUpdateInstaller(platform),
        ),
        // 冷启动停留 2 秒的启动页；测试默认 Duration.zero 立即放行。
        startupDurationProvider.overrideWithValue(kStartupSplashDuration),
      ],
      child: const DesktopShellBootstrap(child: WordAtlasApp()),
    ),
  );
}
