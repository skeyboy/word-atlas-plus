import 'dart:convert';

import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_storage/src/local_progress_store.dart';

/// 构造含 Books 状态与练习记录的完整 Progress。
Progress _progress() {
  final pos = <String, BookPos>{
    'gulliver': const BookPos(book: 'gulliver', ch: 2, p: 3, pct: 0.42),
    'aesop': const BookPos(book: 'aesop', ch: 1, p: 0, pct: 0.08),
  };
  return Progress(
    bookmarks: const <String>['word:apple'],
    drills: const <String, DrillRecord>{
      'gulliver:2:p1': DrillRecord(n: 3, c: 2, last: 1700000000000),
    },
    books: BooksProgress(
      prefs: const BooksPrefs(
        mode: ReadingMode.bi,
        size: 3,
        leading: 2,
        rate: 2,
        lang: 'zh',
        highlight: false,
      ),
      pos: pos,
      read: const <String>['gulliver:1', 'gulliver:2'],
      marks: const <BookMark>[
        BookMark(book: 'gulliver', ch: 2, pid: 'p4', at: 1700000000001),
      ],
    ),
  );
}

void main() {
  test('BK-20: 导出→导入往返后 Books 状态与 drills 完整保留', () {
    final original = _progress();
    final first = LocalProgressStore();
    first.importBackup(
      jsonEncode(<String, dynamic>{
        'progress': original.toJson(),
        'settings': const AppSettings(accent: Accent.us).toJson(),
      }),
    );
    final backup = first.exportBackup();

    final second = LocalProgressStore();
    expect(second.importBackup(backup), isTrue);
    expect(second.progress, equals(original));
    expect(second.progress.books.prefs, equals(original.books.prefs));
    expect(second.progress.books.pos, equals(original.books.pos));
    expect(second.progress.books.read, equals(original.books.read));
    expect(second.progress.books.marks, equals(original.books.marks));
    expect(second.progress.drills, equals(original.drills));
    expect(second.settings.accent, Accent.us);
  });

  test('BK-20: 旧备份缺 books/drills 字段时取默认值且不抛异常', () {
    final store = LocalProgressStore();
    final ok = store.importBackup(
      jsonEncode(<String, dynamic>{
        'progress': <String, dynamic>{
          'version': 2,
          'cards': <String, dynamic>{},
          'bookmarks': <String>['word:old'],
        },
      }),
    );
    expect(ok, isTrue);
    expect(store.progress.bookmarks, const <String>['word:old']);
    expect(store.progress.books, const BooksProgress());
    expect(store.progress.books.prefs, const BooksPrefs());
    expect(store.progress.books.pos, isEmpty);
    expect(store.progress.drills, isEmpty);
  });

  test('BK-20: 备份顶层缺 settings 时也能导入', () {
    final original = _progress();
    final store = LocalProgressStore();
    final ok = store.importBackup(
      jsonEncode(<String, dynamic>{'progress': original.toJson()}),
    );
    expect(ok, isTrue);
    expect(store.progress, equals(original));
    // settings 未提供时保持默认值。
    expect(store.settings, const AppSettings());
  });
}
