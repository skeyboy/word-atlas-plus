import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_ui_kit/src/widgets/audio_bar.dart';

/// 回归测试：AudioBar 的 Wrap 补齐 runSpacing（对齐 pronunciation_bar 先例）。
void main() {
  testWidgets('AudioBar 的 Wrap 同时设置 spacing 与 runSpacing', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AudioBar(
          entry: const WordEntry(
            id: 'library',
            w: 'library',
            uk: 'ˈlaɪbrəri',
            us: 'ˈlaɪbreri',
            senses: <Sense>[],
            ex: <Example>[],
          ),
          audioUrl: (_) => null,
        ),
      ),
    );
    await tester.pump();

    final wrap = tester.widget<Wrap>(find.byType(Wrap));
    expect(wrap.spacing, 8);
    expect(wrap.runSpacing, 8);
  });
}
