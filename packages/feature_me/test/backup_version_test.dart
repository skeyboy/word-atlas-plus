import 'dart:convert';

import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_me/src/settings/backup_version.dart';

/// 构造单库备份原文。
String singleBackup(Object progress, {Object? settings}) =>
    jsonEncode({
      'app': 'word-atlas',
      'version': 2,
      'progress': progress,
      if (settings != null) 'settings': settings,
    });

/// 构造分组备份原文。
String groupedBackup(Map<String, Object> progresses) =>
    jsonEncode({'progresses': progresses});

void main() {
  group('backupVersionStatus', () {
    test('单库 v3 备份判 unsupportedNewer', () {
      expect(
        backupVersionStatus(singleBackup({
          'version': 3,
          'cards': <String, Object>{},
        })),
        ProgressVersionStatus.unsupportedNewer,
      );
    });

    test('单库 v2 备份判 supported', () {
      expect(
        backupVersionStatus(singleBackup({
          'version': 2,
          'cards': <String, Object>{},
        })),
        ProgressVersionStatus.supported,
      );
    });

    test('单库无 version 字段判 legacyNoVersion', () {
      expect(
        backupVersionStatus(singleBackup({'cards': <String, Object>{}})),
        ProgressVersionStatus.legacyNoVersion,
      );
    });

    test('分组中混入一份 v3 整体判 unsupportedNewer', () {
      expect(
        backupVersionStatus(groupedBackup({
          'word-atlas-open': {
            'version': 2,
            'cards': <String, Object>{},
          },
          'cet4': {
            'version': 3,
            'cards': <String, Object>{},
          },
        })),
        ProgressVersionStatus.unsupportedNewer,
      );
    });

    test('分组全部 v2 判 supported', () {
      expect(
        backupVersionStatus(groupedBackup({
          'word-atlas-open': {
            'version': 2,
            'cards': <String, Object>{},
          },
          'cet4': {
            'version': 2,
            'cards': <String, Object>{},
          },
        })),
        ProgressVersionStatus.supported,
      );
    });

    test('分组中无 version 的旧格式判 legacyNoVersion', () {
      expect(
        backupVersionStatus(groupedBackup({
          'word-atlas-open': {'cards': <String, Object>{}},
        })),
        ProgressVersionStatus.legacyNoVersion,
      );
    });

    test('非 JSON 字符串判 malformed', () {
      expect(
        backupVersionStatus('这不是 JSON'),
        ProgressVersionStatus.malformed,
      );
    });

    test('缺 progress 与 progresses 段判 malformed', () {
      expect(
        backupVersionStatus('{"app":"word-atlas"}'),
        ProgressVersionStatus.malformed,
      );
    });

    test('version 为字符串判 malformed', () {
      expect(
        backupVersionStatus(singleBackup({
          'version': '2',
          'cards': <String, Object>{},
        })),
        ProgressVersionStatus.malformed,
      );
    });

    test('progresses 为空对象判 malformed', () {
      expect(
        backupVersionStatus('{"progresses":{}}'),
        ProgressVersionStatus.malformed,
      );
    });
  });

  group('backupSchemaVersion', () {
    test('单库取 progress.version', () {
      expect(
        backupSchemaVersion(singleBackup({'version': 3})),
        3,
      );
    });

    test('分组取各份中的最大版本号', () {
      expect(
        backupSchemaVersion(groupedBackup({
          'a': {'version': 2},
          'b': {'version': 5},
        })),
        5,
      );
    });

    test('无法确定时返回 null', () {
      expect(backupSchemaVersion('{"app":"x"}'), isNull);
      expect(backupSchemaVersion('oops'), isNull);
    });
  });
}
