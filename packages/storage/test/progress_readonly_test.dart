import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_storage/storage.dart';

const String _openKey = 'word-atlas:v2:word-atlas-open';
const String _privateKey = 'word-atlas:v2:word-atlas-private';
const String _settingsKey = 'word-atlas:settings';

/// 由更高 schema 版本（v3）写入的进度原文，含当前模型不认识的字段。
const String _v3Raw = '{"version":3,"datasetId":"word-atlas-open",'
    '"cards":{"apple":{"due":1000,"seen":3}},"futureField":{"a":[1,2,3]}}';

/// 可正常读取的 v2 进度原文（private 词库）。
const String _privateV2Raw = '{"version":2,"datasetId":"word-atlas-private",'
    '"cards":{"banana":{"due":2000,"seen":1}}}';

String _singleBackup() => jsonEncode(<String, dynamic>{
      'app': 'word-atlas',
      'version': 2,
      'exported': '2026-12-03T00:00:00.000Z',
      'progress': <String, dynamic>{
        'version': 2,
        'datasetId': 'word-atlas-open',
        'cards': <String, dynamic>{
          'cherry': <String, dynamic>{'due': 3000, 'seen': 2},
        },
      },
      'settings': <String, dynamic>{'dailyNew': 20},
    });

Future<String?> _disk(String key) async {
  final prefs = await SharedPreferences.getInstance();
  return prefs.getString(key);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('version: 3 的进度判为 newerVersion 且内存为空进度', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{_openKey: _v3Raw});
    final store = LocalProgressStore();
    await store.initialize();

    expect(store.progressReadOnlyReason, ProgressReadOnlyReason.newerVersion);
    expect(store.progress.cards, isEmpty);
    expect(store.progress.datasetId, 'word-atlas-open');
  });

  test('只读下 saveProgress 不写盘且重启后原文逐字节不变', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{_openKey: _v3Raw});
    final store = LocalProgressStore();
    await store.initialize();

    await store.saveProgress(
      const Progress(
        datasetId: 'word-atlas-open',
        cards: <String, CardState>{'apple': CardState(due: 9, seen: 9)},
      ),
    );

    expect(await _disk(_openKey), _v3Raw);
    expect(store.progress.cards, isEmpty);

    final reopened = LocalProgressStore();
    await reopened.initialize();
    expect(await _disk(_openKey), _v3Raw);
    expect(reopened.progressReadOnlyReason, ProgressReadOnlyReason.newerVersion);
  });

  test('只读下 saveSettings 不写盘也不改内存设置', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{_openKey: _v3Raw});
    final store = LocalProgressStore();
    await store.initialize();

    await store.saveSettings(const AppSettings(dailyNew: 33, accent: 'us'));

    expect(await _disk(_settingsKey), isNull);
    expect(store.settings.dailyNew, 10);
    expect(store.settings.accent, 'uk');
  });

  test('只读下 clear 不删除进度键', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{_openKey: _v3Raw});
    final store = LocalProgressStore();
    await store.initialize();

    await store.clear();

    expect(await _disk(_openKey), _v3Raw);
    expect(store.progressReadOnlyReason, ProgressReadOnlyReason.newerVersion);
  });

  test('只读下 importBackup 返回 false 且磁盘零改动', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{_openKey: _v3Raw});
    final store = LocalProgressStore();
    await store.initialize();

    final ok = store.importBackup(_singleBackup());

    expect(ok, isFalse);
    expect(await _disk(_openKey), _v3Raw);
    expect(store.importedDatasetCount(), 0);
    expect(store.progress.cards, isEmpty);
  });

  test('discardReadOnlyProgress 后 saveProgress 正常覆盖为 v2 内容', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{_openKey: _v3Raw});
    final store = LocalProgressStore();
    await store.initialize();

    await store.discardReadOnlyProgress();
    expect(store.progressReadOnlyReason, ProgressReadOnlyReason.none);

    await store.saveProgress(
      const Progress(
        datasetId: 'word-atlas-open',
        cards: <String, CardState>{'apple': CardState(due: 4321, seen: 6)},
      ),
    );

    final saved = Map<String, dynamic>.from(
      jsonDecode((await _disk(_openKey))!) as Map<String, dynamic>,
    );
    expect(saved['version'], 2);
    expect((saved['cards'] as Map<String, dynamic>).keys, ['apple']);
  });

  test('只读下 switchDataset 不回写原词库键', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{_openKey: _v3Raw});
    final store = LocalProgressStore();
    await store.initialize();

    await store.switchDataset('word-atlas-private');

    expect(await _disk(_openKey), _v3Raw);
    expect(store.progress.datasetId, 'word-atlas-private');
  });

  test('switchDataset 到可读词库后只读原因回落 none 并可正常读写', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      _openKey: _v3Raw,
      _privateKey: _privateV2Raw,
    });
    final store = LocalProgressStore();
    await store.initialize();

    await store.switchDataset('word-atlas-private');

    expect(store.progressReadOnlyReason, ProgressReadOnlyReason.none);
    expect(store.progress.cards.keys, ['banana']);

    await store.saveProgress(
      const Progress(
        datasetId: 'word-atlas-private',
        cards: <String, CardState>{'banana': CardState(due: 7777, seen: 4)},
      ),
    );
    expect(await _disk(_privateKey), contains('7777'));
    // 原 open 键仍保持 v3 原文未被触碰。
    expect(await _disk(_openKey), _v3Raw);
  });

  test('version 为字符串判为 malformed 且内存为空进度', () async {
    const malformed = '{"version":"3","datasetId":"word-atlas-open",'
        '"cards":{"apple":{"due":1000,"seen":3}}}';
    SharedPreferences.setMockInitialValues(<String, Object>{_openKey: malformed});
    final store = LocalProgressStore();
    await store.initialize();

    expect(store.progressReadOnlyReason, ProgressReadOnlyReason.malformed);
    expect(store.progress.cards, isEmpty);
    expect(progressVersionStatus(jsonDecode(malformed)),
        ProgressVersionStatus.malformed);
  });

  test('正常 version: 2 数据判为 none 且进度正确载入', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      _openKey: '{"version":2,"datasetId":"word-atlas-open",'
          '"cards":{"apple":{"due":1000,"seen":3}},"bookmarks":["apple"]}',
    });
    final store = LocalProgressStore();
    await store.initialize();

    expect(store.progressReadOnlyReason, ProgressReadOnlyReason.none);
    expect(store.progress.cards.keys, ['apple']);
    expect(store.progress.cards['apple']!.seen, 3);
    expect(store.progress.bookmarks, ['apple']);
  });

  test('无 version 的旧格式判为 none 且仍可读取（兼容不回归）', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      _openKey: '{"datasetId":"word-atlas-open",'
          '"cards":{"apple":{"due":1000,"seen":5}}}',
    });
    final store = LocalProgressStore();
    await store.initialize();

    expect(store.progressReadOnlyReason, ProgressReadOnlyReason.none);
    expect(store.progress.cards.keys, ['apple']);
    expect(store.progress.cards['apple']!.seen, 5);
  });

  test('只读能力可通过 ProgressStore 类型探测到', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{_openKey: _v3Raw});
    final LocalProgressStore local = LocalProgressStore();
    await local.initialize();
    final ProgressStore store = local;

    expect(store is ProgressReadOnlyGuard, isTrue);
    expect(
      (store as ProgressReadOnlyGuard).progressReadOnlyReason,
      ProgressReadOnlyReason.newerVersion,
    );
  });
}
