import 'package:word_atlas_storage/storage.dart';

/// 备份导入前的处置决定。
enum BackupImportDecision {
  /// 结构非法或版本不支持：直接报错，不进入导入流程。
  reject,

  /// 跨词库的单库备份：并入当前词库前需用户确认。
  confirmDatasetMismatch,

  /// 同库单库备份或分组备份：直接导入。
  proceed,
}

/// 依据只读预览结果给出导入处置。
///
/// 单库导入一律并入当前词库（`LocalProgressStore.importBackup` 会把
/// `datasetId` 对齐当前词库），因此跨词库时必须先让用户知道
/// 「来源词库 → 当前词库」的覆盖语义，避免误以为在恢复原词库。
BackupImportDecision decideBackupImport(BackupInspection info) {
  if (!info.isValid) return BackupImportDecision.reject;
  if (info.kind == BackupKind.single && info.datasetMismatch) {
    return BackupImportDecision.confirmDatasetMismatch;
  }
  return BackupImportDecision.proceed;
}
