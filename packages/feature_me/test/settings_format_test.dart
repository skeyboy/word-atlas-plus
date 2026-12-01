import 'dart:convert';

import 'package:test/test.dart';
import 'package:word_atlas_feature_me/src/settings/settings_format.dart';

void main() {
  group('cefrLabel', () {
    test('0–5 依次映射 A1..C2', () {
      expect(
        [for (var i = 0; i <= 5; i++) cefrLabel(i)],
        ['A1', 'A2', 'B1', 'B2', 'C1', 'C2'],
      );
    });

    test('越界钳制到合法档位', () {
      expect(cefrLabel(-3), 'A1');
      expect(cefrLabel(9), 'C2');
    });
  });

  group('backupFileName', () {
    test('格式为 word-atlas-backup-YYYYMMDD-HHmmss.json', () {
      expect(
        backupFileName(DateTime(2026, 12, 1, 9, 7, 3)),
        'word-atlas-backup-20261201-090703.json',
      );
      expect(
        backupFileName(DateTime(2026, 1, 2, 13, 45, 30)),
        'word-atlas-backup-20260102-134530.json',
      );
    });
  });

  group('isBackupTooLarge', () {
    test('30 MiB 以内允许，超过拒绝', () {
      expect(isBackupTooLarge(0), isFalse);
      expect(isBackupTooLarge(backupMaxBytes), isFalse);
      expect(isBackupTooLarge(backupMaxBytes + 1), isTrue);
    });

    test('30 MiB = 31457280 字节', () {
      expect(backupMaxBytes, 30 * 1024 * 1024);
    });

    test('真实 UTF-8 中文备份体积按字节而非字符计', () {
      final content = jsonEncode({
        'progress': {'cards': {'词': const {'due': 0, 'seen': 1}}},
      });
      // 中文 3 字节：字节数一定不小于字符数。
      expect(utf8.encode(content).length, greaterThanOrEqualTo(content.length));
      expect(isBackupTooLarge(utf8.encode(content).length), isFalse);
    });
  });
}
