import 'dart:convert';

import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';

Map<String, dynamic> roundTrip(Map<String, dynamic> json) =>
    jsonDecode(jsonEncode(json)) as Map<String, dynamic>;

void main() {
  group('旧备份兼容', () {
    test('旧 Progress JSON 缺少新字段时使用默认值', () {
      final oldJson = <String, dynamic>{
        'version': 2,
        'datasetId': 'word-atlas-open',
        'cards': <String, dynamic>{},
        'bookmarks': <String>[],
        'days': <String, dynamic>{},
        'typing': <dynamic>[],
        'mistakes': <String>[],
      };
      final p = Progress.fromJson(oldJson);
      expect(p.drills, isEmpty);
      expect(p.books, BooksProgress());
      expect(p.books.prefs, BooksPrefs());
      expect(p.books.pos, isEmpty);
      expect(p.books.read, isEmpty);
      expect(p.books.marks, isEmpty);
    });

    test('旧 AppSettings JSON 缺少新字段时使用默认值', () {
      final oldJson = <String, dynamic>{
        'accent': 'uk',
        'autoplay': true,
        'dailyNew': 10,
      };
      final s = AppSettings.fromJson(oldJson);
      expect(s.view, 'grid');
      expect(s.expertRating, isFalse);
      expect(s.readingFontIndex, 1);
      expect(s.readingBilingual, isFalse);
    });

    test('旧 ActiveSession JSON 缺少 progressExempt 时按普通复习语义处理', () {
      final oldJson = <String, dynamic>{
        'id': 's1',
        'started': 0,
        'steps': <dynamic>[],
        'index': 0,
      };
      final s = ActiveSession.fromJson(oldJson);
      expect(s.progressExempt, isFalse);
    });
  });

  group('新字段 JSON 往返', () {
    test('Progress drills/books 往返一致', () {
      final p = Progress(
        drills: {
          'read:r0001': const DrillRecord(n: 3, c: 2, last: 123456),
        },
        books: BooksProgress(
          prefs: const BooksPrefs(mode: ReadingMode.zh, size: 2),
          pos: const {'b1': BookPos(book: 'b1', ch: 2, p: 3, pct: 0.5)},
          read: const ['b1:1'],
          marks: const [BookMark(book: 'b1', ch: 1, pid: 'p1', at: 99)],
        ),
      );
      final decoded = Progress.fromJson(roundTrip(p.toJson()));
      expect(decoded, p);
      expect(decoded.drills['read:r0001']!.n, 3);
      expect(decoded.books.prefs.mode, ReadingMode.zh);
      expect(decoded.books.pos['b1']!.pct, 0.5);
    });

    test('AppSettings view/expertRating 往返一致', () {
      final s = const AppSettings(
        view: 'galaxy',
        expertRating: true,
        readingFontIndex: 4,
        readingBilingual: true,
      );
      final decoded = AppSettings.fromJson(roundTrip(s.toJson()));
      expect(decoded, s);
      expect(decoded.view, 'galaxy');
      expect(decoded.expertRating, isTrue);
      expect(decoded.readingFontIndex, 4);
      expect(decoded.readingBilingual, isTrue);
    });
  });

  group('QuizAnswer 解析', () {
    test('T/F/NG 正确解析并往返', () {
      final cases = {
        'T': QuizAnswer.t,
        'F': QuizAnswer.f,
        'NG': QuizAnswer.ng,
      };
      for (final entry in cases.entries) {
        final q = ReadingQuiz.fromJson({'s': 'x', 'a': entry.key, 'why': 'y'});
        expect(q.answer, entry.value);
        expect(q.answer.value, entry.key);
        expect(q.toJson()['a'], entry.key);
      }
    });
  });
}
