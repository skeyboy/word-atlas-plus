import 'dart:io';

import 'package:injectable/injectable.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

part 'me_controller.g.dart';

/// 设置页写入操作：直接通过 getIt 容器更新本地存储。
@riverpod
class MeActions extends _$MeActions {
  @override
  void build() {}

  Future<void> setAccent(String v) => _update((s) => s.copyWith(accent: v));
  Future<void> setTheme(String v) => _update((s) => s.copyWith(theme: v));
  Future<void> setDailyNew(int v) => _update((s) => s.copyWith(dailyNew: v));
  Future<void> setRetention(double v) => _update((s) => s.copyWith(retention: v));
  Future<void> setAmbience(String v) => _update((s) => s.copyWith(ambience: v));
  Future<void> setSfx(bool v) => _update((s) => s.copyWith(sfx: v));

  Future<void> _update(AppSettings Function(AppSettings) patch) async {
    final store = ref.read(progressStoreProvider);
    await store.saveSettings(patch(store.settings));
    ref.invalidate(appSettingsProvider);
  }

  Future<void> reset() async {
    final store = ref.read(progressStoreProvider);
    await store.clear();
    ref.invalidate(progressStreamProvider);
  }

  Future<bool> importBackup(String json) async {
    final store = ref.read(progressStoreProvider) as dynamic;
    return await store.importAndSave(json) as bool;
  }
}

/// 文件选择/保存由宿主注入（移动端与桌面端实现不同）。
abstract interface class BackupFilePicker {
  Future<String?> pickJson();
  Future<void> saveJson(String content, String name);
}

@LazySingleton(as: BackupFilePicker)
class NoopFilePicker implements BackupFilePicker {
  @override
  Future<String?> pickJson() async => null;

  @override
  Future<void> saveJson(String content, String name) async {
    if (Platform.isIOS || Platform.isAndroid) return;
  }
}
