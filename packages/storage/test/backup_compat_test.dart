import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_storage/src/local_progress_store.dart';

/// 参考仓库 `reference/word-atlas/src/store/store.ts` 的真实 v2 导出结构。
const String _referenceV2Backup = '''
{
  "app": "word-atlas",
  "version": 2,
  "exported": "2026-12-02T10:00:00.000Z",
  "progress": {
    "version": 2,
    "datasetId": "word-atlas-open",
    "session": null,
    "cards": {
      "apple": {"due": 1700000000000, "seen": 3, "reps": 2, "ls": 4}
    },
    "bookmarks": ["word:apple"],
    "days": {},
    "typing": [],
    "mistakes": [],
    "drills": {}
  },
  "settings": {
    "accent": "us",
    "dailyNew": 15,
    "dataset": "open",
    "futureSetting": "ignored"
  }
}
''';

Progress _presetProgress({ActiveSession? session}) => Progress(
      datasetId: 'word-atlas-open',
      cards: const <String, CardState>{
        'banana': CardState(due: 1111, seen: 7),
      },
      bookmarks: const <String>['word:banana'],
      session: session,
    );

ActiveSession _session() => const ActiveSession(
      id: 'live-session',
      started: 1700000000000,
      steps: <StudyStep>[StudyIntro('banana')],
      index: 0,
    );

Map<String, dynamic> _root(String source) =>
    jsonDecode(source) as Map<String, dynamic>;

String _withRootChange(
  String source,
  void Function(Map<String, dynamic> root) mutate,
) {
  final root = _root(source);
  mutate(root);
  return jsonEncode(root);
}

Map<String, Object?> _snapshot(SharedPreferences prefs) =>
    <String, Object?>{for (final key in prefs.getKeys()) key: prefs.get(key)};

/// 准备一份有进度、有设置、有计数（2 个词库）且已落盘的 store。
Future<LocalProgressStore> _seedStore() async {
  final store = LocalProgressStore();
  await store.initialize();
  final backup = jsonEncode(<String, dynamic>{
    'progresses': <String, dynamic>{
      'word-atlas-open': _presetProgress(session: _session()).toJson(),
      'word-atlas-private': const Progress(
        datasetId: 'word-atlas-private',
        cards: <String, CardState>{'cherry': CardState(due: 2222, seen: 5)},
      ).toJson(),
    },
    'settings': const AppSettings(accent: Accent.us).toJson(),
  });
  expect(await store.importAndSave(backup), isTrue);
  expect(store.importedDatasetCount(), 2);
  return store;
}

