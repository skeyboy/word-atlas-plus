import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_network/network.dart';
import 'package:word_atlas_storage/storage.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';
import 'package:word_atlas_feature_me/feature_me.dart';

import 'package:word_atlas_mobile/src/backup_file_picker.dart';
import 'package:word_atlas_mobile/src/di.dart';

/// 冒烟测试：宿主 DI 容器必须能解析所有跨包依赖。
/// 回归此前的阻断缺陷——@InjectableInit() 不扫描依赖包导致 appLocator 为空。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // configureDependencies 内部 registerLazySingleton 用 isRegistered 防重复；
    // getIt 是全局单例，跨测试需 reset，避免第二次 setUp 跳过注册。
    await appLocator.reset();
  });

  test('configureDependencies 后所有关键依赖可解析', () async {
    await configureDependencies();

    expect(appLocator.isRegistered<ProgressStore>(), isTrue);
    expect(appLocator.isRegistered<LocalProgressStore>(), isTrue);
    expect(appLocator.isRegistered<BooksStore>(), isTrue);
    expect(appLocator.isRegistered<UpdateArtifactRegistry>(), isTrue);
    expect(appLocator.isRegistered<Dio>(), isTrue);
    expect(appLocator.isRegistered<AtlasApi>(), isTrue);
    expect(appLocator.isRegistered<BooksApi>(), isTrue);
    expect(appLocator.isRegistered<ReadingApi>(), isTrue);
    expect(appLocator.isRegistered<ParaphraseApi>(), isTrue);
    expect(appLocator.isRegistered<ConfusablesApi>(), isTrue);
    expect(appLocator.isRegistered<AtlasSource>(), isTrue);
    expect(appLocator.isRegistered<BooksSource>(), isTrue);
    expect(appLocator.isRegistered<ReadingSource>(), isTrue);
    expect(appLocator.isRegistered<ParaphraseSource>(), isTrue);
    expect(appLocator.isRegistered<ConfusableSource>(), isTrue);
    expect(appLocator.isRegistered<SpecialtyDrillStore>(), isTrue);
    // 备份文件选择器必须由宿主注册真实实现，而不是 feature_me 的 Noop。
    expect(appLocator.isRegistered<BackupFilePicker>(), isTrue);
    expect(appLocator<BackupFilePicker>(), isA<MobileFilePicker>());
  });

  test('解析出的实例类型正确且核心端口可用', () async {
    await configureDependencies();

    expect(appLocator<ProgressStore>(), isA<LocalProgressStore>());
    expect(appLocator<AtlasSource>(), isA<AtlasSource>());
    expect(appLocator<BooksSource>(), isA<BooksSource>());
    expect(appLocator<ReadingSource>(), isA<ReadingSource>());
    expect(appLocator<ParaphraseSource>(), isA<RemoteParaphraseSource>());
    expect(appLocator<ConfusableSource>(), isA<RemoteConfusableSource>());
    expect(appLocator<SpecialtyDrillStore>(), isA<SpecialtyDrillStore>());
    expect(appLocator<BooksStore>(), isA<BooksStore>());
    // 端口方法可调用（URL 构造不依赖网络）
    expect(appLocator<AtlasSource>().imageUrl('w1'), contains('w1'));
    expect(appLocator<BooksSource>().coverUrl('b1', thumb: true), contains('cover-480'));
  });

  test('SpecialtyDrillStore 与 ProgressStore 共用实例，写入 drill 后 progress.drills 含该键', () async {
    await configureDependencies();

    final progress = appLocator<ProgressStore>();
    const key = 'para:w1';
    expect(progress.progress.drills.containsKey(key), isFalse);

    final drill = appLocator<SpecialtyDrillStore>();
    const now = 1700000000000;
    final record = await drill.recordAnswer(key, correct: 2, total: 3, now: now);

    // 记录经 SpecialtyDrillStore 落到了同一个 ProgressStore 实例上。
    expect(record.n, 1);
    expect(record.c, 2);
    expect(record.last, now);
    expect(progress.progress.drills.containsKey(key), isTrue);
    expect(progress.progress.drills[key]!.c, 2);
    expect(drill.records.containsKey(key), isTrue);
    expect(drill.record(key)?.last, now);
  });
}
