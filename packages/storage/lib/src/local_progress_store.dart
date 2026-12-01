import 'dart:convert';

import 'package:injectable/injectable.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:word_atlas_core/core.dart';

/// 基于 shared_preferences 的本地进度存储，JSON 直接对应备份格式。
/// 宿主 App 启动时调用 [initialize]。
@LazySingleton(as: ProgressStore)
class LocalProgressStore implements ProgressStore {
  LocalProgressStore();

  SharedPreferences? _prefs;

  static const String _settingsKey = 'word-atlas:settings';
  static const String _progressKey = 'word-atlas:v2:word-atlas-open';

  Progress _progress = const Progress();
  AppSettings _settings = const AppSettings();

  @override
  Progress get progress => _progress;

  @override
  AppSettings get settings => _settings;

  Future<void> initialize() async {
    _prefs ??= await SharedPreferences.getInstance();
    final p = _prefs!.getString(_progressKey);
    final s = _prefs!.getString(_settingsKey);
    if (p != null) {
      try {
        _progress = Progress.fromJson(jsonDecode(p) as Map<String, dynamic>);
      } catch (_) {
        _progress = const Progress();
      }
    }
    if (s != null) {
      try {
        _settings = AppSettings.fromJson(jsonDecode(s) as Map<String, dynamic>);
      } catch (_) {
        _settings = const AppSettings();
      }
    }
  }

  @override
  Future<void> saveProgress(Progress progress) async {
    _progress = progress;
    await _prefs!.setString(_progressKey, jsonEncode(progress.toJson()));
  }

  @override
  Future<void> saveSettings(AppSettings settings) async {
    _settings = settings;
    await _prefs!.setString(_settingsKey, jsonEncode(settings.toJson()));
  }

  @override
  Future<void> clear() async {
    _progress = const Progress();
    await _prefs!.remove(_progressKey);
  }

  @override
  String exportBackup() => jsonEncode({
        'app': 'word-atlas',
        'exportedAt': DateTime.now().toIso8601String(),
        'progress': _progress.toJson(),
        'settings': _settings.toJson(),
      });

  @override
  bool importBackup(String json) {
    try {
      final root = jsonDecode(json) as Map<String, dynamic>;
      final p = root['progress'] as Map<String, dynamic>?;
      if (p == null) return false;
      _progress = Progress.fromJson(p);
      final s = root['settings'] as Map<String, dynamic>?;
      if (s != null) _settings = AppSettings.fromJson(s);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> importAndSave(String json) async {
    final ok = importBackup(json);
    if (ok) await saveProgress(_progress);
    return ok;
  }
}
