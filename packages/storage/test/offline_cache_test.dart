import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_storage/storage.dart';

/// 离线缓存 schema v1 与 DAO 的行为门禁。
///
/// 全部用 `NativeDatabase.memory()` 跑，不依赖平台通道；授权门禁用
/// [OfflineCacheStore.remoteEnabled] 覆盖，不修改 core 的 [ContentPolicy]。
void main() {
  const datasetId = 'word-atlas-open';

  late CacheDatabase db;
  late OfflineCacheStore store;

  setUp(() async {
    db = CacheDatabase(NativeDatabase.memory());
    store = OfflineCacheStore(db);
    await db.ensureOpen();
  });

  tearDown(() async {
    await store.close();
  });

  WordEntry sampleEntry() => const WordEntry(
        id: 'library',
        w: 'library',
        uk: '/ˈlaɪbrəri/',
        us: '/ˈlaɪbreri/',
        senses: <Sense>[
          Sense(pos: 'n.', zh: '图书馆', en: 'a building with books'),
          Sense(pos: 'n.', zh: '藏书', en: 'a collection of books'),
        ],
        ex: <Example>[
          Example(en: 'I went to the library.', zh: '我去了图书馆。'),
        ],
        col: <String>['libraries'],
        fam: <String>['librarian'],
        syn: <String>['archive'],
        ant: <String>[],
        tip: '重音在第一个音节',
        cefr: 'A2',
        topic: 'places',
        note: '英音与美音的重音位置一致',
        m: 7,
        media: MediaUrls(img: 'https://0xlei.tech/words/atlas/img/library.webp'),
      );

  group('schema v1', () {
    test('建库后 8 张表与 4 个索引全部存在，版本为 1', () async {
      final tableRows = await db.executor.runSelect(
        "SELECT name FROM sqlite_master WHERE type = 'table' "
        "AND name NOT LIKE 'sqlite_%' ORDER BY name",
        const <Object?>[],
      );
      final tables = <String>[
        for (final row in tableRows) row['name']! as String,
      ];
      expect(tables.length, 8);
      expect(tables, containsAll(CacheDatabase.tables));

      final indexRows = await db.executor.runSelect(
        "SELECT name FROM sqlite_master WHERE type = 'index' "
        "AND name NOT LIKE 'sqlite_%'",
        const <Object?>[],
      );
      final indexes = <String>[
        for (final row in indexRows) row['name']! as String,
      ];
      expect(indexes, containsAll(CacheDatabase.indexes));

      expect(CacheDatabase.schemaVersion, 1);
      expect(await db.userVersion(), 1);

      final meta = await db.executor.runSelect(
        "SELECT value FROM meta WHERE key = 'schema_version'",
        const <Object?>[],
      );
      expect(meta.single['value'], '1');
    });

    test('表名与列名保持 §4 的 snake_case', () async {
      final rows = await db.executor.runSelect(
        "SELECT name FROM pragma_table_info('book_chapter')",
        const <Object?>[],
      );
      expect(
        <String>[for (final row in rows) row['name']! as String],
        <String>['book_id', 'chapter', 'bytes', 'cached_at'],
      );

      final mediaColumns = await db.executor.runSelect(
        "SELECT name FROM pragma_table_info('media')",
        const <Object?>[],
      );
      expect(
        <String>[for (final row in mediaColumns) row['name']! as String],
        <String>['word_id', 'kind', 'rel_path', 'bytes', 'cached_at', 'last_used'],
      );
    });
  });

  group('dataset / word', () {
    test('词库元信息往返', () async {
      await store.upsertDataset(
        DatasetRow(
          id: datasetId,
          name: '公开词库',
          wordCount: 7298,
          chunkSize: 100,
          cefrTable: '["A1","A2","B1","B2","C1","C2"]',
          topics: '[["thinking"]]',
          license: 'CC BY 4.0',
          fetchedAt: 1764710400000,
        ),
      );
      final row = await store.dataset(datasetId);
      expect(row, isNotNull);
      expect(row!.id, datasetId);
      expect(row.wordCount, 7298);
      expect(row.chunkSize, 100);
      expect(row.cefrTable, '["A1","A2","B1","B2","C1","C2"]');
      expect(row.license, 'CC BY 4.0');
      expect(row.fetchedAt, 1764710400000);
      expect(await store.dataset('word-atlas-private'), isNull);
    });

    test('按等级过滤且按 ord 排序', () async {
      await store.putWords(datasetId, const <WordRow>[
        WordRow(id: 'beta', word: 'beta', zh: '贝塔', ipa: '/b/', cefr: 0, topic: 0, media: 0, ord: 3),
        WordRow(id: 'alpha', word: 'alpha', zh: '阿尔法', ipa: '/a/', cefr: 1, topic: 0, media: 0, ord: 2),
        WordRow(id: 'gamma', word: 'gamma', zh: '伽马', ipa: '/g/', cefr: 0, topic: 1, media: 3, ord: 9),
      ]);

      final all = await store.words(datasetId: datasetId);
      expect(<String>[for (final w in all) w.id], <String>['alpha', 'beta', 'gamma']);

      final a1 = await store.words(datasetId: datasetId, cefrLevels: <int>[0]);
      expect(<String>[for (final w in a1) w.id], <String>['beta', 'gamma']);
      expect(a1.every((w) => w.cefr == 0), isTrue);
      expect(a1.last.media, 3);

      final a2 = await store.words(datasetId: datasetId, cefrLevels: <int>[1]);
      expect(<String>[for (final w in a2) w.id], <String>['alpha']);

      expect(await store.words(datasetId: 'word-atlas-private'), isEmpty);
    });

    test('重复导入幂等', () async {
      const row = WordRow(
        id: 'alpha', word: 'alpha', zh: '阿尔法', ipa: '/a/', cefr: 0, topic: 0, media: 0, ord: 1,
      );
      await store.putWords(datasetId, const <WordRow>[row]);
      await store.putWords(datasetId, const <WordRow>[row]);
      expect((await store.words(datasetId: datasetId)).length, 1);
    });
  });

  group('entry', () {
    test('WordEntry.toJson 原文写入后逐字段等价读回', () async {
      final entry = sampleEntry();
      final payload = jsonEncode(entry.toJson());
      await store.putEntries(datasetId, 7, <String, String>{'library': payload});

      final back = await store.entryPayload(datasetId, 'library');
      expect(back, isNotNull);
      // 原文无损：写进去什么读出来就是什么。
      expect(back, payload);
      // 字段级等价：解码后与「原始 JSON 再编码再解码」的规范形态一致。
      expect(jsonDecode(back!), equals(jsonDecode(payload)));

      final decoded = WordEntry.fromJson(
        jsonDecode(back) as Map<String, dynamic>,
      );
      expect(decoded.id, entry.id);
      expect(decoded.w, entry.w);
      expect(decoded.uk, entry.uk);
      expect(decoded.us, entry.us);
      expect(decoded.senses.length, 2);
      expect(decoded.senses.first.pos, 'n.');
      expect(decoded.senses.last.zh, '藏书');
      expect(decoded.ex.single.en, 'I went to the library.');
      expect(decoded.ex.single.zh, '我去了图书馆。');
      expect(decoded.col, <String>['libraries']);
      expect(decoded.fam, <String>['librarian']);
      expect(decoded.syn, <String>['archive']);
      expect(decoded.ant, isEmpty);
      expect(decoded.tip, '重音在第一个音节');
      expect(decoded.cefr, 'A2');
      expect(decoded.topic, 'places');
      expect(decoded.note, '英音与美音的重音位置一致');
      expect(decoded.m, 7);
      expect(decoded.media?.img, endsWith('/atlas/img/library.webp'));

      expect(await store.entryPayload(datasetId, 'missing'), isNull);
    });

    test('同一 chunk 批量写入可覆盖旧正文', () async {
      await store.putEntries(datasetId, 0, <String, String>{
        'alpha': '{"id":"alpha"}',
        'beta': '{"id":"beta"}',
      });
      await store.putEntries(datasetId, 0, <String, String>{
        'alpha': '{"id":"alpha","tip":"new"}',
      });
      expect(await store.entryPayload(datasetId, 'alpha'), '{"id":"alpha","tip":"new"}');
      expect(await store.entryPayload(datasetId, 'beta'), '{"id":"beta"}');

      final byChunk = await db.executor.runSelect(
        'SELECT chunk, COUNT(*) AS n FROM entry WHERE dataset_id = ? GROUP BY chunk',
        <Object?>[datasetId],
      );
      expect(byChunk.single['chunk'], 0);
      expect(byChunk.single['n'], 2);
    });
  });

  group('media 登记与路径白名单', () {
    test('合法路径可登记并读回', () async {
      await store.registerMedia('library', MediaKind.img, 'media/img/library.webp', 18000, 1000);
      await store.registerMedia('library', MediaKind.uk, 'media/audio/uk/library.mp3', 9000, 1001);

      final img = await store.media('library', MediaKind.img);
      expect(img, isNotNull);
      expect(img!.relPath, 'media/img/library.webp');
      expect(img.bytes, 18000);
      expect(img.cachedAt, 1000);
      expect(img.lastUsed, 1000);

      final uk = await store.media('library', MediaKind.uk);
      expect(uk!.relPath, 'media/audio/uk/library.mp3');
      expect(await store.totalMediaBytes(), 27000);
      expect(await store.media('library', MediaKind.us), isNull);
    });

    test('越界 / 大写 / 绝对路径全部被拒', () async {
      const invalid = <String>[
        '../etc/passwd',
        '/abs/path.webp',
        'media/img/../../x.webp',
        'media/img/UP.webp',
        'media/img/library.png',
        r'media\img\library.webp',
      ];
      for (final path in invalid) {
        expect(
          OfflineCacheStore.isValidMediaPath(path),
          isFalse,
          reason: '应拒绝 $path',
        );
        await expectLater(
          store.registerMedia('library', MediaKind.img, path, 1, 1),
          throwsArgumentError,
          reason: 'registerMedia 应拒绝 $path',
        );
      }
      expect(await store.totalMediaBytes(), 0);
    });

    test('kind 与目录不一致时拒绝', () async {
      await expectLater(
        store.registerMedia('library', MediaKind.img, 'media/audio/uk/library.mp3', 1, 1),
        throwsArgumentError,
      );
      await expectLater(
        store.registerMedia('library', MediaKind.ex2, 'media/audio/ex/library.mp3', 1, 1),
        throwsArgumentError,
      );
    });

    test('重复登记同一 (word, kind) 覆盖而不重复计数', () async {
      await store.registerMedia('library', MediaKind.thumb, 'media/thumb/library.webp', 1000, 1);
      await store.registerMedia('library', MediaKind.thumb, 'media/thumb/library.webp', 1200, 5);
      expect(await store.totalMediaBytes(), 1200);
      expect((await store.media('library', MediaKind.thumb))!.lastUsed, 5);
    });
  });

  group('容量淘汰', () {
    test('按 last_used 升序淘汰，返回字节数与 rel_path', () async {
      await store.registerMedia('old', MediaKind.img, 'media/img/old.webp', 100, 1000);
      await store.registerMedia('mid', MediaKind.img, 'media/img/mid.webp', 200, 2000);
      await store.registerMedia('new', MediaKind.img, 'media/img/new.webp', 300, 3000);
      expect(await store.totalMediaBytes(), 600);

      final result = await store.evictToLimit(350);
      expect(result.bytesFreed, 300);
      expect(
        <String>[for (final row in result.removed) row.relPath],
        <String>['media/img/old.webp', 'media/img/mid.webp'],
      );
      expect(await store.totalMediaBytes(), 300);
      expect(await store.media('new', MediaKind.img), isNotNull);
      expect(await store.media('old', MediaKind.img), isNull);

      final noop = await store.evictToLimit(300);
      expect(noop.isEmpty, isTrue);
      expect(noop.bytesFreed, 0);
    });
  });

  group('授权红线', () {
    test('未授权时 putExtras 不写入，授权后可写入并可清除', () async {
      store.remoteEnabled = () => false;

      await expectLater(
        store.putExtras(ExtrasKind.paraphrase, '{"levels":[]}'),
        throwsStateError,
      );
      expect(await store.extrasPayload(ExtrasKind.paraphrase), isNull);
      final count = await db.executor.runSelect(
        "SELECT COUNT(*) AS n FROM meta WHERE key LIKE 'extras:%'",
        const <Object?>[],
      );
      expect(count.single['n'], 0);
      expect(await store.purgeExtrasIfUnauthorized(), 0);

      store.remoteEnabled = () => true;
      await store.putExtras(ExtrasKind.paraphrase, '{"levels":[]}');
      await store.putExtras(ExtrasKind.confusables, '{"pairs":[]}');
      expect(await store.extrasPayload(ExtrasKind.paraphrase), '{"levels":[]}');
      expect(await store.extrasPayload(ExtrasKind.confusables), '{"pairs":[]}');

      store.remoteEnabled = () => false;
      expect(await store.purgeExtrasIfUnauthorized(), 2);
      expect(await store.extrasPayload(ExtrasKind.paraphrase), isNull);
      expect(await store.extrasPayload(ExtrasKind.confusables), isNull);
    });
  });

  group('降级', () {
    test('DB 文件损坏时 DAO 抛出可捕获的明确异常', () async {
      final dir = await Directory.systemTemp.createTemp('word-atlas-offline-');
      final file = File('${dir.path}${Platform.pathSeparator}offline.sqlite');
      await file.writeAsBytes(
        List<int>.generate(4096, (int i) => 0x5A),
        flush: true,
      );

      final brokenDb = CacheDatabase(NativeDatabase(file));
      final brokenStore = OfflineCacheStore(brokenDb);
      Object? error;
      try {
        await brokenStore.totalMediaBytes();
      } on Object catch (e) {
        error = e;
      }
      expect(error, isNotNull, reason: '损坏文件不应静默返回空缓存');
      expect(error, isA<SqliteException>());

      try {
        await brokenStore.close();
      } on Object {
        // 关闭损坏连接也可能抛，忽略。
      }
      await dir.delete(recursive: true);
    });
  });

  group('维护', () {
    test('clear 清空数据但保留 schema', () async {
      await store.upsertDataset(
        DatasetRow(
          id: datasetId,
          name: '公开词库',
          wordCount: 1,
          chunkSize: 100,
          cefrTable: '[]',
          topics: '[]',
          fetchedAt: 1,
        ),
      );
      await store.putWords(datasetId, const <WordRow>[
        WordRow(id: 'alpha', word: 'alpha', zh: '阿尔法', ipa: '/a/', cefr: 0, topic: 0, media: 0, ord: 1),
      ]);
      await store.registerMedia('alpha', MediaKind.img, 'media/img/alpha.webp', 10, 1);

      await store.clear();

      expect(await store.dataset(datasetId), isNull);
      expect(await store.words(datasetId: datasetId), isEmpty);
      expect(await store.totalMediaBytes(), 0);
      expect(await db.userVersion(), 1);

      final tables = await db.executor.runSelect(
        "SELECT COUNT(*) AS n FROM sqlite_master WHERE type = 'table' "
        "AND name NOT LIKE 'sqlite_%'",
        const <Object?>[],
      );
      expect(tables.single['n'], 8);
    });
  });
}
