import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_atlas/feature_atlas.dart'
    show WordDetailContent;
import 'package:word_atlas_feature_today/src/widgets/wotd_card.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

class _FakeSource implements AtlasSource {
  static const word = WordRef(
    id: 'word',
    word: 'word',
    zh: '词',
    ipa: '/wɜːd/',
    cefr: 0,
    topic: 0,
    media: 30,
    order: 0,
  );

  static const entry = WordEntry(
    id: 'word',
    w: 'word',
    uk: '/wɜːd/',
    us: '/wɝːd/',
    senses: [],
    ex: [
      Example(en: 'A daily example.', zh: '日常例句'),
      Example(en: 'An IELTS example.', zh: '雅思例句'),
    ],
    m: MediaFlag.uk | MediaFlag.us | MediaFlag.ex | MediaFlag.ex2,
  );

  @override
  Future<AtlasInfo> loadIndex() async => const AtlasInfo(
        id: 'test',
        name: 'test',
        count: 1,
        examples: 2,
        illustrated: 0,
        chunk: 100,
        topics: [
          ['topic', 'Topic'],
        ],
        cefr: ['B1'],
      );

  @override
  Future<List<WordRef>> loadWordRefs() async => const [word];

  @override
  Future<List<WordEntry>> loadChunk(int chunkIndex) async => const [entry];

  @override
  String imageUrl(String id, {bool thumb = false}) => 'https://test.local/$id';

  @override
  String? audioUrl(String id, String kind, int mediaFlags) {
    final bit = switch (kind) {
      'uk' => MediaFlag.uk,
      'us' => MediaFlag.us,
      'ex' => MediaFlag.ex,
      'ex2' => MediaFlag.ex2,
      _ => 0,
    };
    return bit != 0 && (mediaFlags & bit) != 0
        ? 'https://test.local/$kind/$id.mp3'
        : null;
  }
}

Widget _app() => ProviderScope(
      overrides: [atlasSourceProvider.overrideWithValue(_FakeSource())],
      child: TranslationProvider(
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: WordOfDayCard(word: _FakeSource.word, chunkSize: 100),
            ),
          ),
        ),
      ),
    );

void main() {
  testWidgets('例句与逐句播放展示；点词开详情，点其它区域不再跳图鉴', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey<String>('wotd-examples')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('example-play-0')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('example-play-1')), findsOneWidget);

    // 卡片非词区域不再整卡绑定跳转。
    await tester.tap(find.text('词'));
    await tester.pumpAndSettle();
    expect(find.byType(WordDetailContent), findsNothing);

    await tester.tap(find.byKey(const ValueKey<String>('wotd-word')));
    await tester.pumpAndSettle();
    expect(find.byType(WordDetailContent), findsOneWidget);
  });
}
