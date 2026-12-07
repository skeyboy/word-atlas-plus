import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_feature_galaxy/feature_galaxy.dart';
import 'package:word_atlas_localization/localization.dart';

Widget _app() => TranslationProvider(
      child: MaterialApp(
        home: Scaffold(
          body: ConstellationPanel(
            constellations: [
              for (var i = 0; i < 8; i++)
                Constellation(
                  topic: i,
                  name: '星座 $i',
                  total: 10,
                  learned: i,
                ),
            ],
            expanded: true,
            highlighted: false,
            onToggle: () {},
          ),
        ),
      ),
    );

void main() {
  testWidgets('展开后所有星座卡片可左右滑动查看', (tester) async {
    await tester.binding.setSurfaceSize(const Size(600, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    const strip = PageStorageKey('constellation-card-strip');
    expect(find.byKey(strip), findsOneWidget);
    expect(find.byType(Scrollbar), findsOneWidget);
    expect(find.byIcon(Icons.compare_arrows_rounded), findsOneWidget);

    final scrollable = tester.state<ScrollableState>(find.byType(Scrollable));
    expect(scrollable.position.pixels, 0);
    // 末尾星座初始不在视口内（懒加载），必须能左右滑到。
    expect(find.text('星座 7'), findsNothing);
    await tester.drag(find.byKey(strip), const Offset(-1400, 0));
    await tester.pumpAndSettle();
    expect(scrollable.position.pixels, greaterThan(0));
    expect(find.text('星座 7'), findsOneWidget);
  });
}
