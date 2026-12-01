import 'dart:convert';

import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_network/network.dart';

class _FakeWordbookStore implements WordbookStore {
  _FakeWordbookStore(this.content);

  String? content;
  int reads = 0;

  @override
  Future<String?> read() async {
    reads++;
    return content;
  }

  @override
  Future<void> write(String json) async => content = json;

  @override
  Future<void> clear() async => content = null;
}

String _json(List<Map<String, dynamic>> words) =>
    jsonEncode(<String, dynamic>{'name': '本地词库', 'words': words});

void main() {
  test('loadIndex / loadWordRefs / loadChunk 从词库派生', () async {
    final store = _FakeWordbookStore(_json([
      {
        'id': 'apple',
        'w': 'apple',
        'zh': '苹果',
        'cefr': 'A2',
        'topic': 'food',
        'senses': [
          {'pos': 'n.', 'zh': '苹果', 'en': 'a fruit'},
        ],
        'ex': [
          {'en': 'An apple a day.', 'zh': '一天一苹果。'},
        ],
      },
      {'w': 'run', 'topic': 'sport'},
    ]));
    final source = LocalAtlasSource(store);

    final info = await source.loadIndex();
    expect(info.name, '本地词库');
    expect(info.count, 2);
    expect(info.examples, 1);
    expect(info.chunk, LocalAtlasSource.chunkSize);
    expect(info.topics, [
      ['food', 'food'],
      ['sport', 'sport'],
    ]);

    final refs = await source.loadWordRefs();
    expect(refs, hasLength(2));
    expect(refs.first.id, 'apple');
    expect(refs.first.word, 'apple');
    expect(refs.first.cefr, 1);
    expect(refs.last.id, 'local-2');
    expect(refs.last.topic, 1);

    final entries = await source.loadChunk(0);
    expect(entries, hasLength(2));
    expect(entries.first.senses.first.en, 'a fruit');
    expect(entries.first.ex.first.zh, '一天一苹果。');
  });

  test('分块按 100 切分，越界块为空', () async {
    final words = <Map<String, dynamic>>[
      for (var i = 0; i < 105; i++) {'w': 'word$i'},
    ];
    final source = LocalAtlasSource(_FakeWordbookStore(_json(words)));

    expect(await source.loadChunk(0), hasLength(100));
    final second = await source.loadChunk(1);
    expect(second, hasLength(5));
    expect(second.first.w, 'word100');
    expect(await source.loadChunk(2), isEmpty);
  });

  test('空库或非法 JSON 抛 StateError', () async {
    final empty = LocalAtlasSource(_FakeWordbookStore(null));
    await expectLater(empty.loadIndex(), throwsStateError);

    final broken = LocalAtlasSource(_FakeWordbookStore('not-json'));
    await expectLater(broken.loadWordRefs(), throwsStateError);
  });

  test('imageUrl 优先词条图片，否则回落公开静态地址；audioUrl 为 null', () async {
    const img = 'https://cdn.example.com/run.webp';
    final source = LocalAtlasSource(_FakeWordbookStore(_json([
      {'id': 'run', 'w': 'run', 'img': img},
      {'id': 'jump', 'w': 'jump'},
    ])));
    await source.loadIndex();

    expect(source.imageUrl('run'), img);
    expect(source.imageUrl('run', thumb: true), img);
    expect(source.imageUrl('jump'),
        RemoteAtlasSource.imageUrlStatic('jump'));
    expect(source.imageUrl('missing'),
        RemoteAtlasSource.imageUrlStatic('missing'));
    expect(source.audioUrl('run', 'uk', MediaFlag.uk), isNull);
  });

  test('invalidate 后重新读取本地词库', () async {
    final store = _FakeWordbookStore(_json([
      {'id': 'a', 'w': 'apple'},
    ]));
    final source = LocalAtlasSource(store);

    expect((await source.loadIndex()).count, 1);
    expect(store.reads, 1);

    await source.loadIndex();
    expect(store.reads, 1, reason: '缓存命中不应再次读取');

    store.content = _json([
      {'id': 'a', 'w': 'apple'},
      {'id': 'b', 'w': 'banana'},
    ]);
    await source.invalidate();

    expect((await source.loadIndex()).count, 2);
    expect(store.reads, 2);
  });
}
