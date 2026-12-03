import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_me/src/me_controller.dart';
import 'package:word_atlas_storage/storage.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

/// 参考仓库真实 v2 导出结构（settings 段合法、单张词卡 apple）。
const String _v2Backup = '''
{
  "app": "word-atlas",
  "version": 2,
  "progress": {
    "version": 2,
    "datasetId": "word-atlas-open",
    "cards": {
      "apple": {"due": 1700000000000, "seen": 3, "reps": 2, "ls": 4}
    }
  },
  "settings": {"accent": "us", "dailyNew": 15, "dataset": "open"}
}
''';

/// 结构上能被 Progress.fromJson 容忍，但 progress.version 为 3 的备份。
const String _v3Backup = '''
{
  "app": "word-atlas",
  "version": 2,
  "progress": {
    "version": 3,
    "cards": {
      "banana": {"due": 1700000000000, "seen": 1, "reps": 1, "ls": 2}
    }
  },
  "settings": {"accent": "us"}
}
''';

/// v2 备份但 progress.version 为字符串（结构畸形）。
const String _badVersionBackup = '''
{
  "app": "word-atlas",
  "version": 2,
  "progress": {"version": "2", "cards": {}},
  "settings": {"accent": "us"}
}
''';

void main() {
  late LocalProgressStore store;
  late ProviderContainer container;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await appLocator.reset();
    store = LocalProgressStore();
    appLocator.registerLazySingleton<ProgressStore>(() => store);
    appLocator.registerLazySingleton<LocalProgressStore>(() => store);
    await store.initialize();
    container = ProviderContainer();
    addTearDown(container.dispose);
  });

  Future<int> import(String json) =>
      container.read(meActionsProvider.notifier).importBackup(json);

  group('importBackup 版本门禁', () {
    test('v3 备份返回 -3 且不写盘、不改内存进度', () async {
      expect(await import(_v3Backup), -3);
      expect(store.progress.cards, isEmpty);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('word-atlas:v2:word-atlas-open'), isNull);
    });

    test('v2 备份照常导入并返回词卡数', () async {
      expect(await import(_v2Backup), 1);
      expect(store.progress.cards.keys, contains('apple'));
    });

    test('非法 JSON 返回 -1', () async {
      expect(await import('这不是 JSON'), -1);
    });

    test('结构畸形（version 为字符串）返回 -1', () async {
      expect(await import(_badVersionBackup), -1);
    });
  });
}
