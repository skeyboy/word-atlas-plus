import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_learn/src/widgets/learn_intro_card.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

class _FakeSource implements AtlasSource {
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

Widget _app(WordEntry entry, VoidCallback onKnown) => ProviderScope(
      overrides: [atlasSourceProvider.overrideWithValue(_FakeSource())],
      child: TranslationProvider(
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: LearnIntroCard(
                word: const WordRef(
                  id: 'word',
                  word: 'word',
                  zh: '词',
                  ipa: '/fallback/',
                  cefr: 0,
                  topic: 0,
                  media: 0,
                  order: 0,
                ),
                entry: entry,
                onKnown: onKnown,
              ),
            ),
          ),
        ),
      ),
    );

void main() {
  testWidgets('UK/US 音标与发音按钮逐项对照，例句含 ex 与 ex2', (tester) async {
    var known = 0;
    final entry = WordEntry(
      id: 'word',
      w: 'word',
      uk: '/wɜːd/',
      us: '/wɝːd/',
      senses: const [],
      ex: const [
        Example(en: 'A daily example.', zh: '日常例句'),
        Example(en: 'An IELTS example.', zh: '雅思例句'),
      ],
      m: MediaFlag.uk | MediaFlag.us | MediaFlag.ex | MediaFlag.ex2,
    );
    await tester.pumpWidget(_app(entry, () => known++));
    await tester.pumpAndSettle();

    final uk = tester.widget<OutlinedButton>(
      find.byKey(const ValueKey<String>('pronunciation-uk')),
    );
    final us = tester.widget<OutlinedButton>(
      find.byKey(const ValueKey<String>('pronunciation-us')),
    );
    expect(uk.onPressed, isNotNull);
    expect(us.onPressed, isNotNull);
    expect(
      find.widgetWithText(OutlinedButton, 'UK  /wɜːd/'),
      findsOneWidget,
    );
    expect(
      find.widgetWithText(OutlinedButton, 'US  /wɝːd/'),
      findsOneWidget,
    );
    // 旧实现只显示一个裸 /ipa/，UK/US 无法与音标对照。
    expect(find.text('/fallback/'), findsNothing);
    expect(find.byKey(const ValueKey<String>('example-play-0')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('example-play-1')), findsOneWidget);

    await tester.tap(find.byType(FilledButton));
    expect(known, 1);
  });
}
