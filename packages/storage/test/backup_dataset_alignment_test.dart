import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_storage/src/local_progress_store.dart';

const String _openKey = 'word-atlas:v2:word-atlas-open';
const String _privateKey = 'word-atlas:v2:word-atlas-private';

/// 来自 cet4（即 private 词库）备份来源的单库进度。
Progress _cet4Progress() => const Progress(
      datasetId: 'word-atlas-private',
      cards: <String, CardState>{
        'cet4word': CardState(due: 3000, seen: 4),
      },
      drills: <String, DrillRecord>{
        'cet4word:d1': DrillRecord(n: 2, c: 1, last: 1700000000000),
      },
    );

Progress _openProgress() => const Progress(
      datasetId: 'word-atlas-open',
      cards: <String, CardState>{
        'apple': CardState(due: 1000, seen: 3),
      },
    );

Map<String, Object?> _snapshot(SharedPreferences prefs) =>
    <String, Object?>{for (final key in prefs.getKeys()) key: prefs.get(key)};

/// 单库备份字符串。
String _singleBackup(Progress progress, {AppSettings? settings}) =>
    jsonEncode(<String, dynamic>{
      'app': 'word-atlas',
      'version': 2,
      'progress': progress.toJson(),
      if (settings != null) 'settings': settings.toJson(),
    });

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('单库导入并入当前词库', () {
    test('BA-01: 无 settings 的跨库备份导入后 datasetId 对齐当前词库且落盘到当前键',
        () async {
      final store = LocalProgressStore();
      await store.initialize();
      await store.saveProgress(_openProgress());

      // 备份来自 private 词库，且不带 settings 段。
      expect(store.importBackup(_singleBackup(_cet4Progress())), isTrue);
      expect(store.progress.datasetId, 'word-atlas-open');
      expect(store.progress.cards.keys, ['cet4word']);

      await store.saveProgress(store.progress);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(_openKey), contains('cet4word'),
          reason: '导入的进度应落在当前词库键上');
      expect(prefs.getString(_privateKey), isNull,
          reason: '备份来源词库的键不应被触碰');
    });

    test('BA-02: 无 settings 的同库备份导入后落盘到当前词库键', () async {
      final store = LocalProgressStore();
      await store.initialize();
      await store.saveProgress(_openProgress());

      expect(store.importBackup(_singleBackup(_openProgress())), isTrue);
      expect(store.progress.datasetId, 'word-atlas-open');

      await store.saveProgress(store.progress);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(_openKey), contains('apple'));
    });

    test('BA-03: 带 settings 的跨库备份导入后词库选择保持不变且与进度一致',
        () async {
      final store = LocalProgressStore();
      await store.initialize();
      await store.saveProgress(_openProgress());

      final backupSettings = const AppSettings(
        accent: Accent.us,
        dailyNew: 20,
        dataset: datasetPrivate,
      );
      expect(
        store.importBackup(
          _singleBackup(_cet4Progress(), settings: backupSettings),
        ),
        isTrue,
      );
      // settings 除 dataset 外采纳备份值，dataset 保留当前选择。
      expect(store.settings.accent, Accent.us);
      expect(store.settings.dailyNew, 20);
      expect(store.settings.dataset, datasetOpen);
      // 进度 datasetId 与 progressDatasetId(settings.dataset) 一致。
      expect(store.progress.datasetId,
          progressDatasetId(store.settings.dataset));
      expect(store.progress.datasetId, 'word-atlas-open');
      expect(store.progress.cards.keys, ['cet4word']);
    });

    test('BA-04: 带 settings 的同库备份导入后卡片与 drills 正常生效', () async {
      final store = LocalProgressStore();
      await store.initialize();
      await store.saveProgress(_openProgress());

      final backupSettings = const AppSettings(
        accent: Accent.us,
        autoplay: false,
        dataset: datasetOpen,
      );
      expect(
        store.importBackup(
          _singleBackup(_cet4Progress(), settings: backupSettings),
        ),
        isTrue,
      );
      expect(store.progress.cards.keys, ['cet4word']);
      expect(store.progress.drills.keys, ['cet4word:d1']);
      expect(store.settings.accent, Accent.us);
      expect(store.settings.autoplay, isFalse);
      expect(store.settings.dataset, datasetOpen);
    });
  });

  group('inspectBackup', () {
    test('BA-05: 单库备份判定为 single 且字段正确', () async {
      final store = LocalProgressStore();
      await store.initialize();
      await store.saveProgress(_openProgress());

      final result = store.inspectBackup(_singleBackup(_cet4Progress()));
      expect(result.kind, BackupKind.single);
      expect(result.isValid, isTrue);
      expect(result.isGrouped, isFalse);
      expect(result.sourceDatasetId, 'word-atlas-private');
      expect(result.cardCount, 1);
      expect(result.datasetMismatch, isTrue, reason: '备份来源 != 当前词库');
    });

    test('BA-06: 同库单库备份 datasetMismatch 为 false；缺 datasetId 时为 null',
        () async {
      final store = LocalProgressStore();
      await store.initialize();
      await store.saveProgress(_openProgress());

      final same = store.inspectBackup(_singleBackup(_openProgress()));
      expect(same.kind, BackupKind.single);
      expect(same.sourceDatasetId, 'word-atlas-open');
      expect(same.datasetMismatch, isFalse);

      // 缺 datasetId 字段：sourceDatasetId 为 null，不算 mismatch。
      final root =
          jsonDecode(_singleBackup(_cet4Progress())) as Map<String, dynamic>;
      (root['progress'] as Map<String, dynamic>).remove('datasetId');
      final missing = store.inspectBackup(jsonEncode(root));
      expect(missing.kind, BackupKind.single);
      expect(missing.sourceDatasetId, isNull);
      expect(missing.datasetMismatch, isFalse);
    });

    test('BA-07: cardCount 统计 cards 条目数，缺失为 0', () async {
      final store = LocalProgressStore();
      await store.initialize();

      final multi = _cet4Progress().copyWith(
        cards: {
          'a': const CardState(due: 1, seen: 1),
          'b': const CardState(due: 2, seen: 2),
          'c': const CardState(due: 3, seen: 3),
        },
      );
      expect(store.inspectBackup(_singleBackup(multi)).cardCount, 3);

      final root =
          jsonDecode(_singleBackup(_cet4Progress())) as Map<String, dynamic>;
      (root['progress'] as Map<String, dynamic>).remove('cards');
      expect(store.inspectBackup(jsonEncode(root)).cardCount, 0);
    });

    test('BA-08: 分组备份判定为 grouped 且 datasetIds 按序排列', () async {
      final store = LocalProgressStore();
      await store.initialize();

      final result = store.inspectBackup(jsonEncode(<String, dynamic>{
        'app': 'word-atlas',
        'version': 2,
        'progresses': <String, dynamic>{
          'word-atlas-private': _cet4Progress().toJson(),
          'word-atlas-open': _openProgress().toJson(),
        },
      }));
      expect(result.kind, BackupKind.grouped);
      expect(result.isValid, isTrue);
      expect(result.isGrouped, isTrue);
      expect(result.datasetIds, <String>[
        'word-atlas-open',
        'word-atlas-private',
      ]);
      expect(result.sourceDatasetId, isNull);
      expect(result.datasetMismatch, isFalse);
    });

    test('BA-09: 非法 JSON / app 不匹配 / version:3 / progress.version:1 / 空分组 均为 invalid',
        () async {
      final store = LocalProgressStore();
      await store.initialize();

      BackupInspection expectInvalid(String label, String json) {
        final r = store.inspectBackup(json);
        expect(r.kind, BackupKind.invalid, reason: label);
        expect(r.isValid, isFalse, reason: label);
        expect(r.isGrouped, isFalse, reason: label);
        expect(r.sourceDatasetId, isNull, reason: label);
        expect(r.datasetIds, isEmpty, reason: label);
        expect(r.datasetMismatch, isFalse, reason: label);
        return r;
      }

      expectInvalid('非法 JSON', 'not-json');
      expectInvalid('app 不匹配', _singleBackup(_openProgress())
          .replaceFirst('"word-atlas"', '"other-app"'));
      expectInvalid('外层 version=3',
          '{"app":"word-atlas","version":3,"progress":{"version":2}}');
      expectInvalid('progress.version=1',
          '{"app":"word-atlas","version":2,"progress":{"version":1}}');
      expectInvalid('空分组', '{"app":"word-atlas","version":2,"progresses":{}}');
    });

    test('BA-10: inspectBackup 只读——内存与磁盘零改动', () async {
      final store = LocalProgressStore();
      await store.initialize();
      expect(await store.importAndSave(_singleBackup(_openProgress())), isTrue);

      final prefs = await SharedPreferences.getInstance();
      final prefsBefore = _snapshot(prefs);
      final progressBefore = store.progress;
      final settingsBefore = store.settings;
      final countBefore = store.importedDatasetCount();

      // 检查合法与非法备份都不产生副作用。
      store.inspectBackup(_singleBackup(_cet4Progress()));
      store.inspectBackup('not-json');

      expect(store.progress, same(progressBefore));
      expect(store.settings, same(settingsBefore));
      expect(store.importedDatasetCount(), countBefore);
      expect(_snapshot(prefs), prefsBefore);
    });
  });

  group('回归', () {
    test('BA-11: 分组导入仍写回各自键且不改当前词库选择', () async {
      final store = LocalProgressStore();
      await store.initialize();
      await store.saveProgress(_openProgress());

      final backup = jsonEncode(<String, dynamic>{
        'app': 'word-atlas',
        'version': 2,
        'progresses': <String, dynamic>{
          'word-atlas-open': _openProgress().toJson(),
          'word-atlas-private': _cet4Progress().toJson(),
        },
        'settings': const AppSettings(dataset: datasetOpen).toJson(),
      });
      expect(await store.importAndSave(backup), isTrue);
      expect(store.importedDatasetCount(), 2);
      expect(store.progress.datasetId, 'word-atlas-open');
      expect(store.progress.cards.keys, ['apple']);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(_openKey), contains('apple'));
      expect(prefs.getString(_privateKey), contains('cet4word'));
    });

    test('BA-12: 拒绝路径零改动——内存、计数与磁盘全不变', () async {
      final store = LocalProgressStore();
      await store.initialize();
      await store.saveProgress(_openProgress());

      final prefs = await SharedPreferences.getInstance();
      final prefsBefore = _snapshot(prefs);
      final progressBefore = store.progress;
      final settingsBefore = store.settings;
      final countBefore = store.importedDatasetCount();

      for (final bad in <String>[
        'not-json',
        '{"app":"other","version":2,"progress":{}}',
        '{"app":"word-atlas","version":3,"progress":{"version":2}}',
        '{"app":"word-atlas","version":2,"progress":{"version":1}}',
        '{"app":"word-atlas","version":2,"progresses":{}}',
        '{"app":"word-atlas","version":2,"settings":"oops"}',
      ]) {
        expect(store.importBackup(bad), isFalse, reason: bad);
      }

      expect(store.progress, same(progressBefore));
      expect(store.settings, same(settingsBefore));
      expect(store.importedDatasetCount(), countBefore);
      expect(_snapshot(prefs), prefsBefore);
    });
  });
}
