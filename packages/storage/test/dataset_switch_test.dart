import 'package:shared_preferences/shared_preferences.dart';
import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_storage/storage.dart';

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

  test('切换到 private 时进度为空且 datasetId 正确', () async {
    final store = LocalProgressStore();
    await store.initialize();
    await store.saveProgress(_openProgress());

    await store.switchDataset('word-atlas-private');

    expect(store.progress.datasetId, 'word-atlas-private');
    expect(store.progress.cards, isEmpty);
    expect(store.progress.bookmarks, isEmpty);
  });

  test('切回 open 时恢复原有进度', () async {
    final store = LocalProgressStore();
    await store.initialize();
    await store.saveProgress(_openProgress());

    await store.switchDataset('word-atlas-private');
    await store.switchDataset('word-atlas-open');

    expect(store.progress.datasetId, 'word-atlas-open');
    expect(store.progress.cards.keys, ['apple']);
    expect(store.progress.bookmarks, ['apple']);
  });

  test('两个词库的进度分别保存在各自的键', () async {
    final store = LocalProgressStore();
    await store.initialize();
    await store.saveProgress(_openProgress());

    await store.switchDataset('word-atlas-private');
    await store.saveProgress(_privateProgress());

    final prefs = await SharedPreferences.getInstance();
    final open = prefs.getString('word-atlas:v2:word-atlas-open');
    final priv = prefs.getString('word-atlas:v2:word-atlas-private');
    expect(open, contains('apple'));
    expect(priv, contains('banana'));

    await store.switchDataset('word-atlas-open');
    expect(store.progress.cards.keys, ['apple']);

    await store.switchDataset('word-atlas-private');
    expect(store.progress.cards.keys, ['banana']);
  });

  test('目标键缺失时使用该词库的空进度', () async {
    final store = LocalProgressStore();
    await store.initialize();

    await store.switchDataset('word-atlas-private');

    expect(store.progress.datasetId, 'word-atlas-private');
    expect(store.progress.cards, isEmpty);
    // 当前（空）open 进度仍写回自身键，便于后续恢复。
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('word-atlas:v2:word-atlas-open'), isNotNull);
  });

  test('clear 只清除当前词库的进度键', () async {
    final store = LocalProgressStore();
    await store.initialize();
    await store.saveProgress(_openProgress());
    await store.switchDataset('word-atlas-private');
    await store.saveProgress(_privateProgress());

    await store.clear();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('word-atlas:v2:word-atlas-private'), isNull);
    expect(prefs.getString('word-atlas:v2:word-atlas-open'), contains('apple'));
    expect(store.progress.datasetId, 'word-atlas-private');
    expect(store.progress.cards, isEmpty);
  });

  test('重启后按已保存的 dataset 设置载入对应进度', () async {
    final first = LocalProgressStore();
    await first.initialize();
    await first.saveProgress(_openProgress());
    await first.switchDataset('word-atlas-private');
    await first.saveProgress(_privateProgress());
    await first.saveSettings(
      first.settings.copyWith(dataset: datasetPrivate),
    );

    final second = LocalProgressStore();
    await second.initialize();

    expect(second.settings.dataset, datasetPrivate);
    expect(second.progress.datasetId, 'word-atlas-private');
    expect(second.progress.cards.keys, ['banana']);
  });
}
