import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_storage/storage.dart';

const String _openKey = 'word-atlas:v2:word-atlas-open';
const String _privateKey = 'word-atlas:v2:word-atlas-private';

Progress _openProgress() => const Progress(
      datasetId: 'word-atlas-open',
      cards: <String, CardState>{
        'apple': CardState(due: 1000, seen: 3),
      },
      bookmarks: <String>['apple'],
    );

Progress _privateProgress() => const Progress(
      datasetId: 'word-atlas-private',
      cards: <String, CardState>{
        'banana': CardState(due: 2000, seen: 1),
      },
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('分组备份导出→清空两库→导入后两库进度都恢复', () async {
    final store = LocalProgressStore();
    await store.initialize();
    await store.saveProgress(_openProgress());
    await store.switchDataset('word-atlas-private');
    await store.saveProgress(_privateProgress());

    final backup = store.exportAllBackups();
    final root = jsonDecode(backup) as Map<String, dynamic>;
    expect(root['kind'], 'grouped');
    expect(
      (root['progresses'] as Map<String, dynamic>).keys,
      containsAll(<String>['word-atlas-open', 'word-atlas-private']),
    );

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_openKey);
    await prefs.remove(_privateKey);

    final restored = LocalProgressStore();
    await restored.initialize();
    expect(await restored.importAndSave(backup), isTrue);
    expect(restored.importedDatasetCount(), 2);

    final after = await SharedPreferences.getInstance();
    expect(after.getString(_openKey), contains('apple'));
    expect(after.getString(_privateKey), contains('banana'));
    // 当前设置是 open，内存进度应是 open 那份。
    expect(restored.progress.datasetId, 'word-atlas-open');
    expect(restored.progress.cards.keys, ['apple']);
  });

  test('单库旧格式备份保持原有语义', () async {
    final store = LocalProgressStore();
    await store.initialize();
    await store.saveProgress(_openProgress());

    final backup = store.exportBackup();
    expect(jsonDecode(backup), isNot(contains('progresses')));

    final restored = LocalProgressStore();
    await restored.initialize();
    expect(await restored.importAndSave(backup), isTrue);
    expect(restored.progress, equals(_openProgress()));
    expect(restored.importedDatasetCount(), 1);
  });

  test('分组备份缺当前词库的键时保持原进度，只写入存在的词库', () async {
    final store = LocalProgressStore();
    await store.initialize();
    await store.saveProgress(_openProgress());

    final backup = jsonEncode(<String, dynamic>{
      'kind': 'grouped',
      'progresses': <String, dynamic>{
        'word-atlas-private': _privateProgress().toJson(),
      },
    });

    expect(await store.importAndSave(backup), isTrue);
    expect(store.importedDatasetCount(), 1);
    // 当前是 open，备份里没有该键 → 内存进度保持不变。
    expect(store.progress.datasetId, 'word-atlas-open');
    expect(store.progress.cards.keys, ['apple']);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(_privateKey), contains('banana'));
  });

  test('分组备份里的未知 datasetId 也按 key 接受', () async {
    final store = LocalProgressStore();
    await store.initialize();

    final backup = jsonEncode(<String, dynamic>{
      'progresses': <String, dynamic>{
        'my-custom-book': const Progress(
          datasetId: 'my-custom-book',
          cards: <String, CardState>{
            'cherry': CardState(due: 3000, seen: 2),
          },
        ).toJson(),
      },
    });

    expect(await store.importAndSave(backup), isTrue);
    expect(store.importedDatasetCount(), 1);

    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('word-atlas:v2:my-custom-book'),
      contains('cherry'),
    );
    // 当前数据集（open）不在备份里，内存进度不变。
    expect(store.progress.cards, isEmpty);
  });

  test('分组备份按 settings.dataset 恢复当前词库', () async {
    final store = LocalProgressStore();
    await store.initialize();

    final backup = jsonEncode(<String, dynamic>{
      'progresses': <String, dynamic>{
        'word-atlas-open': _openProgress().toJson(),
        'word-atlas-private': _privateProgress().toJson(),
      },
      'settings': const AppSettings(dataset: datasetPrivate).toJson(),
    });

    expect(await store.importAndSave(backup), isTrue);
    expect(store.settings.dataset, datasetPrivate);
    expect(store.progress.datasetId, 'word-atlas-private');
    expect(store.progress.cards.keys, ['banana']);
  });

  test('importedDatasetCount 初始为 0，失败导入不改变计数', () async {
    final store = LocalProgressStore();
    await store.initialize();
    expect(store.importedDatasetCount(), 0);

    expect(store.importBackup('not-json'), isFalse);
    expect(store.importedDatasetCount(), 0);

    final grouped = jsonEncode(<String, dynamic>{
      'progresses': <String, dynamic>{
        'word-atlas-open': _openProgress().toJson(),
        'word-atlas-private': _privateProgress().toJson(),
      },
    });
    expect(store.importBackup(grouped), isTrue);
    expect(store.importedDatasetCount(), 2);

    // 之后的非法导入不应改动既有计数（拒绝必须零改动）。
    expect(store.importBackup('{"progresses":{}}'), isFalse);
    expect(store.importedDatasetCount(), 2);
  });

  test('exportAllBackups 只包含 prefs 中存在的词库键', () async {
    final store = LocalProgressStore();
    await store.initialize();
    await store.saveProgress(_openProgress());

    final root = jsonDecode(store.exportAllBackups()) as Map<String, dynamic>;
    final progresses = root['progresses'] as Map<String, dynamic>;
    expect(progresses.keys, ['word-atlas-open']);
  });
}
