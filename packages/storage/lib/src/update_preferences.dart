import 'package:injectable/injectable.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:word_atlas_core/core.dart';

/// 更新检测的轻量本地状态。
///
/// 不进备份、不进 `AppSettings`：这是设备本地的「上次检查时间 / 忽略版本」，
/// 不应随进度备份迁移到另一台设备。
@LazySingleton(as: UpdatePreferences)
class LocalUpdatePreferences implements UpdatePreferences {
  LocalUpdatePreferences({SharedPreferences? prefs}) : _prefs = prefs;

  static const String lastCheckKey = 'word-atlas:update:last-check';
  static const String skippedVersionKey = 'word-atlas:update:skipped-version';

  SharedPreferences? _prefs;

  Future<SharedPreferences> _instance() async =>
      _prefs ??= await SharedPreferences.getInstance();

  @override
  String get lastCheckDate => _prefs?.getString(lastCheckKey) ?? '';

  @override
  String get skippedVersion => _prefs?.getString(skippedVersionKey) ?? '';

  /// 异步读取（启动时尚未 getInstance 时用）。
  @override
  Future<String> readLastCheckDate() async =>
      (await _instance()).getString(lastCheckKey) ?? '';

  Future<String> readSkippedVersion() async =>
      (await _instance()).getString(skippedVersionKey) ?? '';

  @override
  Future<void> markChecked(String date) async {
    final prefs = await _instance();
    await prefs.setString(lastCheckKey, date);
  }

  @override
  Future<void> setSkippedVersion(String version) async {
    final prefs = await _instance();
    if (version.isEmpty) {
      await prefs.remove(skippedVersionKey);
    } else {
      await prefs.setString(skippedVersionKey, version);
    }
  }
}
