import 'dart:convert';

import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';

Map<String, dynamic> roundTrip(Map<String, dynamic> json) =>
    jsonDecode(jsonEncode(json)) as Map<String, dynamic>;

Map<String, dynamic> cardJson() => <String, dynamic>{'due': 0, 'seen': 0};

void main() {
  group('progressVersionStatus', () {
    test('version: 3 判为 unsupportedNewer', () {
      expect(
        progressVersionStatus(<String, dynamic>{'version': 3}),
        ProgressVersionStatus.unsupportedNewer,
      );
    });

    test('version: 1 判为 malformed（历史版本无法安全映射）', () {
      expect(
        progressVersionStatus(<String, dynamic>{'version': 1}),
        ProgressVersionStatus.malformed,
      );
    });

    test('version: 0 判为 malformed', () {
      expect(
        progressVersionStatus(<String, dynamic>{'version': 0}),
        ProgressVersionStatus.malformed,
      );
    });

    test("version: '2'（字符串）判为 malformed", () {
      expect(
        progressVersionStatus(<String, dynamic>{'version': '2'}),
        ProgressVersionStatus.malformed,
      );
    });

    test('无 version 字段判为 legacyNoVersion', () {
      expect(
        progressVersionStatus(<String, dynamic>{
          'datasetId': 'word-atlas-open',
        }),
        ProgressVersionStatus.legacyNoVersion,
      );
    });

    test('version: 2 判为 supported', () {
      expect(
        progressVersionStatus(<String, dynamic>{'version': 2}),
        ProgressVersionStatus.supported,
      );
    });

    test('非 Map 输入一律 malformed', () {
      for (final raw in <Object?>[null, <dynamic>[], 'x', 42, true]) {
        expect(
          progressVersionStatus(raw),
          ProgressVersionStatus.malformed,
          reason: '$raw',
        );
      }
    });
  });

  group('isSupportedProgressJson', () {
    test('未来版本被拒绝', () {
      expect(isSupportedProgressJson(<String, dynamic>{'version': 3}), isFalse);
    });

    test('历史版本与畸形版本被拒绝', () {
      expect(isSupportedProgressJson(<String, dynamic>{'version': 1}), isFalse);
      expect(isSupportedProgressJson(<String, dynamic>{'version': 0}), isFalse);
      expect(isSupportedProgressJson(<String, dynamic>{'version': '2'}), isFalse);
    });

    test('当前版本与旧格式被接受', () {
      expect(isSupportedProgressJson(<String, dynamic>{'version': 2}), isTrue);
      expect(
        isSupportedProgressJson(<String, dynamic>{'datasetId': 'x'}),
        isTrue,
      );
      expect(isSupportedProgressJson(<String, dynamic>{}), isTrue);
    });

    test('非 Map 输入被拒绝且不抛异常', () {
      for (final raw in <Object?>[null, <dynamic>[], 'x']) {
        expect(isSupportedProgressJson(raw), isFalse, reason: '$raw');
      }
    });

    test('与 progressVersionStatus 的判定保持一致', () {
      final samples = <Object?>[
        null,
        <dynamic>[],
        <String, dynamic>{},
        <String, dynamic>{'version': 2},
        <String, dynamic>{'version': 3},
        <String, dynamic>{'version': 1},
        <String, dynamic>{'version': '2'},
      ];
      for (final raw in samples) {
        final status = progressVersionStatus(raw);
        final expected = status == ProgressVersionStatus.supported ||
            status == ProgressVersionStatus.legacyNoVersion;
        expect(isSupportedProgressJson(raw), expected, reason: '$raw');
      }
    });
  });

  group('tryParseProgress', () {
    test('version: 3 返回 null', () {
      expect(tryParseProgress(<String, dynamic>{'version': 3}), isNull);
    });

    test('version: 1 / 0 / "2" 返回 null', () {
      expect(tryParseProgress(<String, dynamic>{'version': 1}), isNull);
      expect(tryParseProgress(<String, dynamic>{'version': 0}), isNull);
      expect(tryParseProgress(<String, dynamic>{'version': '2'}), isNull);
    });

    test('无 version 的旧格式可解析出卡片', () {
      final raw = <String, dynamic>{
        'datasetId': 'word-atlas-open',
        'cards': <String, dynamic>{'apple': cardJson()},
      };
      final p = tryParseProgress(raw);
      expect(p, isNotNull);
      expect(p!.version, kProgressSchemaVersion);
      expect(p.datasetId, 'word-atlas-open');
      expect(p.cards.keys, contains('apple'));
      expect(p.cards['apple']!.due, 0);
    });

    test('version: 2 正常进度字段正确还原', () {
      final raw = <String, dynamic>{
        'version': 2,
        'datasetId': 'ielts-1',
        'cards': <String, dynamic>{'apple': cardJson()},
        'drills': <String, dynamic>{
          'read:r0001': <String, dynamic>{'n': 3, 'c': 2, 'last': 123456},
        },
      };
      final p = tryParseProgress(raw);
      expect(p, isNotNull);
      expect(p!.version, 2);
      expect(p.datasetId, 'ielts-1');
      expect(p.cards['apple'], isNotNull);
      expect(p.drills['read:r0001']!.n, 3);
      expect(p.drills['read:r0001']!.c, 2);
    });

    test('非 Map 输入返回 null 且不抛异常', () {
      for (final raw in <Object?>[null, <dynamic>[], 'x', 42]) {
        expect(tryParseProgress(raw), isNull, reason: '$raw');
      }
    });

    test('空 Map 解析出默认 Progress（version 2）', () {
      final p = tryParseProgress(<String, dynamic>{});
      expect(p, isNotNull);
      expect(p!.version, 2);
      expect(p.datasetId, 'word-atlas-open');
      expect(p.cards, isEmpty);
      expect(p.drills, isEmpty);
    });

    test('Progress.toJson() 往返一致', () {
      final original = Progress(
        datasetId: 'ielts-1',
        cards: {
          'apple': const CardState(due: 1000, seen: 2, reps: 2, s: 1.5),
        },
        drills: {
          'read:r0001': const DrillRecord(n: 3, c: 2, last: 123456),
        },
        bookmarks: const ['apple'],
      );
      final p = tryParseProgress(roundTrip(original.toJson()));
      expect(p, isNotNull);
      expect(p, original);
      expect(p!.version, 2);
      expect(p.cards['apple']!.seen, 2);
      expect(p.drills['read:r0001']!.last, 123456);
      expect(p.bookmarks, ['apple']);
    });

    test('未来版本带未知字段不解析且不抛异常', () {
      final raw = <String, dynamic>{
        'version': 3,
        'datasetId': 'word-atlas-open',
        'futureField': <String, dynamic>{'nested': <dynamic>[1, 2, 3]},
      };
      expect(() => tryParseProgress(raw), returnsNormally);
      expect(tryParseProgress(raw), isNull);
    });

    test('版本正确但结构畸形时返回 null 而不抛异常', () {
      final raw = <String, dynamic>{'version': 2, 'cards': 5};
      expect(() => tryParseProgress(raw), returnsNormally);
      expect(tryParseProgress(raw), isNull);
    });

    test('连续两次调用同一输入结果相同（确定性）', () {
      final raw = <String, dynamic>{
        'version': 2,
        'cards': <String, dynamic>{'apple': cardJson()},
      };
      final first = tryParseProgress(raw);
      final second = tryParseProgress(raw);
      expect(first, second);
      expect(
        progressVersionStatus(raw),
        progressVersionStatus(raw),
      );
    });
  });

  group('isSupportedSettingsJson', () {
    test('null 视为缺省合法', () {
      expect(isSupportedSettingsJson(null), isTrue);
    });

    test('非 Map 非法', () {
      expect(isSupportedSettingsJson(<dynamic>[]), isFalse);
      expect(isSupportedSettingsJson('x'), isFalse);
    });

    test('可解析的 Map 合法', () {
      expect(
        isSupportedSettingsJson(<String, dynamic>{'accent': 'us', 'dailyNew': 20}),
        isTrue,
      );
    });

    test('含未知字段的 Map 仍合法（freezed 忽略未知字段）', () {
      expect(
        isSupportedSettingsJson(<String, dynamic>{
          'accent': 'us',
          'unknownFutureField': <String, dynamic>{'a': 1},
        }),
        isTrue,
      );
    });

    test('字段类型错误时非法', () {
      expect(
        isSupportedSettingsJson(<String, dynamic>{'dailyNew': 'many'}),
        isFalse,
      );
    });
  });

  group('tryParseAppSettings', () {
    test('AppSettings.toJson() 往返一致', () {
      const original = AppSettings(
        accent: 'us',
        view: 'galaxy',
        dailyNew: 20,
        expertRating: true,
        readingFontIndex: 4,
      );
      final s = tryParseAppSettings(roundTrip(original.toJson()));
      expect(s, isNotNull);
      expect(s, original);
      expect(s!.accent, 'us');
      expect(s.dailyNew, 20);
      expect(s.readingFontIndex, 4);
    });

    test('null 与非 Map 返回 null 且不抛异常', () {
      expect(tryParseAppSettings(null), isNull);
      expect(tryParseAppSettings(<dynamic>[]), isNull);
    });

    test('字段类型错误返回 null 且不抛异常', () {
      final raw = <String, dynamic>{'dailyNew': 'many'};
      expect(() => tryParseAppSettings(raw), returnsNormally);
      expect(tryParseAppSettings(raw), isNull);
    });
  });
}
