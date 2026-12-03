import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_storage/storage.dart';

const String _openKey = 'word-atlas:v2:word-atlas-open';
const String _privateKey = 'word-atlas:v2:word-atlas-private';

/// 更高 schema 版本写入的原文：含当前模型不认识的字段，必须原样保留。
const String _v3Raw = '{"version":3,"datasetId":"word-atlas-open",'
    '"cards":{"apple":{"due":1000,"seen":3}},"futureField":{"a":[1,2,3]}}';

/// 结构畸形（version 为字符串）的原文。
const String _malformedRaw = '{"version":"3","datasetId":"word-atlas-open",'
    '"cards":{"apple":{"due":1000,"seen":3}}}';

/// 可读的 v2 原文。
const String _openV2Raw = '{"version":2,"datasetId":"word-atlas-open",'
    '"cards":{"apple":{"due":1000,"seen":7}}}';
const String _privateV2Raw = '{"version":2,"datasetId":"word-atlas-private",'
    '"cards":{"banana":{"due":2000,"seen":1}}}';

Future<LocalProgressStore> _storeWith(Map<String, Object> values) async {
  SharedPreferences.setMockInitialValues(values);
  final store = LocalProgressStore();
  await store.initialize();
  return store;
}

Future<Map<String, Object?>> _snapshot() async {
  final prefs = await SharedPreferences.getInstance();
  return <String, Object?>{for (final key in prefs.getKeys()) key: prefs.get(key)};
}

Map<String, dynamic> _root(String backup) =>
    jsonDecode(backup) as Map<String, dynamic>;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('正常状态：canExportBackup 为 true，快照含真实进度且可回读', () async {
    final store = await _storeWith(<String, Object>{_openKey: _openV2Raw});

    expect(store.progressReadOnlyReason, ProgressReadOnlyReason.none);
    expect(store.canExportBackup, isTrue);
    final snapshot = store.exportBackupSnapshot();
    expect(snapshot, isNotNull);

    final progress = (_root(snapshot!)['progress'] as Map<String, dynamic>);
    expect(progress['version'], 2);
    expect(progress['datasetId'], 'word-atlas-open');
    expect(
      ((progress['cards'] as Map<String, dynamic>)['apple']
          as Map<String, dynamic>)['seen'],
      7,
    );

    final restored = LocalProgressStore();
    await restored.initialize();
    expect(restored.importBackup(snapshot), isTrue);
    expect(restored.progress.cards['apple']!.seen, 7);
  });

  test('newerVersion 只读：canExportBackup 为 false 且快照为 null，磁盘零改动', () async {
    final store = await _storeWith(<String, Object>{_openKey: _v3Raw});
    final before = await _snapshot();

    expect(store.progressReadOnlyReason, ProgressReadOnlyReason.newerVersion);
    expect(store.canExportBackup, isFalse);
    expect(store.exportBackupSnapshot(), isNull);

    expect(await _snapshot(), before);
    expect((await SharedPreferences.getInstance()).getString(_openKey), _v3Raw);
  });

  test('malformed 只读：快照为 null，内存进度不被当成可导出内容', () async {
    final store = await _storeWith(<String, Object>{_openKey: _malformedRaw});
    final before = await _snapshot();

    expect(store.progressReadOnlyReason, ProgressReadOnlyReason.malformed);
    expect(store.canExportBackup, isFalse);
    final snapshot = store.exportBackupSnapshot();
    expect(snapshot, isNull);
    // 原文里的 futureField / 畸形 version 绝不能出现在任何导出快照里。
    expect(snapshot, isNot(contains('futureField')));

    expect(await _snapshot(), before);
  });

  test('只读快照不把 v3 原文强行塞进 progress 段伪装成可导入备份', () async {
    final store = await _storeWith(<String, Object>{_openKey: _v3Raw});
    final snapshot = store.exportBackupSnapshot();

    expect(snapshot, isNull,
        reason: '只读时不能产出任何声称可导入的 progress 备份');
    expect(await _snapshot(), <String, Object?>{_openKey: _v3Raw});
  });

  test('用户确认覆盖后恢复导出能力（仍不改动磁盘原文）', () async {
    final store = await _storeWith(<String, Object>{_openKey: _v3Raw});
    expect(store.canExportBackup, isFalse);

    await store.discardReadOnlyProgress();

    expect(store.progressReadOnlyReason, ProgressReadOnlyReason.none);
    expect(store.canExportBackup, isTrue);
    expect(store.exportBackupSnapshot(), isNotNull);
    expect((await SharedPreferences.getInstance()).getString(_openKey), _v3Raw);
  });

  test('只读不影响分组导出：可读词库正常导出，v3 词库被跳过', () async {
    final store = await _storeWith(<String, Object>{
      _openKey: _v3Raw,
      _privateKey: _privateV2Raw,
    });
    final before = await _snapshot();

    expect(store.canExportBackup, isFalse);
    final root = _root(store.exportAllBackups());
    final progresses = root['progresses'] as Map<String, dynamic>;

    expect(progresses.keys, <String>['word-atlas-private']);
    expect(root['skippedDatasetIds'], <String>['word-atlas-open']);
    expect(store.lastExportSkippedDatasetIds, <String>['word-atlas-open']);
    expect(await _snapshot(), before);
  });
}
