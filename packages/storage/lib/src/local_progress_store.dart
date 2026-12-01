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
  static const String _openDatasetId = 'word-atlas-open';

  /// 每个词库一份进度：`word-atlas:v2:<datasetId>`。
  static String _keyFor(String datasetId) => 'word-atlas:v2:$datasetId';

  Progress _progress = const Progress();
  AppSettings _settings = const AppSettings();

  @override
  Progress get progress => _progress;

  @override
  AppSettings get settings => _settings;

  Future<SharedPreferences> _instance() async =>
      _prefs ??= await SharedPreferences.getInstance();

  Future<void> initialize() async {
    final prefs = await _instance();
    final p = prefs.getString(_keyFor(_openDatasetId));
    final s = prefs.getString(_settingsKey);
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
    // 重启后按已保存的词库选择载入对应进度（默认 open 已在上方载入）。
    if (isPrivateDataset(_settings.dataset)) {
      await switchDataset(progressDatasetId(_settings.dataset));
    }
  }

  @override
  Future<void> saveProgress(Progress progress) async {
    _progress = progress;
    final prefs = await _instance();
    await prefs.setString(_keyFor(progress.datasetId), jsonEncode(progress.toJson()));
  }

  @override
  Future<void> saveSettings(AppSettings settings) async {
    _settings = settings;
    final prefs = await _instance();
    await prefs.setString(_settingsKey, jsonEncode(settings.toJson()));
  }

  /// 切换词库：先把当前进度写回自身键，再从目标词库键载入。
  /// 目标键缺失或解析失败时使用该词库的空进度。
  Future<void> switchDataset(String datasetId) async {
    final prefs = await _instance();
    await prefs.setString(
      _keyFor(_progress.datasetId),
      jsonEncode(_progress.toJson()),
    );
    final raw = prefs.getString(_keyFor(datasetId));
    var next = const Progress();
    if (raw != null) {
      try {
        next = Progress.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      } catch (_) {
        next = const Progress();
      }
    }
    // 强制对齐目标词库，避免旧备份里的 datasetId 覆盖当前选择。
    _progress = next.copyWith(datasetId: datasetId);
  }

  @override
  Future<void> clear() async {
    final key = _keyFor(_progress.datasetId);
    _progress = const Progress().copyWith(datasetId: _progress.datasetId);
    final prefs = await _instance();
    await prefs.remove(key);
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
