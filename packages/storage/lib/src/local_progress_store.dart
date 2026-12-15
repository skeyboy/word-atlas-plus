import 'dart:async';
import 'dart:convert';

import 'package:injectable/injectable.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:word_atlas_core/core.dart';

import 'recovery_snapshot.dart';

/// 备份的种类。
enum BackupKind {
  /// JSON 非法或校验不通过。
  invalid,

  /// 单库备份（含 `progress` 段）。
  single,

  /// 分组备份（含 `progresses` 段）。
  grouped,
}

/// [LocalProgressStore.inspectBackup] 的只读检查结果。
class BackupInspection {
  const BackupInspection({
    required this.kind,
    this.sourceDatasetId,
    this.cardCount = 0,
    this.datasetIds = const <String>[],
    this.datasetMismatch = false,
  });

  /// 备份种类。
  final BackupKind kind;

  /// 仅 [BackupKind.single] 有值：备份 `progress.datasetId`，缺失为 null。
  final String? sourceDatasetId;

  /// 仅 [BackupKind.single] 有意义：`progress.cards` 的条目数，缺失为 0。
  final int cardCount;

  /// 仅 [BackupKind.grouped] 有值：分组里的 datasetId，按字典序排序。
  final List<String> datasetIds;

  /// single 备份且来源词库与当前词库不一致（跨库导入提示）。
  final bool datasetMismatch;

  bool get isValid => kind != BackupKind.invalid;
  bool get isGrouped => kind == BackupKind.grouped;
}

/// 内部解析结果：校验通过后的备份内容。
class _BackupParse {
  const _BackupParse.grouped(this.settings, this.grouped)
      : single = null,
        singleJson = null;

  const _BackupParse.single(this.settings, this.single, this.singleJson)
      : grouped = null;

  /// 备份中的 settings 段；缺失为 null。
  final AppSettings? settings;

  /// 分组备份：datasetId → 已解析并对齐 key 的进度。
  final Map<String, Progress>? grouped;

  /// 单库备份：已解析的进度。
  final Progress? single;

  /// 单库备份的原始 progress JSON（供 inspectBackup 读取缺失字段）。
  final Map<String, dynamic>? singleJson;
}

/// 基于 shared_preferences 的本地进度存储，JSON 直接对应备份格式。
/// 宿主 App 启动时调用 [initialize]。
///
/// 同时实现 [ProgressReadOnlyGuard]：磁盘进度由更高 schema 版本写入或结构畸形时
/// 进入只读，期间所有写路径短路，避免当前版本静默降级后覆盖不可逆的数据。
@LazySingleton(as: ProgressStore)
class LocalProgressStore implements ProgressStore, ProgressReadOnlyGuard {
  /// [recovery] 为可选的影子备份存储：默认 null 时行为与历史版本完全一致
  /// （大量单测以无参构造运行）。宿主 DI 注入真实实现后启用跨卸载恢复。
  LocalProgressStore({RecoverySnapshotStore? recovery})
      : _recovery = recovery;

  /// 影子备份端口。读/写失败由实现内部吞掉，这里只负责编排。
  final RecoverySnapshotStore? _recovery;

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

  /// 当前打开词库的只读原因；非 none 时所有写路径短路，磁盘零改动。
  ProgressReadOnlyReason _readOnly = ProgressReadOnlyReason.none;

  /// 最近一次分组导出跳过的词库键（版本不支持/畸形/解析失败）。
  List<String> _lastExportSkippedDatasetIds = const <String>[];

  /// 最近一次分组导出跳过原因：datasetId → 版本状态名或 `parseFailed`。
  Map<String, String> _lastExportSkippedReasons = const <String, String>{};

  /// 最近一次 [exportAllBackups] 跳过的词库键（只读快照）。
  List<String> get lastExportSkippedDatasetIds =>
      List<String>.unmodifiable(_lastExportSkippedDatasetIds);

  /// 最近一次 [exportAllBackups] 的跳过原因（只读快照）。
  Map<String, String> get lastExportSkippedReasons =>
      Map<String, String>.unmodifiable(_lastExportSkippedReasons);

  @override
  Progress get progress => _progress;

  @override
  AppSettings get settings => _settings;

  @override
  ProgressReadOnlyReason get progressReadOnlyReason => _readOnly;

  /// 宽松 JSON 解码：失败返回 null，由调用方决定是空进度还是畸形。
  static Object? _decodeOrNull(String raw) {
    try {
      return jsonDecode(raw);
    } catch (_) {
      return null;
    }
  }

