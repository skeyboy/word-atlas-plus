import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_storage/storage.dart';

const String _openKey = 'word-atlas:v2:word-atlas-open';

Future<Map<String, dynamic>> _diskProgress() async {
  final prefs = await SharedPreferences.getInstance();
  final raw = prefs.getString(_openKey);
  expect(raw, isNotNull, reason: '进度必须落在真实的 word-atlas:v2:<datasetId> 键');
  return jsonDecode(raw!) as Map<String, dynamic>;
}

const BookAudioPos _pos = BookAudioPos(
  book: 'gulliver',
  ch: 2,
  pid: 'p3',
  sentence: 1,
  index: 9,
  total: 33,
  lang: 'en',
  offsetMs: 1750,
  at: 1767225600000,
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('朗读位置写入真实进度键，重启后由 BooksStore 读回', () async {
    final store = LocalProgressStore();
    await store.initialize();
    final books = BooksStore(store);

    await books.setAudio(_pos);

    // 真实磁盘断言：键名与 datasetId 对齐逻辑都不变，只是多了 audio 字段。
    final disk = await _diskProgress();
    expect(disk['version'], 2, reason: '新增字段不得升 schema 版本');
    expect(disk['datasetId'], 'word-atlas-open');
    final audio = (disk['books'] as Map<String, dynamic>)['audio'];
    expect(audio, isA<Map<String, dynamic>>());
    expect((audio as Map<String, dynamic>)['gulliver'], isNotNull);

    final reopened = LocalProgressStore();
    await reopened.initialize();
    final restored = BooksStore(reopened).books.audio['gulliver']!;
    expect(restored, _pos);
    expect(reopened.progress.datasetId, 'word-atlas-open');
  });

  test('旧进度 JSON 缺 books.audio 时兜底为空且可继续写入', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      _openKey: jsonEncode(<String, dynamic>{
        'version': 2,
        'datasetId': 'word-atlas-open',
        'cards': <String, dynamic>{},
        'books': <String, dynamic>{
          'prefs': <String, dynamic>{'mode': 'bi'},
          'pos': <String, dynamic>{},
          'read': <String>[],
          'marks': <dynamic>[],
        },
      }),
    });
    final store = LocalProgressStore();
    await store.initialize();
    expect(store.progress.books.audio, isEmpty);

    final books = BooksStore(store);
    await books.setAudio(_pos);
    expect(books.books.audio['gulliver'], _pos);
    expect((await _diskProgress())['version'], 2);
  });

  test('朗读位置随单库备份导出/导入往返', () async {
    final first = LocalProgressStore();
    await first.initialize();
    await BooksStore(first).setAudio(_pos);

    final backup = first.exportBackup();
    final second = LocalProgressStore();
    expect(second.importBackup(backup), isTrue);
    expect(second.progress.books.audio['gulliver'], _pos);
  });
}
