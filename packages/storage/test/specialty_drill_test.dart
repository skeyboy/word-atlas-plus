import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_storage/storage.dart';

/// 全部为合成记录；不引用线上 paraphrase/confusables 数据。
const _para = DrillRecord(n: 2, c: 7, last: 1700000000000);
const _conf = DrillRecord(n: 1, c: 3, last: 1700000000001);

String _backupWithDrills() => jsonEncode(<String, dynamic>{
  'progress': <String, dynamic>{
    'version': 2,
    'datasetId': 'word-atlas-open',
    'cards': <String, dynamic>{},
    'bookmarks': <String>[],
    'days': <String, dynamic>{},
    'typing': <dynamic>[],
    'mistakes': <String>[],
    'drills': <String, dynamic>{
      'para:alpha': _para.toJson(),
      'conf:g1': _conf.toJson(),
    },
  },
});

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('v2 备份中的 para:/conf: 记录可导入、导出并再次导入', () {
    final first = LocalProgressStore();
    expect(first.importBackup(_backupWithDrills()), isTrue);
    expect(first.progress.version, 2);
    expect(first.progress.drills['para:alpha'], _para);
    expect(first.progress.drills['conf:g1'], _conf);

    final exported = first.exportBackup();
    final second = LocalProgressStore();
    expect(second.importBackup(exported), isTrue);
    expect(second.progress.drills['para:alpha'], _para);
    expect(second.progress.drills['conf:g1'], _conf);
    expect(second.progress.version, 2, reason: '专项 drill 不升 schema 版本');
  });

  test('旧备份缺 drills 时默认为空，仍能写入专项记录', () async {
    final progress = LocalProgressStore();
    expect(
      progress.importBackup(jsonEncode(<String, dynamic>{
        'progress': <String, dynamic>{
          'version': 2,
          'cards': <String, dynamic>{},
        },
      })),
      isTrue,
    );
    expect(progress.progress.drills, isEmpty);

    final store = SpecialtyDrillStore(progress);
    expect(store.record('para:beta'), isNull);
    final saved = await store.recordAnswer(
      'para:beta',
      correct: 4,
      total: 4,
      now: 100,
    );
    expect(saved, DrillRecord(n: 1, c: 4, last: 100));
    expect(store.record('para:beta'), saved);
    expect(progress.progress.version, 2);
  });

  test('反复作答累加轮次与答对数，备份往返保留', () async {
    final progress = LocalProgressStore();
    progress.importBackup(_backupWithDrills());
    final store = SpecialtyDrillStore(progress);

    final updated = await store.recordAnswer(
      'para:alpha',
      correct: 2,
      total: 4,
      now: 1700000009000,
    );
    expect(updated, DrillRecord(n: 3, c: 9, last: 1700000009000));
    expect(store.records.length, 2);
    expect(confusablePassed(store.record('conf:g1')), isTrue);

    final restored = LocalProgressStore();
    expect(restored.importBackup(progress.exportBackup()), isTrue);
    final restoredStore = SpecialtyDrillStore(restored);
    expect(restoredStore.record('para:alpha'), updated);
    expect(restoredStore.record('conf:g1'), _conf);
  });
}
