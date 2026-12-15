import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// 跨卸载持久化的隐藏目录名。
///
/// 以 `.` 开头：Unix（macOS/Linux）天然隐藏；Windows 上作为约定隐藏目录
/// （资源管理器默认不显示点开头项需用户自行设置，但不影响读写与跨卸载保留）。
const String kPersistentDirectoryName = '.word-atlas';

/// 是否桌面平台：桌面写用户根目录（home），移动端写应用 Documents（沙盒内）。
bool get _isDesktop =>
    Platform.isMacOS || Platform.isWindows || Platform.isLinux;

/// 读用户根目录（home）。
///
/// macOS/Linux 用 `$HOME`，Windows 用 `%USERPROFILE%`；两者都不依赖
/// path_provider 插件，因此在无插件的 widget 测试里不会挂起。
/// 返回 null 表示环境未给出 home（兜底由调用方走 Documents）。
String? _homeDirectoryPath() {
  if (Platform.isWindows) return Platform.environment['USERPROFILE'];
  if (Platform.isMacOS || Platform.isLinux) return Platform.environment['HOME'];
  return null;
}

/// 影子备份端口：把「全部词库进度 + 设置」的分组快照写到跨卸载持久位置。
///
/// 序列化与恢复由 LocalProgressStore 复用 exportAllBackups/importAndSave。
/// 实现必须对 IO 失败做防御处理（读失败返回 null、写失败吞掉），
/// 保证无插件的测试环境与存储受限设备不影响主流程。
abstract interface class RecoverySnapshotStore {
  /// 读取快照原文；不存在、损坏或 IO 失败返回 null。
  Future<String?> readSnapshot();

  /// 原子写入快照原文；失败不得抛出。
  Future<void> writeSnapshot(String json);
}

/// 持久根目录：桌面上 `<home>/.word-atlas`，移动端 `<Documents>/.word-atlas`。
///
/// 桌面端（macOS 已关闭 App Sandbox，见两个 *.entitlements）可直接写用户
/// 根目录，app 删除后目录仍存在 → 真正跨卸载恢复；移动端 Documents 在沙盒
/// 内，卸载会被系统清除 → 仅作同版本内的数据损坏兜底
/// （见 docs/recovery-snapshot.md）。
///
/// 权限与流程：
/// 1. 桌面优先取 home 环境变量，不调用 path_provider，无插件也不挂起；
/// 2. home 缺失时回退到 [getApplicationDocumentsDirectory]（桌面即用户
///    文档目录、移动端即沙盒 Documents），保证任何平台都能拿到可写根；
/// 3. 目录 `create(recursive: true)` 失败由上层 try/catch 吞掉，降级为
///    无快照，绝不阻断进度主流程。
///
/// [baseDirectory] 显式指定根目录，最高优先级，供测试/特殊宿主注入。
Future<Directory> persistentRootDirectory({
  Future<Directory> Function()? documentsDirectory,
  Directory? baseDirectory,
}) async {
  late final Directory base;
  if (baseDirectory != null) {
    base = baseDirectory;
  } else if (_isDesktop) {
    final home = _homeDirectoryPath();
    base = (home == null || home.isEmpty)
        ? await getApplicationDocumentsDirectory()
        : Directory(home);
  } else {
    base = await (documentsDirectory ?? getApplicationDocumentsDirectory)();
  }
  final dir = Directory(
    '${base.path}${Platform.pathSeparator}$kPersistentDirectoryName',
  );
  if (!dir.existsSync()) {
    await dir.create(recursive: true);
  }
  return dir;
}

/// 基于用户根目录的快照实现。
///
/// 快照文件名固定为 `progress-backup.json`，写入走 `*.tmp` + rename 原子替换，
/// 避免写一半被中断产生半截 JSON。所有 IO 异常一律吞掉：
/// - 读失败 → null（视为无快照，不恢复）；
/// - 写失败 → 静默（进度主流程已落盘，影子备份失败不能回滚）。
class DocumentsRecoverySnapshotStore implements RecoverySnapshotStore {
  const DocumentsRecoverySnapshotStore({
    Future<Directory> Function()? documentsDirectory,
    Directory? baseDirectory,
    String fileName = 'progress-backup.json',
  })  : _documentsDirectory = documentsDirectory,
        _baseDirectory = baseDirectory,
        _fileName = fileName;

  final Future<Directory> Function()? _documentsDirectory;
  final Directory? _baseDirectory;
  final String _fileName;

  Future<File> _snapshotFile() async {
    final root = await persistentRootDirectory(
      documentsDirectory: _documentsDirectory,
      baseDirectory: _baseDirectory,
    );
    return File('${root.path}${Platform.pathSeparator}$_fileName');
  }

  @override
  Future<String?> readSnapshot() async {
    try {
      final file = await _snapshotFile();
      if (!file.existsSync()) return null;
      return await file.readAsString();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> writeSnapshot(String json) {
    // 多个 store 实例 / 连续写入会并发命中同一快照文件；按目标路径串行化，
    // 并用唯一临时名，避免 tmp 互相删除/改名导致最终文件丢失。
    return () async {
      try {
        final file = await _snapshotFile();
        final previous = _writes[file.path] ?? Future<void>.value();
        final current = previous.then((_) => _writeAtomic(file, json));
        _writes[file.path] = current.catchError((_) {});
        await current;
      } catch (_) {
        // 影子备份失败不影响进度主流程。
      }
    }();
  }

  static final Map<String, Future<void>> _writes = <String, Future<void>>{};

  Future<void> _writeAtomic(File file, String json) async {
    final tmp = File('${file.path}.tmp-${_counter++}');
    try {
      await tmp.writeAsString(json);
      // 原子替换：Windows 上 rename 到已存在文件会失败，先删目标。
      if (file.existsSync()) await file.delete();
      await tmp.rename(file.path);
    } finally {
      if (tmp.existsSync()) {
        try {
          await tmp.delete();
        } catch (_) {}
      }
    }
  }

  static int _counter = 0;
}
