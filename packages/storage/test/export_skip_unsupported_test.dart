import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:test/test.dart';
import 'package:word_atlas_storage/storage.dart';

const String _openKey = 'word-atlas:v2:word-atlas-open';
const String _privateKey = 'word-atlas:v2:word-atlas-private';

const String _openV2Raw = '{"version":2,"datasetId":"word-atlas-open",'
    '"cards":{"apple":{"due":1000,"seen":3}},"bookmarks":["apple"]}';
const String _privateV2Raw = '{"version":2,"datasetId":"word-atlas-private",'
    '"cards":{"banana":{"due":2000,"seen":1}}}';
const String _privateV3Raw = '{"version":3,"datasetId":"word-atlas-private",'
    '"cards":{"banana":{"due":2000,"seen":1}},"futureField":{"a":[1,2,3]}}';
const String _privateMalformedRaw = '{"version":"3","datasetId":"word-atlas-private",'
    '"cards":{"banana":{"due":2000,"seen":1}}}';
const String _privateLegacyRaw = '{"datasetId":"word-atlas-private",'
    '"cards":{"banana":{"due":2000,"seen":7}}}';
const String _privateInvalidJsonRaw = '{not json';

Future<LocalProgressStore> _storeWith({
  required String open,
  String? private,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    _openKey: open,
    if (private != null) _privateKey: private,
  });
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

  test('v2 正常键仍导出，session 置 null 且磁盘原文与全量快照不变', () async {
    final store = await _storeWith(open: _openV2Raw, private: _privateV2Raw);
    final before = await _snapshot();

    final root = _root(store.exportAllBackups());
    final progresses = root['progresses'] as Map<String, dynamic>;

    expect(progresses.keys, containsAll(<String>[
      'word-atlas-open',
      'word-atlas-private',
    ]));
    for (final value in progresses.values) {
      expect((value as Map<String, dynamic>)['session'], isNull);
    }
    expect(root['skippedDatasetIds'], isEmpty);
    expect(root['skippedReasons'], isEmpty);
    expect(store.lastExportSkippedDatasetIds, isEmpty);
    expect(store.lastExportSkippedReasons, isEmpty);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(_openKey), _openV2Raw);
    expect(prefs.getString(_privateKey), _privateV2Raw);
    expect(await _snapshot(), before);
  });

  test('v3 键被跳过：不在 progresses、元信息与访问器可查、磁盘原文不变', () async {
    final store = await _storeWith(open: _openV2Raw, private: _privateV3Raw);
    final before = await _snapshot();

    final root = _root(store.exportAllBackups());
    final progresses = root['progresses'] as Map<String, dynamic>;

    expect(progresses.keys, <String>['word-atlas-open']);
    expect(progresses.containsKey('word-atlas-private'), isFalse);
    expect(root['skippedDatasetIds'], <String>['word-atlas-private']);
    expect(root['skippedReasons'], <String, String>{
      'word-atlas-private': 'unsupportedNewer',
    });
    expect(store.lastExportSkippedDatasetIds, <String>['word-atlas-private']);
    expect(
      store.lastExportSkippedReasons['word-atlas-private'],
      'unsupportedNewer',
    );

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(_privateKey), _privateV3Raw);
    expect(prefs.getString(_openKey), _openV2Raw);
    expect(await _snapshot(), before);
  });

  test('畸形版本键（version 非 int）被跳过且原因记为 malformed', () async {
    final store = await _storeWith(
      open: _openV2Raw,
      private: _privateMalformedRaw,
    );
    final before = await _snapshot();

    final root = _root(store.exportAllBackups());

    expect((root['progresses'] as Map<String, dynamic>).keys,
        <String>['word-atlas-open']);
    expect(store.lastExportSkippedDatasetIds, <String>['word-atlas-private']);
    expect(store.lastExportSkippedReasons['word-atlas-private'], 'malformed');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(_privateKey), _privateMalformedRaw);
    expect(await _snapshot(), before);
  });

  test('非法 JSON 原文被跳过且不抛异常', () async {
    final store = await _storeWith(
      open: _openV2Raw,
      private: _privateInvalidJsonRaw,
    );

    final root = _root(store.exportAllBackups());

    expect((root['progresses'] as Map<String, dynamic>).keys,
        <String>['word-atlas-open']);
    expect(store.lastExportSkippedDatasetIds, <String>['word-atlas-private']);
    expect(store.lastExportSkippedReasons['word-atlas-private'], 'malformed');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(_privateKey), _privateInvalidJsonRaw);
  });

  test('缺失 version 的旧格式仍导出且 session 置 null', () async {
    final store = await _storeWith(open: _openV2Raw, private: _privateLegacyRaw);

    final root = _root(store.exportAllBackups());
    final progresses = root['progresses'] as Map<String, dynamic>;
    final legacy = progresses['word-atlas-private'] as Map<String, dynamic>;

    expect(progresses.keys, containsAll(<String>[
      'word-atlas-open',
      'word-atlas-private',
    ]));
    expect(legacy.containsKey('version'), isFalse);
    expect(legacy['session'], isNull);
    expect(
      ((legacy['cards'] as Map<String, dynamic>)['banana']
          as Map<String, dynamic>)['seen'],
      7,
    );
    expect(store.lastExportSkippedDatasetIds, isEmpty);
  });

  test('分组导出结果可被本 store 的 importBackup 成功读回', () async {
    final store = await _storeWith(open: _openV2Raw, private: _privateV3Raw);
    final backup = store.exportAllBackups();
    expect(_root(backup)['skippedDatasetIds'], <String>['word-atlas-private']);

    final restored = LocalProgressStore();
    await restored.initialize();

    expect(restored.inspectBackup(backup).kind, BackupKind.grouped);
    expect(restored.importBackup(backup), isTrue);
    expect(restored.importedDatasetCount(), 1);
    expect(restored.progress.datasetId, 'word-atlas-open');
    expect(restored.progress.cards.keys, <String>['apple']);
  });

  test('若把 v3 原文塞回 progresses，导入端会整包拒绝（说明跳过的必要性）', () async {
    final store = await _storeWith(open: _openV2Raw, private: _privateV3Raw);
    final root = _root(store.exportAllBackups());
    (root['progresses'] as Map<String, dynamic>)['word-atlas-private'] =
        jsonDecode(_privateV3Raw);

    final restored = LocalProgressStore();
    await restored.initialize();

    expect(restored.importBackup(jsonEncode(root)), isFalse);
    expect(restored.importedDatasetCount(), 0);
  });
}