  /// 磁盘原文 → 只读原因：只有「更高版本」与「畸形」会置位。
  /// 缺失（null）视为可写，与「键不存在」的既有行为一致。
  static ProgressReadOnlyReason _reasonFor(String? raw) {
    if (raw == null) return ProgressReadOnlyReason.none;
    final decoded = _decodeOrNull(raw);
    if (decoded == null) return ProgressReadOnlyReason.malformed;
    return switch (progressVersionStatus(decoded)) {
      ProgressVersionStatus.unsupportedNewer =>
        ProgressReadOnlyReason.newerVersion,
      ProgressVersionStatus.malformed => ProgressReadOnlyReason.malformed,
      ProgressVersionStatus.supported ||
      ProgressVersionStatus.legacyNoVersion =>
        ProgressReadOnlyReason.none,
    };
  }

  Future<SharedPreferences> _instance() async =>
      _prefs ??= await SharedPreferences.getInstance();

  Future<void> initialize() async {
    final prefs = await _instance();
    final p = prefs.getString(_keyFor(_openDatasetId));
    final s = prefs.getString(_settingsKey);
    // 高版本数据不塞进当前模型，内存保持空进度；畸形同样保持空进度。
    _readOnly = _reasonFor(p);
    if (p != null) {
      _progress = tryParseProgress(_decodeOrNull(p)) ?? const Progress();
    }
    if (s != null) {
      _settings = tryParseAppSettings(_decodeOrNull(s)) ?? const AppSettings();
    }
    // 重启后按已保存的词库选择载入对应进度（默认 open 已在上方载入）。
    if (isPrivateDataset(_settings.dataset)) {
      await switchDataset(progressDatasetId(_settings.dataset));
    }
    // 全新安装（本地无进度/设置）时从影子快照恢复，先于对外暴露进度。
    await _restoreFromSnapshotIfPristine(prefs);
  }

  /// 全新安装判定：磁盘上既无设置键，也无任何 `word-atlas:v2:` 进度键。
  /// 只有在此状态下才允许影子恢复，避免覆盖用户主动清空/已有进度。
  bool _isPristine(SharedPreferences prefs) =>
      !prefs.containsKey(_settingsKey) &&
      !prefs.getKeys().any((key) => key.startsWith('word-atlas:v2:'));

  Future<void> _restoreFromSnapshotIfPristine(SharedPreferences prefs) async {
    final recovery = _recovery;
    if (recovery == null || !_isPristine(prefs)) return;
    final String? json;
    try {
      json = await recovery.readSnapshot();
    } catch (_) {
      return;
    }
    if (json == null || json.isEmpty) return;
    try {
      // importAndSave 复用既有版本门禁与零改动校验；非法快照返回 false。
      final ok = await importAndSave(json);
      if (ok && _readOnly == ProgressReadOnlyReason.none) {
        // 分组快照含 settings，导入只更新内存，这里补齐落盘，避免下次又
        // 走恢复路径；单库快照的 dataset 强制对齐当前词库，同样要落盘。
        await saveSettings(_settings);
      }
    } catch (_) {
      // 快照损坏或任何异常都不得阻断启动；内存/磁盘已由 importAndSave 保证
      // 拒绝时零改动。
    }
  }

  /// 把当前全部词库进度 + 设置的分组快照镜像到影子存储。
  /// 只读期间跳过：此时磁盘原文由更高版本写入或畸形，导出会是空进度，
  /// 不能拿它覆盖快照里可能完好的数据。
  Future<void> _mirrorSnapshot() async {
    final recovery = _recovery;
    if (recovery == null || _readOnly != ProgressReadOnlyReason.none) return;
    await recovery.writeSnapshot(exportAllBackups());
  }

  @override
  Future<void> saveProgress(Progress progress) async {
    if (_readOnly != ProgressReadOnlyReason.none) return;
    _progress = progress;
    final prefs = await _instance();
    await prefs.setString(_keyFor(progress.datasetId), jsonEncode(progress.toJson()));
    // 影子备份不阻塞主流程：无插件/受限目录时插件调用可能挂起或变慢。
    unawaited(_mirrorSnapshot());
  }

  @override
  Future<void> saveSettings(AppSettings settings) async {
    if (_readOnly != ProgressReadOnlyReason.none) return;
    _settings = settings;
    final prefs = await _instance();
    await prefs.setString(_settingsKey, jsonEncode(settings.toJson()));
    // 影子备份不阻塞主流程：无插件/受限目录时插件调用可能挂起或变慢。
    unawaited(_mirrorSnapshot());
  }

