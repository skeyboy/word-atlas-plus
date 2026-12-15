import 'dart:io';

import 'package:test/test.dart';
import 'package:word_atlas_storage/storage.dart';

void main() {
  late Directory temp;
  late Directory documents;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('recovery-snapshot-');
    documents = Directory('${temp.path}${Platform.pathSeparator}documents')
      ..createSync(recursive: true);
  });

  tearDown(() {
    if (temp.existsSync()) temp.deleteSync(recursive: true);
  });

  test('快照写入隐藏目录 .word-atlas，读回一致', () async {
    final store = DocumentsRecoverySnapshotStore(baseDirectory: documents);
    await store.writeSnapshot('{"app":"word-atlas","version":2}');

    final hidden = Directory(
      '${documents.path}${Platform.pathSeparator}$kPersistentDirectoryName',
    );
    expect(hidden.existsSync(), isTrue);
    final file = File('${hidden.path}${Platform.pathSeparator}progress-backup.json');
    expect(file.existsSync(), isTrue);
    expect(await store.readSnapshot(), '{"app":"word-atlas","version":2}');
  });

  test('无快照时 readSnapshot 返回 null', () async {
    final store = DocumentsRecoverySnapshotStore(
      baseDirectory: Directory('${documents.path}${Platform.pathSeparator}missing'),
    );
    expect(await store.readSnapshot(), isNull);
  });

  test('重写后不残留 .tmp（原子替换）', () async {
    final store = DocumentsRecoverySnapshotStore(baseDirectory: documents);
    await store.writeSnapshot('first');
    await store.writeSnapshot('second');
    expect(await store.readSnapshot(), 'second');

    final hidden = Directory(
      '${documents.path}${Platform.pathSeparator}$kPersistentDirectoryName',
    );
    final leftovers = hidden
        .listSync()
        .where((e) => e.path.contains('.tmp'))
        .toList();
    expect(leftovers, isEmpty);
  });

  test('并发多次写入不丢文件（串行化 + 唯一临时名）', () async {
    final store = DocumentsRecoverySnapshotStore(baseDirectory: documents);
    // 模拟 saveProgress/saveSettings 连续触发的并发镜像。
    await Future.wait(<Future<void>>[
      for (var i = 0; i < 8; i++) store.writeSnapshot('value-$i'),
    ]);
    final snap = await store.readSnapshot();
    expect(snap, isNotNull);
    expect(snap, startsWith('value-'));

    final hidden = Directory(
      '${documents.path}${Platform.pathSeparator}$kPersistentDirectoryName',
    );
    final leftovers = hidden
        .listSync()
        .where((e) => e.path.contains('.tmp'))
        .toList();
    expect(leftovers, isEmpty, reason: '并发写入后不应残留临时文件');
  });

  test('写入路径不可用时 read 返回 null、write 不抛出', () async {
    // 把 base 指向一个已存在的文件，create(recursive) 会失败 → 静默降级。
    final blocker = File('${documents.path}${Platform.pathSeparator}blocker')
      ..writeAsStringSync('x');
    final store = DocumentsRecoverySnapshotStore(
      baseDirectory: Directory(blocker.path),
    );
    expect(await store.readSnapshot(), isNull);
    await store.writeSnapshot('x'); // 不抛
  });
}
