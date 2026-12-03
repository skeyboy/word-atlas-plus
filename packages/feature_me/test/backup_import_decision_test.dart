import 'package:test/test.dart';
import 'package:word_atlas_feature_me/src/settings/backup_import_decision.dart';
import 'package:word_atlas_storage/storage.dart';

void main() {
  group('decideBackupImport', () {
    test('非法备份一律拒绝，不弹确认', () {
      const info = BackupInspection(kind: BackupKind.invalid);
      expect(decideBackupImport(info), BackupImportDecision.reject);
    });

    test('非法备份即使带 datasetMismatch 也拒绝', () {
      const info = BackupInspection(
        kind: BackupKind.invalid,
        sourceDatasetId: 'cet4',
        datasetMismatch: true,
      );
      expect(decideBackupImport(info), BackupImportDecision.reject);
    });

    test('同库单库备份直接导入', () {
      const info = BackupInspection(
        kind: BackupKind.single,
        sourceDatasetId: 'word-atlas-open',
        cardCount: 12,
      );
      expect(decideBackupImport(info), BackupImportDecision.proceed);
    });

    test('跨库单库备份需要确认', () {
      const info = BackupInspection(
        kind: BackupKind.single,
        sourceDatasetId: 'cet4',
        cardCount: 12,
        datasetMismatch: true,
      );
      expect(
        decideBackupImport(info),
        BackupImportDecision.confirmDatasetMismatch,
      );
    });

    test('来源词库缺失（无 datasetId）时按同库处理，不打扰用户', () {
      const info = BackupInspection(kind: BackupKind.single, cardCount: 3);
      expect(decideBackupImport(info), BackupImportDecision.proceed);
    });

    test('分组备份直接导入，不弹确认', () {
      const info = BackupInspection(
        kind: BackupKind.grouped,
        datasetIds: ['cet4', 'word-atlas-open'],
      );
      expect(decideBackupImport(info), BackupImportDecision.proceed);
    });

    test('分组备份的 datasetMismatch 字段不参与判定', () {
      const info = BackupInspection(
        kind: BackupKind.grouped,
        datasetIds: ['cet4'],
        datasetMismatch: true,
      );
      expect(decideBackupImport(info), BackupImportDecision.proceed);
    });

    test('判定确定性：同输入多次调用结果一致', () {
      const info = BackupInspection(
        kind: BackupKind.single,
        sourceDatasetId: 'cet4',
        datasetMismatch: true,
      );
      expect(decideBackupImport(info), decideBackupImport(info));
    });
  });

  group('BackupInspection 派生属性', () {
    test('invalid 不是合法备份', () {
      expect(const BackupInspection(kind: BackupKind.invalid).isValid, isFalse);
    });

    test('single / grouped 都是合法备份', () {
      expect(
        const BackupInspection(kind: BackupKind.single).isValid,
        isTrue,
      );
      expect(
        const BackupInspection(kind: BackupKind.grouped).isValid,
        isTrue,
      );
    });

    test('isGrouped 只对分组为真', () {
      expect(
        const BackupInspection(kind: BackupKind.grouped).isGrouped,
        isTrue,
      );
      expect(
        const BackupInspection(kind: BackupKind.single).isGrouped,
        isFalse,
      );
    });
  });
}
