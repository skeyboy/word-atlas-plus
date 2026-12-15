// ignore_for_file: invalid_use_of_visible_for_testing_member
// 验证「删除 app 后重装，进度能否从用户根目录的隐藏快照自动恢复」。
//
// 运行：
//   export PATH=/Users/lee/fvm/versions/3.47.8/bin:$PATH
//   flutter test scripts/verify_recovery_test.dart
//
// 用临时目录模拟用户根目录（home），注入到真实的 DocumentsRecoverySnapshotStore
// 与 LocalProgressStore；SharedPreferences 用内存 mock 模拟「卸载后本地被清空」。
// 全程不依赖 path_provider 插件，因此 CI / 无插件环境也能跑。

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_storage/storage.dart';

const String openKey = 'word-atlas:v2:word-atlas-open';
const String privateKey = 'word-atlas:v2:word-atlas-private';
const String settingsKey = 'word-atlas:settings';

Progress openProgress() => const Progress(
      datasetId: 'word-atlas-open',
      cards: <String, CardState>{
        'apple': CardState(due: 1000, seen: 5),
        'banana': CardState(due: 2000, seen: 2),
      },
      bookmarks: <String>['apple'],
    );

Progress privateProgress() => const Progress(
      datasetId: 'word-atlas-private',
      cards: <String, CardState>{
        'cherry': CardState(due: 3000, seen: 7),
      },
    );

/// 镜像是 unawaited 的异步写，轮询等待文件出现（最多 3 秒）。
Future<bool> waitForFile(File file) async {
  for (var i = 0; i < 60; i++) {
    if (file.existsSync()) return true;
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  return false;
}

void main() {
  test('删除 app 后重装：进度与设置从隐藏快照自动恢复', () async {
    final home = await Directory.systemTemp.createTemp('word-atlas-home-');
    addTearDown(() {
      if (home.existsSync()) home.deleteSync(recursive: true);
    });
    stdout.writeln('[setup] 模拟用户根目录: ${home.path}');

    // ---- 阶段一：首次安装，写入进度 + 设置 ----
    stdout.writeln('\n[1] 首次安装：写入进度与设置');
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final recovery = DocumentsRecoverySnapshotStore(baseDirectory: home);
    final first = LocalProgressStore(recovery: recovery);
    await first.initialize();
    await first.saveProgress(openProgress());
    await first.switchDataset('word-atlas-private');
    await first.saveProgress(privateProgress());
    await first.saveSettings(const AppSettings(dataset: datasetPrivate));

    final hidden = Directory(
      '${home.path}${Platform.pathSeparator}${kPersistentDirectoryName}',
    );
    final snapshotFile =
        File('${hidden.path}${Platform.pathSeparator}progress-backup.json');
    expect(hidden.existsSync(), isTrue, reason: '隐藏目录 .word-atlas 应被创建');
    expect(await waitForFile(snapshotFile), isTrue, reason: '快照文件应写入');

    final snapshot = jsonDecode(await snapshotFile.readAsString())
        as Map<String, dynamic>;
    expect(snapshot['kind'], 'grouped');
    expect(snapshot['app'], 'word-atlas');
    expect(snapshot['version'], 2);
    final progresses = snapshot['progresses'] as Map<String, dynamic>;
    expect(progresses.keys,
        containsAll(<String>['word-atlas-open', 'word-atlas-private']));
    expect((snapshot['settings'] as Map<String, dynamic>).containsKey('dailyNew'),
        isTrue);

    // ---- 阶段二：模拟卸载，本地 SP 清空，隐藏快照保留 ----
    stdout.writeln('\n[2] 模拟卸载：清空本地进度/设置（隐藏快照保留）');
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final cleared = await SharedPreferences.getInstance();
    expect(cleared.containsKey(openKey), isFalse);
    expect(cleared.containsKey(privateKey), isFalse);
    expect(cleared.containsKey(settingsKey), isFalse);
    expect(snapshotFile.existsSync(), isTrue, reason: '隐藏快照应跨卸载保留');

    // ---- 阶段三：重装冷启动，自动恢复 ----
    stdout.writeln('\n[3] 重装后冷启动：自动恢复');
    final restored = LocalProgressStore(
      recovery: DocumentsRecoverySnapshotStore(baseDirectory: home),
    );
    await restored.initialize();

    expect(restored.settings.dataset, datasetPrivate,
        reason: '设置应随快照恢复');
    expect(restored.progress.datasetId, 'word-atlas-private',
        reason: '当前进度应对齐恢复后的词库');
    expect(restored.progress.cards.containsKey('cherry'), isTrue,
        reason: 'private 库进度应恢复');

    final disk = await SharedPreferences.getInstance();
    expect(disk.getString(openKey), contains('apple'), reason: 'open 库落盘');
    expect(disk.getString(privateKey), contains('cherry'), reason: 'private 库落盘');
    expect(disk.containsKey(settingsKey), isTrue, reason: '设置落盘避免重复恢复');

    // ---- 阶段四：用户主动清空进度后，快照不应留旧数据 ----
    stdout.writeln('\n[4] 用户主动清空进度：快照同步移除旧数据');
    final clearRecovery = DocumentsRecoverySnapshotStore(baseDirectory: home);
    final clearer = LocalProgressStore(recovery: clearRecovery);
    SharedPreferences.setMockInitialValues(<String, Object>{
      settingsKey: jsonEncode(const AppSettings().toJson()),
    });
    await clearer.initialize(); // 本地有设置键 → 非全新安装，不读快照
    await clearer.saveProgress(openProgress());
    await clearer.clear();
    // 等待清空后的镜像写完（轮询快照里的 open 库卡片消失）。
    Map<String, dynamic>? clearedRoot;
    for (var i = 0; i < 60; i++) {
      final snap = await clearRecovery.readSnapshot();
      if (snap != null) {
        final parsed = jsonDecode(snap) as Map<String, dynamic>;
        final ps = parsed['progresses'] as Map<String, dynamic>?;
        final openEntry = ps?['word-atlas-open'] as Map<String, dynamic>?;
        final cards = openEntry?['cards'] as Map<String, dynamic>?;
        if (cards == null || cards.isEmpty) {
          clearedRoot = parsed;
          break;
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(clearedRoot, isNotNull, reason: '清空后镜像应移除 open 库卡片');

    stdout.writeln('\n== 跨卸载恢复验证全部通过 ==');
  });
}