  /// 切换词库：先把当前进度写回自身键，再从目标词库键载入。
  /// 目标键缺失或解析失败时使用该词库的空进度。
  ///
  /// 只读期间不回写当前键（否则会覆盖掉不可安全读取的原文）；
  /// 只读标志按目标词库重新判定，因为保护是「按当前打开词库」维度的。
  Future<void> switchDataset(String datasetId) async {
    final prefs = await _instance();
    if (_readOnly == ProgressReadOnlyReason.none) {
      await prefs.setString(
        _keyFor(_progress.datasetId),
        jsonEncode(_progress.toJson()),
      );
    }
    final raw = prefs.getString(_keyFor(datasetId));
    _readOnly = _reasonFor(raw);
    final next = (raw == null ? null : tryParseProgress(_decodeOrNull(raw))) ??
        const Progress();
    // 强制对齐目标词库，避免旧备份里的 datasetId 覆盖当前选择。
    _progress = next.copyWith(datasetId: datasetId);
  }

  @override
  Future<void> clear() async {
    // 只读期间既不清键也不改内存，保留不可安全覆盖的原文。
    if (_readOnly != ProgressReadOnlyReason.none) return;
    final key = _keyFor(_progress.datasetId);
    _progress = const Progress().copyWith(datasetId: _progress.datasetId);
    final prefs = await _instance();
    await prefs.remove(key);
    // 同步镜像：用户主动清空后快照里该词库键消失，重装才不会错误恢复旧数据。
    // 影子备份不阻塞主流程：无插件/受限目录时插件调用可能挂起或变慢。
    unawaited(_mirrorSnapshot());
  }

  /// 用户确认放弃只读保护：仅清标志，不落盘；后续 save 才会覆盖。
  @override
  Future<void> discardReadOnlyProgress() async {
    _readOnly = ProgressReadOnlyReason.none;
  }

  /// 当前是否可安全导出单库备份。
  ///
  /// 只读期间磁盘进度由更高版本写入或结构畸形，内存进度只是空占位，
  /// 直接导出会产出一份空进度备份，用户可能拿它覆盖真数据；因此为 false。
  /// 分组导出不受此限制：它直接读各词库键并跳过不可安全解析的项。
  bool get canExportBackup => _readOnly == ProgressReadOnlyReason.none;

