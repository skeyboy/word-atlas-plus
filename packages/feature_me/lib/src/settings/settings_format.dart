/// 设置相关的纯逻辑（无 Flutter 依赖，供 UI 与测试共用）。

/// CEFR 等级标签（`AppSettings.startLevel` 序号 0–5 映射）。
const List<String> cefrLabels = <String>['A1', 'A2', 'B1', 'B2', 'C1', 'C2'];

/// 学习起点序号 → 显示标签；越界时钳制到 0–5。
String cefrLabel(int level) {
  final i = level.clamp(0, cefrLabels.length - 1);
  return cefrLabels[i];
}

/// 备份导出文件名：`word-atlas-backup-YYYYMMDD-HHmmss.json`。
String backupFileName(DateTime now) =>
    'word-atlas-backup-'
    '${now.year.toString().padLeft(4, '0')}'
    '${now.month.toString().padLeft(2, '0')}'
    '${now.day.toString().padLeft(2, '0')}-'
    '${now.hour.toString().padLeft(2, '0')}'
    '${now.minute.toString().padLeft(2, '0')}'
    '${now.second.toString().padLeft(2, '0')}.json';

/// 备份体积上限：30 MiB。
const int backupMaxBytes = 30 * 1024 * 1024;

/// UTF-8 字节数超过上限时拒绝导入。
bool isBackupTooLarge(int byteLength) => byteLength > backupMaxBytes;
