import 'dart:convert';
import 'dart:io';

import 'package:injectable/injectable.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:word_atlas_core/core.dart';

import 'recovery_snapshot.dart';

/// 解析更新包持久目录的回调（injectable 无法解析内联函数类型，需 typedef）。
typedef UpdateArtifactDirectoryResolver = Future<Directory> Function();

/// 已下载安装包的持久化登记。
///
/// 清单存 SharedPreferences（键 [kArtifactsKey]），文件落在持久目录
/// `<persistentRoot>/updates/`：桌面端在用户根目录、重启与卸载后都还在，
/// 移动端在沙盒 Documents（重启有效、卸载被清）。
///
/// 生命周期（对应 UI 的「下载 → 安装 → 下次启动」）：
/// 1. 下载完成并校验通过后 [record]：写入清单；
/// 2. 再次更新时先 [findReusable]：文件完好且目标版本尚未安装 → 直接复用，
///    不重复下载（这就是「重启后已下载的包依然有效」）；
/// 3. 安装到目标版本后，新版本启动检测时 [cleanupInstalled]：
///    当前版本已不低于包版本 → 删文件 + 移除清单项（「安装了对应包后才清理」）。
///
/// 所有 IO 都做防御：清单损坏视为空、文件缺失视为不可复用，
/// 单个包的失败不影响其它包与更新主流程。
@LazySingleton(as: UpdateArtifactRegistry)
class LocalUpdateArtifactRegistry implements UpdateArtifactRegistry {
  LocalUpdateArtifactRegistry({
    SharedPreferences? prefs,
    UpdateArtifactDirectoryResolver? updatesDirectory,
  })  : _prefs = prefs,
        _updatesDirectory = updatesDirectory;

  static const String kArtifactsKey = 'word-atlas:update:artifacts';
  static const String kUpdatesSubDirectory = 'updates';

  final SharedPreferences? _prefs;
  final Future<Directory> Function()? _updatesDirectory;

  Future<SharedPreferences> get _instance =>
      _prefs != null ? Future.value(_prefs) : SharedPreferences.getInstance();

  Future<Directory> _dir() async {
    final override = _updatesDirectory;
    if (override != null) return override();
    final root = await persistentRootDirectory();
    final dir = Directory(
      '${root.path}${Platform.pathSeparator}$kUpdatesSubDirectory',
    );
    if (!dir.existsSync()) await dir.create(recursive: true);
    return dir;
  }

  /// 持久目录里该资产对应的落盘文件名；与下载器共用同一命名规则。
  static String fileNameFor(UpdateAsset asset) {
    final safe = asset.name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    return 'update-$safe';
  }

  /// 下载器落盘路径：交给它在下载前调用，保证复用判定与下载写同一位置。
  Future<String> pathFor(UpdateAsset asset) async {
    final dir = await _dir();
    return '${dir.path}${Platform.pathSeparator}${fileNameFor(asset)}';
  }

  Future<List<UpdateArtifact>> _readAll() async {
    final prefs = await _instance;
    final raw = prefs.getString(kArtifactsKey);
    if (raw == null || raw.isEmpty) return const <UpdateArtifact>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const <UpdateArtifact>[];
      final result = <UpdateArtifact>[];
      for (final item in decoded) {
        if (item is! Map<String, dynamic>) continue;
        final assetName = item['assetName'];
        final version = item['version'];
        final path = item['path'];
        final savedAt = item['savedAt'];
        if (assetName is! String ||
            version is! String ||
            path is! String ||
            savedAt is! int) {
          continue;
        }
        result.add(
          UpdateArtifact(
            assetName: assetName,
            version: version,
            path: path,
            sha256: item['sha256'] as String?,
            savedAt: savedAt,
          ),
        );
      }
      return result;
    } on Object {
      // 清单损坏：视为空，允许下次下载重建；不抛给更新主流程。
      return const <UpdateArtifact>[];
    }
  }

  Future<void> _writeAll(List<UpdateArtifact> artifacts) async {
    final prefs = await _instance;
    if (artifacts.isEmpty) {
      await prefs.remove(kArtifactsKey);
      return;
    }
    final encoded = jsonEncode(
      artifacts
          .map(
            (a) => <String, Object?>{
              'assetName': a.assetName,
              'version': a.version,
              'path': a.path,
              'sha256': a.sha256,
              'savedAt': a.savedAt,
            },
          )
          .toList(),
    );
    await prefs.setString(kArtifactsKey, encoded);
  }

  @override
  Future<String?> findReusable(
    UpdateAsset asset,
    String currentVersion,
  ) async {
    final artifacts = await _readAll();
    // 同名资产可能登记过多个版本，优先用最新登记的那一批。
    final candidates = artifacts
        .where((a) => a.assetName == asset.name)
        .toList()
      ..sort((a, b) => b.savedAt.compareTo(a.savedAt));

    for (final artifact in candidates) {
      // 版本已安装（当前 ≥ 目标）→ 这个包要么已被消费、要么过时，不复用。
      if (isUpdateInstalled(currentVersion, artifact.version)) continue;
      final file = File(artifact.path);
      if (!file.existsSync()) continue;
      try {
        final bytes = await file.readAsBytes();
        if (bytes.isEmpty) continue;
        // 资产带 sha256：包的 sha 必须与之一致才复用；缺失 sha 时只认文件完好。
        final expected = asset.sha256 ?? artifact.sha256;
        if (expected != null && !verifySha256(bytes, expected)) continue;
        return artifact.path;
      } on Object {
        // 读失败视为不可复用，继续看下一个候选。
        continue;
      }
    }
    return null;
  }

  @override
  Future<void> record(
    UpdateAsset asset,
    String version,
    String path,
  ) async {
    final artifacts = await _readAll();
    // 同名资产只保留最新一条，避免清单无限增长。
    final kept = artifacts.where((a) => a.assetName != asset.name).toList();
    kept.add(
      UpdateArtifact(
        assetName: asset.name,
        version: version,
        path: path,
        sha256: asset.sha256,
        savedAt: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    await _writeAll(kept);
  }

  @override
  Future<int> cleanupInstalled(String currentVersion) async {
    final artifacts = await _readAll();
    final removed = <UpdateArtifact>[];
    final kept = <UpdateArtifact>[];
    for (final artifact in artifacts) {
      if (isUpdateInstalled(currentVersion, artifact.version)) {
        removed.add(artifact);
      } else {
        kept.add(artifact);
      }
    }
    if (removed.isEmpty) return 0;

    var deleted = 0;
    for (final artifact in removed) {
      try {
        final file = File(artifact.path);
        if (file.existsSync()) {
          await file.delete();
          deleted++;
        }
      } on Object {
        // 删不掉的文件下次启动会再试；这里不阻断其它清理。
      }
    }
    await _writeAll(kept);
    return deleted;
  }

  @override
  Future<void> discard(String path) async {
    final artifacts = await _readAll();
    final kept = artifacts.where((a) => a.path != path).toList();
    try {
      final file = File(path);
      if (file.existsSync()) await file.delete();
    } on Object {
      // 清理失败不影响清单更新。
    }
    await _writeAll(kept);
  }
}