  /// 只读感知的单库导出快照。
  ///
  /// 只读期间返回 null：既不静默产出空进度备份，也不把不可安全解析的
  /// 磁盘原文塞进 `progress` 段伪装成可导入备份。可导出时返回与
  /// [exportBackup] 完全相同的内容。调用方拿到 null 必须阻止保存。
  String? exportBackupSnapshot() => canExportBackup ? exportBackup() : null;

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
    final skippedIds = <String>[];
    final skippedReasons = <String, String>{};
    final prefs = _prefs;
    if (prefs != null) {
      for (final id in _knownDatasetIds) {
        final raw = prefs.getString(_keyFor(id));
        if (raw == null) continue;
        final decoded = _decodeOrNull(raw);
        final status = progressVersionStatus(decoded);
        // 版本门禁与导入端口径一致：只导出当前版本与无版本的旧格式。
        // 高版本/畸形原文若原样写入 progresses，导入端会整包拒绝。
        if (status != ProgressVersionStatus.supported &&
            status != ProgressVersionStatus.legacyNoVersion) {
          skippedIds.add(id);
          skippedReasons[id] = status.name;
          continue;
        }
        if (decoded is! Map<String, dynamic>) {
          skippedIds.add(id);
          skippedReasons[id] = ProgressVersionStatus.malformed.name;
          continue;
        }
        // 先验证可解析，避免把损坏的键写进备份。
        try {
          Progress.fromJson(decoded);
        } catch (_) {
          skippedIds.add(id);
          skippedReasons[id] = 'parseFailed';
          continue;
        }
        progresses[id] = <String, dynamic>{...decoded, 'session': null};
      }
    }
    _lastExportSkippedDatasetIds = skippedIds;
    _lastExportSkippedReasons = skippedReasons;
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
      // 新增元信息：跳过项对外可见，导入端忽略未知字段，兼容既有备份。
      'skippedDatasetIds': skippedIds,
      'skippedReasons': skippedReasons,
    });
  }

  @override
  int importedDatasetCount() => _importedDatasets;

  /// 版本字段只在“存在”时校验：缺失视为旧 Flutter 备份，继续兼容。
  static bool _versionPresentAndUnsupported(Map<String, dynamic> json) =>
      json.containsKey('version') && json['version'] != 2;

  /// 共享的备份解析与校验：`app` / 外层 `version` / `progress.version`
  /// 只要“存在”就必须是认可的值（app=word-atlas、version=2），
  /// 缺失时兼容旧 Flutter 备份；`exported` / `exportedAt` 只是元信息。
  /// 所有校验与解析都在返回结果前完成；返回 null 表示校验失败。
  ///
  /// 含 `progresses` 视为分组（非法则拒绝），否则含 `progress` 视为单库，
  /// 两者都没有视为非法。此方法只读，不改任何内存状态。
  _BackupParse? _parseBackup(String json) {
    final Map<String, dynamic> root;
    try {
      root = jsonDecode(json) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }

    if (root.containsKey('app') && root['app'] != 'word-atlas') return null;
    if (_versionPresentAndUnsupported(root)) return null;

    final rawSettings = root['settings'];
    if (rawSettings != null && rawSettings is! Map<String, dynamic>) {
      return null;
    }
    final AppSettings? settings;
    try {
      settings =
          rawSettings == null ? null : AppSettings.fromJson(rawSettings);
    } catch (_) {
      return null;
    }

    final progresses = root['progresses'];
    if (progresses != null) {
      if (progresses is! Map<String, dynamic>) return null;
      // 空分组与版本/app 校验一样属于拒绝。
      if (progresses.isEmpty) return null;
      final parsed = <String, Progress>{};
      try {
        for (final entry in progresses.entries) {
          final value = entry.value;
          if (value is! Map<String, dynamic>) return null;
          if (_versionPresentAndUnsupported(value)) return null;
          parsed[entry.key] =
              Progress.fromJson(value).copyWith(datasetId: entry.key);
        }
      } catch (_) {
        return null;
      }
      return _BackupParse.grouped(settings, parsed);
    }

    final p = root['progress'];
    if (p is! Map<String, dynamic>) return null;
    if (_versionPresentAndUnsupported(p)) return null;
    final Progress progress;
    try {
      progress = Progress.fromJson(p);
    } catch (_) {
      return null;
    }
    return _BackupParse.single(settings, progress, p);
  }

  /// 只读检查备份：判定种类、来源词库与卡片数，供导入前 UI 提示。
  ///
  /// 与 [importBackup] 使用相同的校验口径；绝不修改内存状态、绝不写盘。
  BackupInspection inspectBackup(String json) {
    final parsed = _parseBackup(json);
    if (parsed == null) {
      return const BackupInspection(kind: BackupKind.invalid);
    }
    final grouped = parsed.grouped;
    if (grouped != null) {
      final ids = grouped.keys.toList()..sort();
      return BackupInspection(kind: BackupKind.grouped, datasetIds: ids);
    }
    final progressJson = parsed.singleJson!;
    final rawDatasetId = progressJson['datasetId'];
    final sourceDatasetId = rawDatasetId is String ? rawDatasetId : null;
    final cards = progressJson['cards'];
    final cardCount = cards is Map ? cards.length : 0;
    return BackupInspection(
      kind: BackupKind.single,
      sourceDatasetId: sourceDatasetId,
      cardCount: cardCount,
      datasetMismatch:
          sourceDatasetId != null && sourceDatasetId != _progress.datasetId,
    );
  }

  /// 导入备份，兼容单库（`progress`）与分组（`progresses`）两种格式。
  ///
  /// 校验参考仓库 v2 契约（见 [_parseBackup]）。
  /// 所有校验与解析都在提交之前完成，拒绝时内存状态与磁盘均不被改动。
  ///
  /// 单库格式一律并入当前词库：`datasetId` 强制对齐当前进度，
  /// 备份 settings 除 `dataset` 外的字段被采纳但词库选择保持不变，
  /// 因此写盘键与启动读盘键始终一致。
  ///
  /// 分组格式会按 key 写回各自的词库键（未知 datasetId 也接受），
  /// 并把内存进度切到当前 `settings.dataset` 对应的那份；缺失时保持不变。
  /// 分组写盘是异步的，需要落盘完成请用 [importAndSave]。
  @override
  bool importBackup(String json) {
    // 只读期间拒绝导入：导入最终会写盘，等于覆盖不可安全读取的原文。
    if (_readOnly != ProgressReadOnlyReason.none) return false;
    final parsed = _parseBackup(json);
    if (parsed == null) return false;

    final grouped = parsed.grouped;
    if (grouped != null) {
      if (parsed.settings != null) _settings = parsed.settings!;
      _importedDatasets = grouped.length;
      _groupedImport = true;
      _pendingWrites = _writeDatasets(grouped);
      final current = progressDatasetId(_settings.dataset);
      final restored = grouped[current];
      if (restored != null) _progress = restored;
      return true;
    }

    // 单库导入并入当前词库：先记住当前 datasetId，再提交。
    final currentDatasetId = _progress.datasetId;
    if (parsed.settings != null) {
      _settings = parsed.settings!.copyWith(dataset: _settings.dataset);
    }
    _progress = parsed.single!.copyWith(datasetId: currentDatasetId);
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
    // 分组导入走 _writeDatasets 直写多库键，不经过 saveProgress，
    // 这里统一镜像一次确保快照覆盖所有词库；单库重复镜像是幂等的。
    // 影子备份不阻塞主流程：无插件/受限目录时插件调用可能挂起或变慢。
    unawaited(_mirrorSnapshot());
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