/// 校验“拒绝时零改动”：进度、设置、导入计数与 SharedPreferences 全不变。
Future<void> _expectRejectedWithoutChanges(String label, String backup) async {
  final store = await _seedStore();
  final prefs = await SharedPreferences.getInstance();
  final before = _snapshot(prefs);
  final progress = store.progress;
  final settings = store.settings;
  final count = store.importedDatasetCount();

  expect(store.importBackup(backup), isFalse, reason: label);
  expect(store.progress, same(progress), reason: '$label: progress 被改动');
  expect(store.settings, same(settings), reason: '$label: settings 被改动');
  expect(store.importedDatasetCount(), count, reason: '$label: 计数被改动');
  expect(_snapshot(prefs), before, reason: '$label: SharedPreferences 被写入');
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('CP-01: 参考仓库 v2 备份成功导入，card 与 session:null 均保留', () async {
    final store = LocalProgressStore();
    await store.initialize();

    expect(store.importBackup(_referenceV2Backup), isTrue);
    expect(store.importedDatasetCount(), 1);
    expect(store.progress.version, 2);
    expect(store.progress.datasetId, 'word-atlas-open');
    expect(store.progress.session, isNull);
    expect(store.progress.cards['apple']!.seen, 3);
    expect(store.progress.cards['apple']!.due, 1700000000000);
    expect(store.progress.bookmarks, <String>['word:apple']);
    expect(store.settings.accent, Accent.us);
    expect(store.settings.dailyNew, 15);
  });

  test('CP-02: 旧 Flutter 备份（无 app/version/exported）继续成功', () async {
    final progressJson = _presetProgress().toJson()..remove('version');
    final backup = jsonEncode(<String, dynamic>{
      'progress': progressJson,
      'settings': const AppSettings(accent: Accent.us).toJson(),
    });
    final store = LocalProgressStore();
    await store.initialize();

    expect(store.importBackup(backup), isTrue);
    expect(store.progress.cards, _presetProgress().cards);
    expect(store.progress.version, 2);
    expect(store.settings.accent, Accent.us);
  });

  test('CP-03: app 不匹配被拒，且进度/设置/计数/磁盘完全不变', () async {
    await _expectRejectedWithoutChanges(
      'app=other-app',
      _withRootChange(_referenceV2Backup, (root) {
        root['app'] = 'other-app';
      }),
    );
  });

  test('CP-04: 外层 version=3 被拒，且进度/设置/计数/磁盘完全不变', () async {
    await _expectRejectedWithoutChanges(
      'version=3',
      _withRootChange(_referenceV2Backup, (root) {
        root['version'] = 3;
      }),
    );
  });

  test('CP-05: progress.version=1 被拒，且进度/设置/计数/磁盘完全不变', () async {
    await _expectRejectedWithoutChanges(
      'progress.version=1',
      _withRootChange(_referenceV2Backup, (root) {
        (root['progress'] as Map<String, dynamic>)['version'] = 1;
      }),
    );
  });

  test('CP-06: 分组备份中任一 dataset 版本不支持则整包拒绝、无任何写盘', () async {
    for (final badKey in <String>['word-atlas-open', 'word-atlas-private']) {
      final root = _root(_referenceV2Backup)..remove('progress');
      root['progresses'] = <String, dynamic>{
        'word-atlas-open': _presetProgress().toJson(),
        'word-atlas-private': const Progress(
          datasetId: 'word-atlas-private',
          cards: <String, CardState>{'cherry': CardState(due: 2222, seen: 5)},
        ).toJson(),
      };
      (root['progresses'] as Map<String, dynamic>)[badKey] =
          <String, dynamic>{
        ...(root['progresses'] as Map<String, dynamic>)[badKey]
            as Map<String, dynamic>,
        'version': 1,
      };
      await _expectRejectedWithoutChanges(
        '分组 $badKey version=1',
        jsonEncode(root),
      );
    }
  });

  test('CP-07: 分组里未知 datasetId 的版本不支持也整包拒绝', () async {
    final root = _root(_referenceV2Backup)..remove('progress');
    root['progresses'] = <String, dynamic>{
      'word-atlas-open': _presetProgress().toJson(),
      'custom-book': <String, dynamic>{
        ..._presetProgress().toJson(),
        'version': 3,
      },
    };
    await _expectRejectedWithoutChanges('分组 custom-book version=3', jsonEncode(root));
  });

  test('CP-08: exportBackup 含 app/version/exported/exportedAt、session=null 且可再导入',
      () async {
    final store = LocalProgressStore();
    await store.initialize();
    await store.saveProgress(_presetProgress(session: _session()));

    final root = _root(store.exportBackup());
    expect(root['app'], 'word-atlas');
    expect(root['version'], 2);
    expect(root['exported'], isA<String>());
    expect(DateTime.tryParse(root['exported'] as String), isNotNull);
    expect(root['exportedAt'], isA<String>());
    expect(DateTime.tryParse(root['exportedAt'] as String), isNotNull);

    final progressJson = root['progress'] as Map<String, dynamic>;
    expect(progressJson['session'], isNull);
    expect(progressJson['cards'], isNotEmpty);

    final restored = LocalProgressStore();
    await restored.initialize();
    expect(restored.importBackup(jsonEncode(root)), isTrue);
    expect(restored.progress.cards, _presetProgress().cards);
    expect(restored.progress.session, isNull);
    expect(restored.importedDatasetCount(), 1);
  });

  test('CP-09: exportAllBackups 含 version/exported，各 progress.session 为 null',
      () async {
    final store = await _seedStore();
    final root = _root(store.exportAllBackups());

    expect(root['app'], 'word-atlas');
    expect(root['version'], 2);
    expect(root['exported'], isA<String>());
    expect(DateTime.tryParse(root['exported'] as String), isNotNull);
    expect(root['exportedAt'], isNotNull);
    expect(root['kind'], 'grouped');
    expect(root['settings'], isA<Map<String, dynamic>>());

    final progresses = root['progresses'] as Map<String, dynamic>;
    expect(progresses.keys, containsAll(<String>[
      'word-atlas-open',
      'word-atlas-private',
    ]));
    for (final value in progresses.values) {
      final progressJson = value as Map<String, dynamic>;
      expect(progressJson['session'], isNull,
          reason: '${progressJson['datasetId']} 导出了进行中的会话');
    }
  });

  test('CP-10: 未知新字段（progress/settings）不导致导入失败', () async {
    final root = _root(_referenceV2Backup);
    (root['progress'] as Map<String, dynamic>)['futureField'] =
        <String, dynamic>{'deep': <int>[1, 2]};
    (root['settings'] as Map<String, dynamic>)['brandNewSetting'] = true;
    final store = LocalProgressStore();
    await store.initialize();

    expect(store.importBackup(jsonEncode(root)), isTrue);
    expect(store.progress.cards['apple']!.seen, 3);
    expect(store.settings.dailyNew, 15);
  });

  test('CP-11: exported/exportedAt 只是元信息，非法值也被忽略', () async {
    final root = _root(_referenceV2Backup)
      ..['exported'] = 'not-a-date'
      ..['exportedAt'] = 12345;
    final store = LocalProgressStore();
    await store.initialize();

    expect(store.importBackup(jsonEncode(root)), isTrue);
    expect(store.progress.cards['apple']!.seen, 3);
  });

  test('CP-12: 分组备份中缺失 version 的旧进度仍可导入', () async {
    final root = _root(_referenceV2Backup)..remove('progress');
    final progressJson = _presetProgress().toJson()..remove('version');
    root['progresses'] = <String, dynamic>{
      'word-atlas-open': progressJson,
    };
    final store = LocalProgressStore();
    await store.initialize();

    expect(store.importBackup(jsonEncode(root)), isTrue);
    expect(store.importedDatasetCount(), 1);
    expect(store.progress.cards['banana']!.seen, 7);
  });

  test('CP-13: 根 version 缺失但 app 存在时兼容', () async {
    final root = _root(_referenceV2Backup)..remove('version');
    final store = LocalProgressStore();
    await store.initialize();

    expect(store.importBackup(jsonEncode(root)), isTrue);
    expect(store.progress.cards['apple']!.seen, 3);
  });

  test('CP-14: 显式 progress.version=2 与分组显式 version=2 均正常导入', () async {
    final single = _root(_referenceV2Backup);
    (single['progress'] as Map<String, dynamic>)['version'] = 2;
    final store = LocalProgressStore();
    await store.initialize();
    expect(store.importBackup(jsonEncode(single)), isTrue);

    final grouped = _root(_referenceV2Backup)..remove('progress');
    grouped['progresses'] = <String, dynamic>{
      'word-atlas-open': <String, dynamic>{
        ..._presetProgress().toJson(),
        'version': 2,
      },
      'word-atlas-private': <String, dynamic>{
        ...const Progress(datasetId: 'word-atlas-private').toJson(),
        'version': 2,
      },
    };
    expect(store.importBackup(jsonEncode(grouped)), isTrue);
    expect(store.importedDatasetCount(), 2);
  });

  test('CP-15: importAndSave 遇到不支持版本返回 false 且不写盘', () async {
    final store = await _seedStore();
    final prefs = await SharedPreferences.getInstance();
    final before = _snapshot(prefs);
    final progress = store.progress;
    final settings = store.settings;
    final count = store.importedDatasetCount();
    final bad = _withRootChange(_referenceV2Backup, (root) {
      root['version'] = 2.1;
    });

    expect(await store.importAndSave(bad), isFalse);
    expect(store.progress, same(progress));
    expect(store.settings, same(settings));
    expect(store.importedDatasetCount(), count);
    expect(_snapshot(prefs), before);
  });

  test('CP-17: 空分组备份拒绝时计数、进度与磁盘均零改动', () async {
    await _expectRejectedWithoutChanges('empty grouped', '{"progresses":{}}');
  });

  test('CP-16: 拒绝后再次导入合法备份仍能正常写入', () async {
    final store = await _seedStore();
    final bad = _withRootChange(_referenceV2Backup, (root) {
      root['app'] = null;
    });
    expect(store.importBackup(bad), isFalse);

    expect(store.importBackup(_referenceV2Backup), isTrue);
    expect(store.importedDatasetCount(), 1);
    expect(store.progress.cards['apple']!.seen, 3);
  });
}
