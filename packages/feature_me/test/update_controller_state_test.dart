import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_me/src/update/update_controller.dart';

class _FakeSource implements UpdateSource {
  Object? error;
  UpdateRelease? release;
  int calls = 0;

  @override
  Future<UpdateRelease?> fetchLatest({bool includePrerelease = false}) async {
    calls++;
    if (error != null) throw error!;
    return release;
  }
}

class _FakePrefs implements UpdatePreferences {
  @override
  String lastCheckDate = '';
  @override
  String skippedVersion = '';
  int markCount = 0;

  @override
  Future<String> readLastCheckDate() async => lastCheckDate;

  @override
  Future<void> markChecked(String date) async {
    markCount++;
    lastCheckDate = date;
  }

  @override
  Future<void> setSkippedVersion(String version) async =>
      skippedVersion = version;
}

class _FakeDownloader implements UpdateDownloader {
  Object? error;
  int calls = 0;

  @override
  Future<String> download(
    UpdateAsset asset, {
    void Function(int received, int total)? onProgress,
  }) async {
    calls++;
    if (error != null) throw error!;
    onProgress?.call(50, 100);
    return '/tmp/update.apk';
  }
}

class _FakeRegistry implements UpdateArtifactRegistry {
  String? reusable;
  final List<(UpdateAsset, String, String)> recorded = <(UpdateAsset, String, String)>[];
  String? cleanedAt;

  @override
  Future<String?> findReusable(UpdateAsset asset, String currentVersion) async =>
      reusable;

  @override
  Future<void> record(UpdateAsset asset, String version, String path) async {
    recorded.add((asset, version, path));
  }

  @override
  Future<int> cleanupInstalled(String currentVersion) async {
    cleanedAt = currentVersion;
    return 0;
  }

  @override
  Future<void> discard(String path) async {}
}

class _FakeInstaller implements UpdateInstaller {
  int calls = 0;

  @override
  Future<UpdateInstallOutcome> install(
    String filePath,
    UpdateRelease release,
  ) async {
    calls++;
    return UpdateInstallOutcome.needsRestart;
  }

  @override
  Future<void> openStore() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const infoChannel = MethodChannel('dev.fluttercommunity.plus/package_info');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUpAll(() {
    messenger.setMockMethodCallHandler(infoChannel, (call) async {
      return <String, dynamic>{
        'appName': 'Word Atlas',
        'packageName': 'com.skeyboy.wordatlas',
        'version': '1.0.0',
        'buildNumber': '1',
      };
    });
  });

  tearDownAll(() {
    messenger.setMockMethodCallHandler(infoChannel, null);
  });

  final release = UpdateRelease(
    version: '1.0.1',
    assets: [
      UpdateAsset(name: 'update.apk', url: 'https://example.com/update.apk'),
    ],
  );

  late _FakeSource source;
  late _FakePrefs prefs;
  late _FakeDownloader downloader;
  late _FakeInstaller installer;
  late _FakeRegistry registry;
  late ProviderContainer container;

  setUp(() {
    source = _FakeSource();
    prefs = _FakePrefs();
    downloader = _FakeDownloader();
    installer = _FakeInstaller();
    registry = _FakeRegistry();
    container = ProviderContainer(
      overrides: [
        updateSourceProvider.overrideWithValue(source),
        updatePreferencesProvider.overrideWithValue(prefs),
        updateDownloaderProvider.overrideWithValue(downloader),
        updateInstallerProvider.overrideWithValue(installer),
        updateArtifactRegistryProvider.overrideWithValue(registry),
        updatePlatformProvider.overrideWithValue(UpdatePlatform.android),
      ],
    );
    addTearDown(container.dispose);
  });

  UpdateController controller() =>
      container.read(updateControllerProvider.notifier);

  test('今天已检测时提前返回也会复位 checking', () async {
    prefs.lastCheckDate = updateDateKey(DateTime.now());

    await controller().check();

    expect(container.read(updateControllerProvider).checking, isFalse);
    expect(source.calls, 0);
    expect(prefs.markCount, 0);
  });

  test('网络失败不写死检测日期，下次仍能重试', () async {
    source.error = StateError('offline');

    await controller().check();
    var state = container.read(updateControllerProvider);
    expect(state.checking, isFalse);
    expect(state.failure, UpdateFailure.network);
    expect(prefs.markCount, 0);

    source
      ..error = null
      ..release = release;
    await controller().check();

    state = container.read(updateControllerProvider);
    expect(prefs.markCount, 1);
    expect(state.hasUpdate, isTrue);
    expect(state.failure, isNull);
  });

  test('下载失败后复位 busy/progress，可再次点击重试', () async {
    source.release = release;
    await controller().check();
    expect(container.read(updateControllerProvider).hasUpdate, isTrue);

    downloader.error = StateError('checksum failed');
    await expectLater(controller().install(), throwsA(isA<StateError>()));
    var state = container.read(updateControllerProvider);
    expect(state.busy, isFalse);
    expect(state.progress, 0);
    expect(state.failure, UpdateFailure.install);

    downloader.error = null;
    expect(await controller().install(), UpdateInstallOutcome.needsRestart);
    state = container.read(updateControllerProvider);
    expect(state.busy, isFalse);
    expect(state.progress, 1);
    expect(downloader.calls, 2);
    expect(installer.calls, 1);
  });

  test('check 拿到当前版本后清理已安装的旧包', () async {
    source.release = release;
    await controller().check();
    expect(registry.cleanedAt, '1.0.0');
  });

  test('有可复用包时跳过下载，但仍登记并交给安装器', () async {
    source.release = release;
    await controller().check();

    registry.reusable = '/persistent/update.apk';
    final outcome = await controller().install();
    expect(outcome, UpdateInstallOutcome.needsRestart);
    expect(downloader.calls, 0, reason: '有已下载包不应重复下载');
    expect(installer.calls, 1);
    expect(registry.recorded, hasLength(1));
    expect(registry.recorded.single.$2, '1.0.1');
  });

  test('force 检测绕过「今天已检测」与「忽略此版本」', () async {
    source.release = release;
    prefs
      ..lastCheckDate = updateDateKey(DateTime.now())
      ..skippedVersion = '1.0.1';

    await controller().check();
    expect(container.read(updateControllerProvider).hasUpdate, isFalse);
    expect(source.calls, 0);

    await controller().check(force: true);
    expect(container.read(updateControllerProvider).hasUpdate, isTrue);
    expect(source.calls, 1);
  });
}
