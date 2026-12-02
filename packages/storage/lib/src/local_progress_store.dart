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

  /// 已知的词库键（与 `progressDatasetId` 的取值一致）。
  static const List<String> _knownDatasetIds = <String>[
    'word-atlas-open',
    'word-atlas-private',
  ];

  /// 每个词库一份进度：`word-atlas:v2:<datasetId>`。
  static String _keyFor(String datasetId) => 'word-atlas:v2:$datasetId';

  Progress _progress = const Progress();
  AppSettings _settings = const AppSettings();

  /// 最近一次导入涉及的词库数；未导入过为 0。
  int _importedDatasets = 0;

  /// 分组导入是否走的「多词库」路径。
  bool _groupedImport = false;

  /// 分组导入的异步落盘任务；[importAndSave] 会等待它完成。
  Future<void> _pendingWrites = Future<void>.value();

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
  String exportBackup() {
    final exported = DateTime.now().toIso8601String();
    return jsonEncode({
      'app': 'word-atlas',
      'version': 2,
      'exported': exported,
      // 保留旧字段，兼容只认识 exportedAt 的 Flutter 读取方。
      'exportedAt': exported,
      'progress': <String, dynamic>{
        ..._progress.toJson(),
        'session': null,
      },
      'settings': _settings.toJson(),
    });
  }

  @override
  String exportAllBackups() {
    final progresses = <String, dynamic>{};
    final prefs = _prefs;
    if (prefs != null) {
      for (final id in _knownDatasetIds) {
        final raw = prefs.getString(_keyFor(id));
        if (raw == null) continue;
        try {
          final json = jsonDecode(raw);
          if (json is! Map<String, dynamic>) continue;
          // 先验证可解析，避免把损坏的键写进备份。
          Progress.fromJson(json);
          progresses[id] = <String, dynamic>{...json, 'session': null};
        } catch (_) {
          continue;
        }
      }
    }
    final exported = DateTime.now().toIso8601String();
    return jsonEncode({
      'app': 'word-atlas',
      'version': 2,
      'exported': exported,
      // 保留旧字段，兼容只认识 exportedAt 的 Flutter 读取方。
      'exportedAt': exported,
      'kind': 'grouped',
      'progresses': progresses,
      'settings': _settings.toJson(),
    });
  }

  @override
  int importedDatasetCount() => _importedDatasets;

  /// 版本字段只在“存在”时校验：缺失视为旧 Flutter 备份，继续兼容。
  static bool _versionPresentAndUnsupported(Map<String, dynamic> json) =>
      json.containsKey('version') && json['version'] != 2;

  /// 导入备份，兼容单库（`progress`）与分组（`progresses`）两种格式。
  ///
  /// 校验参考仓库 v2 契约：`app` / 外层 `version` / `progress.version`
  /// 只要“存在”就必须是认可的值（app=word-atlas、version=2），
  /// 缺失时兼容旧 Flutter 备份；`exported` / `exportedAt` 只是元信息。
  /// 所有校验与解析都在提交之前完成，拒绝时内存状态与磁盘均不被改动。
  ///
  /// 分组格式会按 key 写回各自的词库键（未知 datasetId 也接受），
  /// 并把内存进度切到当前 `settings.dataset` 对应的那份；缺失时保持不变。
  /// 分组写盘是异步的，需要落盘完成请用 [importAndSave]。
  @override
  bool importBackup(String json) {
    final Map<String, dynamic> root;
    try {
      root = jsonDecode(json) as Map<String, dynamic>;
    } catch (_) {
      return false;
    }

    // 先校验、后提交：以下任何一处失败都不能触碰现有进度与设置。
    if (root.containsKey('app') && root['app'] != 'word-atlas') return false;
    if (_versionPresentAndUnsupported(root)) return false;

    final rawSettings = root['settings'];
    if (rawSettings != null && rawSettings is! Map<String, dynamic>) {
      return false;
    }
    final AppSettings? settings;
    try {
      settings =
          rawSettings == null ? null : AppSettings.fromJson(rawSettings);
    } catch (_) {
      return false;
    }

    final progresses = root['progresses'];
    if (progresses != null) {
      if (progresses is! Map<String, dynamic>) return false;
      // 空分组与版本/app 校验一样属于拒绝：不重置计数、不写盘。
      if (progresses.isEmpty) return false;
      final parsed = <String, Progress>{};
      try {
        for (final entry in progresses.entries) {
          final value = entry.value;
          if (value is! Map<String, dynamic>) return false;
          if (_versionPresentAndUnsupported(value)) return false;
          parsed[entry.key] =
              Progress.fromJson(value).copyWith(datasetId: entry.key);
        }
      } catch (_) {
        return false;
      }
      if (settings != null) _settings = settings;
      _importedDatasets = parsed.length;
      _groupedImport = true;
      _pendingWrites = _writeDatasets(parsed);
      final current = progressDatasetId(_settings.dataset);
      final restored = parsed[current];
      if (restored != null) _progress = restored;
      return true;
    }

    final p = root['progress'];
    if (p is! Map<String, dynamic>) return false;
    if (_versionPresentAndUnsupported(p)) return false;
    final Progress progress;
    try {
      progress = Progress.fromJson(p);
    } catch (_) {
      return false;
    }
    if (settings != null) _settings = settings;
    _progress = progress;
    _importedDatasets = 1;
    _groupedImport = false;
    return true;
  }

  Future<bool> importAndSave(String json) async {
    final ok = importBackup(json);
    if (!ok) return false;
    if (_groupedImport) {
      await _pendingWrites;
    } else {
      await saveProgress(_progress);
    }
    return true;
  }

  /// 把分组备份里的各词库进度写回各自键。
  Future<void> _writeDatasets(Map<String, Progress> datasets) async {
    final prefs = await _instance();
    for (final entry in datasets.entries) {
      await prefs.setString(
        _keyFor(entry.key),
        jsonEncode(entry.value.toJson()),
      );
    }
  }
}
