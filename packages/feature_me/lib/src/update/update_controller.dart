import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

/// 更新检测与安装的 UI 状态。
class UpdateState {
  const UpdateState({
    this.checking = false,
    this.busy = false,
    this.progress = 0,
    this.release,
    this.asset,
    this.failure,
    this.message,
    this.upToDate = false,
    this.currentVersion = '',
  });

  final bool checking;
  final bool busy;
  final double progress;
  final UpdateRelease? release;
  final UpdateAsset? asset;
  final UpdateFailure? failure;
  final String? message;
  final bool upToDate;
  final String currentVersion;

  bool get hasUpdate => release != null && asset != null;

  UpdateState copyWith({
    bool? checking,
    bool? busy,
    double? progress,
    UpdateRelease? release,
    UpdateAsset? asset,
    UpdateFailure? failure,
    String? message,
    bool? upToDate,
    String? currentVersion,
    bool clearRelease = false,
    bool clearFailure = false,
    bool clearMessage = false,
  }) {
    return UpdateState(
      checking: checking ?? this.checking,
      busy: busy ?? this.busy,
      progress: progress ?? this.progress,
      release: clearRelease ? null : (release ?? this.release),
      asset: clearRelease ? null : (asset ?? this.asset),
      failure: clearFailure ? null : (failure ?? this.failure),
      message: clearMessage ? null : (message ?? this.message),
      upToDate: upToDate ?? this.upToDate,
      currentVersion: currentVersion ?? this.currentVersion,
    );
  }
}

/// 更新相关端口的 provider。
///
/// 默认从宿主 DI 容器解析；宿主 main 可用 ProviderScope.overrides 注入
/// 平台相关实现，便于测试与两端差异化装配。
final updateSourceProvider = Provider<UpdateSource>(
  (ref) => appLocator<UpdateSource>(),
);
final updateDownloaderProvider = Provider<UpdateDownloader>(
  (ref) => appLocator<UpdateDownloader>(),
);
final updateArtifactRegistryProvider = Provider<UpdateArtifactRegistry>(
  (ref) => appLocator<UpdateArtifactRegistry>(),
);
final updatePreferencesProvider = Provider<UpdatePreferences>(
  (ref) => appLocator<UpdatePreferences>(),
);
final updatePlatformProvider = Provider<UpdatePlatform>(
  (ref) => appLocator<UpdatePlatform>(),
);
final updateInstallerProvider = Provider<UpdateInstaller>(
  (ref) => appLocator<UpdateInstaller>(),
);

/// 更新控制器：跨平台共用检测逻辑，下载/安装通过 core 端口委派给宿主。
final updateControllerProvider =
    NotifierProvider<UpdateController, UpdateState>(UpdateController.new);

class UpdateController extends Notifier<UpdateState> {
  @override
  UpdateState build() => const UpdateState();

  /// [force] 为设置页手动检测：不受「今天已检测」与「忽略此版本」限制。
  Future<void> check({bool force = false}) async {
    state = state.copyWith(
      checking: true,
      upToDate: false,
      clearRelease: true,
      clearFailure: true,
      clearMessage: true,
    );
    try {
      final prefs = ref.read(updatePreferencesProvider);
      final lastCheck = await prefs.readLastCheckDate();
      if (!force &&
          !shouldCheckForUpdate(
            lastCheckDate: lastCheck,
            now: DateTime.now(),
          )) {
        state = state.copyWith(checking: false);
        return;
      }

      final current = (await PackageInfo.fromPlatform()).version;
      state = state.copyWith(currentVersion: current);
      // 本次检测已确认当前版本：顺手清理「当前版本已安装」的旧包。
      // 失败不影响更新检测，用 try/catch 隔离。
      try {
        await ref.read(updateArtifactRegistryProvider).cleanupInstalled(current);
      } on Object {
        // 清理是善后，绝不能阻断更新检测。
      }
      final source = ref.read(updateSourceProvider);
      final includePrerelease = RegExp(
        r'-|rc',
        caseSensitive: false,
      ).hasMatch(current);
      final latest = await source.fetchLatest(
        includePrerelease: includePrerelease,
      );
      // 只有成功拉取到发布列表才记当天已检测；网络失败允许下次自动重试。
      await prefs.markChecked(updateDateKey(DateTime.now()));
      if (latest == null || !isNewerVersion(current, latest.version)) {
        state = state.copyWith(checking: false, upToDate: true);
        return;
      }
      if (!force && prefs.skippedVersion == latest.version) {
        state = state.copyWith(checking: false, upToDate: true);
        return;
      }

      final platform = ref.read(updatePlatformProvider);
      final asset = selectUpdateAsset(latest, platform);
      if (asset == null) {
        state = state.copyWith(
          checking: false,
          release: latest,
          failure: UpdateFailure.noAsset,
        );
        return;
      }
      state = state.copyWith(checking: false, release: latest, asset: asset);
    } on Object catch (e) {
      state = state.copyWith(
        checking: false,
        failure: UpdateFailure.network,
        message: '$e',
      );
    }
  }

  /// 下载、校验并按平台安装；返回善后动作类型供 UI 选择提示文案。
  Future<UpdateInstallOutcome> install() async {
    final release = state.release;
    final asset = state.asset;
    if (release == null || asset == null) {
      throw StateError('没有可安装的更新');
    }
    state = state.copyWith(
      busy: true,
      progress: 0,
      clearFailure: true,
      clearMessage: true,
    );
    try {
      final registry = ref.read(updateArtifactRegistryProvider);
      final current = state.currentVersion;
      // 优先复用已下载且校验通过的包（重启后依然有效），不重复下载。
      var path = current.isEmpty
          ? null
          : await registry.findReusable(asset, current);
      if (path == null) {
        path = await ref
            .read(updateDownloaderProvider)
            .download(
              asset,
              onProgress: (received, total) {
                final p = total <= 0 ? 0.0 : received / total;
                state = state.copyWith(progress: p.clamp(0.0, 1.0));
              },
            );
      }
      state = state.copyWith(progress: 1);
      // 登记下载产物：装到目标版本后，下次启动的 check 会清理它。
      try {
        await registry.record(asset, release.version, path);
      } on Object {
        // 登记失败不影响本次安装。
      }
      return await ref.read(updateInstallerProvider).install(path, release);
    } on Object catch (e) {
      state = state.copyWith(
        busy: false,
        progress: 0,
        failure: UpdateFailure.install,
        message: '$e',
      );
      rethrow;
    } finally {
      if (state.busy) state = state.copyWith(busy: false);
    }
  }

  /// 用户选择「忽略此版本」：写入本地，后续自动检测不再提示。
  Future<void> skipThisVersion() async {
    final version = state.release?.version;
    if (version == null) return;
    await ref.read(updatePreferencesProvider).setSkippedVersion(version);
    state = state.copyWith(clearRelease: true, upToDate: true);
  }

  /// 打开发布页（iOS / 权限被永久拒绝时的兜底）。
  Future<void> openReleasePage() async {
    final url = state.release?.htmlUrl;
    if (url == null || url.isEmpty) return;
    await ref.read(updateInstallerProvider).openStore();
  }
}
