import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_atlas/feature_atlas.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

class _FakeSource implements AtlasSource {
  @override
  Future<AtlasInfo> loadIndex() async => const AtlasInfo(
        id: 'test',
        name: 'test',
        count: 1,
        examples: 3,
        illustrated: 0,
        chunk: 100,
        topics: [
          ['topic', 'Topic'],
        ],
        cefr: ['B1'],
      );

  @override
  Future<List<WordRef>> loadWordRefs() async => const [
        WordRef(
          id: 'word',
          word: 'word',
          zh: '词',
          ipa: '/wɜːd/',
          cefr: 0,
          topic: 0,
          media: 0,
          order: 0,
        ),
      ];

  @override
  Future<List<WordEntry>> loadChunk(int chunkIndex) async => const [];

  @override
  String imageUrl(String id, {bool thumb = false}) => 'https://test.local/$id';

  @override
  String? audioUrl(String id, String kind, int mediaFlags) {
    final bit = switch (kind) {
      'ex' => MediaFlag.ex,
      'ex2' => MediaFlag.ex2,
      _ => 0,
    };
    return bit != 0 && (mediaFlags & bit) != 0
        ? 'https://test.local/$kind/$id.mp3'
        : null;
  }
}

Widget _app(WordEntry entry) => ProviderScope(
      overrides: [atlasSourceProvider.overrideWithValue(_FakeSource())],
      child: TranslationProvider(
        child: MaterialApp(
          home: Scaffold(body: ExampleSentences(entry: entry)),
        ),
      ),
    );

void main() {
  test('例句录音位：第 1 条 ex、第 2 条 ex2，其余无录音', () {
    expect(exampleAudioKind(0), 'ex');
    expect(exampleAudioKind(1), 'ex2');
    expect(exampleAudioKind(2), isNull);
  });

  testWidgets('两条例句各带播放按钮，第三条例句不渲染空按钮', (tester) async {
    final entry = WordEntry(
      id: 'word',
      w: 'word',
      uk: '/wɜːd/',
      us: '/wɝːd/',
      senses: const [],
      ex: const [
        Example(en: 'A daily example.', zh: '日常例句'),
        Example(en: 'An IELTS example.', zh: '雅思例句'),
        Example(en: 'A third example.', zh: '第三句'),
      ],
      m: MediaFlag.ex | MediaFlag.ex2,
    );
    await tester.pumpWidget(_app(entry));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey<String>('example-play-0')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('example-play-1')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('example-play-2')), findsNothing);
    expect(find.textContaining('A daily example.'), findsOneWidget);
    expect(find.textContaining('An IELTS example.'), findsOneWidget);
  });

  testWidgets('整句不响应点击：播放手势只在按钮上，例句文本外层无 GestureDetector', (tester) async {
    final entry = WordEntry(
      id: 'word',
      w: 'word',
      uk: '/wɜːd/',
      us: '/wɝːd/',
      senses: const [],
      ex: const [
        Example(en: 'A daily example.', zh: '日常例句'),
      ],
      m: MediaFlag.ex,
    );
    await tester.pumpWidget(_app(entry));
    await tester.pumpAndSettle();

    final text = find.byKey(const ValueKey<String>('example-text-0'));
    expect(text, findsOneWidget);
    // 整句点击播放已移除：文本本身不包播放手势，只有右侧按钮可播。
    expect(
      find.ancestor(of: text, matching: find.byType(GestureDetector)),
      findsNothing,
      reason: '点击例句内容不应触发语音播放，播放只由播放按钮发起',
    );
  });
}
