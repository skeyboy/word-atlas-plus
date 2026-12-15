import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_storage/storage.dart';

const String _openKey = 'word-atlas:v2:word-atlas-open';
const String _privateKey = 'word-atlas:v2:word-atlas-private';

/// 内存快照存储：记录写入次数，便于断言镜像时机。
class _MemoryRecovery implements RecoverySnapshotStore {
  String? _snapshot;
  int writes = 0;
  bool failRead = false;

  @override
  Future<String?> readSnapshot() async => failRead ? null : _snapshot;

  @override
  Future<void> writeSnapshot(String json) async {
    writes++;
    _snapshot = json;
  }
}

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

  test('无注入时行为与历史一致：不产生任何快照，initialize 正常', () async {
    final store = LocalProgressStore();
    await store.initialize();
    await store.saveProgress(_openProgress());
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(_openKey), contains('apple'));
  });

  test('每次进度/设置写入都镜像分组快照（含 settings）', () async {
    final recovery = _MemoryRecovery();
    final store = LocalProgressStore(recovery: recovery);
    await store.initialize();

    await store.saveProgress(_openProgress());
    final root = jsonDecode(recovery._snapshot!) as Map<String, dynamic>;
    expect(root['kind'], 'grouped');
    expect((root['progresses'] as Map).keys, ['word-atlas-open']);
    expect(root['settings'], isA<Map<String, dynamic>>());
    final writesAfterProgress = recovery.writes;

    await store.saveSettings(const AppSettings(locale: 'en'));
    expect(recovery.writes, greaterThan(writesAfterProgress));
    final root2 = jsonDecode(recovery._snapshot!) as Map<String, dynamic>;
    expect((root2['settings'] as Map)['locale'], 'en');
  });

  test('全新安装从快照恢复全部词库进度 + 设置', () async {
    final seedRecovery = _MemoryRecovery();
    final seed = LocalProgressStore(recovery: seedRecovery);
    await seed.initialize();
    await seed.saveProgress(_openProgress());
    await seed.switchDataset('word-atlas-private');
    await seed.saveProgress(_privateProgress());
    await seed.saveSettings(const AppSettings(dataset: datasetPrivate, locale: 'en'));
    final snapshot = seedRecovery._snapshot!;
    expect(jsonDecode(snapshot)['progresses'], isA<Map>());

    // 模拟卸载重装：SP 全空，但快照仍在跨卸载持久目录里。
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final restoredRecovery = _MemoryRecovery().._snapshot = snapshot;
    final restored = LocalProgressStore(recovery: restoredRecovery);
    await restored.initialize();

    expect(restored.settings.dataset, datasetPrivate);
    expect(restored.settings.locale, 'en');
    expect(restored.progress.datasetId, 'word-atlas-private');
    expect(restored.progress.cards.keys, ['banana']);
    // 分组进度必须真实落盘到两个词库键，而不只是内存。
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(_openKey), contains('apple'));
    expect(prefs.getString(_privateKey), contains('banana'));
  });

  test('本地已有进度时不从快照恢复，避免覆盖', () async {
    final recovery = _MemoryRecoveryWithSnapshot(jsonEncode(<String, dynamic>{
      'app': 'word-atlas',
      'version': 2,
      'progresses': <String, dynamic>{
        'word-atlas-open': _privateProgress().toJson(),
      },
    }));
    // 磁盘已有 open 进度键。
    SharedPreferences.setMockInitialValues(<String, Object>{
      _openKey: jsonEncode(_openProgress().toJson()),
    });
    final store = LocalProgressStore(recovery: recovery);
    await store.initialize();

    expect(recovery.readCalled, isFalse, reason: '非全新安装不应读取快照');
    expect(store.progress.cards.keys, ['apple']);
  });

  test('用户主动清空后快照同步移除该词库，重装不会错误恢复旧数据', () async {
    final recovery = _MemoryRecovery();
    final store = LocalProgressStore(recovery: recovery);
    await store.initialize();
    await store.saveProgress(_openProgress());
    expect(await recovery.readSnapshot(), contains('apple'));

    await store.clear();
    final afterClear = await recovery.readSnapshot();
    final root = jsonDecode(afterClear!) as Map<String, dynamic>;
    final progresses = root['progresses'] as Map<String, dynamic>;
    expect(progresses.containsKey('word-atlas-open'), isFalse);
  });

  test('非法/高版本快照拒绝恢复，内存与磁盘零改动', () async {
    final recovery = _MemoryRecoveryWith(jsonEncode(<String, dynamic>{
      'app': 'word-atlas',
      'version': 999,
      'progresses': <String, dynamic>{
        'word-atlas-open': _openProgress().toJson(),
      },
    }));
    final store = LocalProgressStore(recovery: recovery);
    await store.initialize();
    expect(store.progress.cards, isEmpty);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(_openKey), isFalse);
  });

  test('快照 IO 失败不影响启动（降级为无快照）', () async {
    final recovery = _MemoryRecovery()..failRead = true;
    final store = LocalProgressStore(recovery: recovery);
    await store.initialize();
    expect(store.progress.cards, isEmpty);
  });
}

class _MemoryRecoveryWith implements RecoverySnapshotStore {
  _MemoryRecoveryWith(this._snapshot);
  final String _snapshot;

  @override
  Future<String?> readSnapshot() async => _snapshot;

  @override
  Future<void> writeSnapshot(String json) async {}
}

class _MemoryRecoveryWithSnapshot implements RecoverySnapshotStore {
  _MemoryRecoveryWithSnapshot(this._snapshot);
  final String _snapshot;
  bool readCalled = false;

  @override
  Future<String?> readSnapshot() async {
    readCalled = true;
    return _snapshot;
  }

  @override
  Future<void> writeSnapshot(String json) async {}
}
