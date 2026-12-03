import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_atlas/src/atlas_word_tile.dart';

/// 与 atlas_page.dart `_scrollable` 的 GridView 配置保持一致（见回报）：
/// 网格列数随宽度 2/3 切换，`mainAxisExtent: 92` 固定单元高度。
/// 本测试不 import atlas_page（该文件另有未提交改动，当只读）。
Widget _grid(double width, double height, {required String topicLabel}) {
  return MaterialApp(
    home: Scaffold(
      body: SizedBox(
        width: width,
        height: height,
        child: GridView.builder(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: width >= 1100 ? 3 : 2,
            mainAxisExtent: 92,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
          ),
          itemCount: 1,
          itemBuilder: (_, _) => AtlasWordTile(
            ref: const WordRef(
              id: 'library',
              word: 'library',
              zh: '图书馆；藏书',
              ipa: 'ˈlaɪbrəri',
              cefr: 2,
              topic: 0,
              media: 1,
              order: 0,
            ),
            levelLabel: 'B1',
            topicLabel: topicLabel,
            onTap: () {},
          ),
        ),
      ),
    ),
  );
}

/// 超长话题名：修复前第三行文字换行撑高卡片，在固定 92 高的单元里溢出。
const _longTopic = '人际关系与社交活动中的情感表达方式';

void main() {
  testWidgets('网格卡片在窄屏手机（390×844）不溢出', (tester) async {
    await tester.pumpWidget(_grid(390, 844, topicLabel: _longTopic));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('网格卡片在平板（768×1024）不溢出', (tester) async {
    await tester.pumpWidget(_grid(768, 1024, topicLabel: _longTopic));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('网格卡片在桌面（1280×800）不溢出', (tester) async {
    await tester.pumpWidget(_grid(1280, 800, topicLabel: _longTopic));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('长词形与长释义同样省略显示，不撑破卡片', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 390,
            height: 844,
            child: GridView.builder(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisExtent: 92,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
              ),
              itemCount: 1,
              itemBuilder: (_, _) => AtlasWordTile(
                ref: const WordRef(
                  id: 'inconspicuousness',
                  word: 'inconspicuousness',
                  zh: '不显眼；不引人注意的性质与状态',
                  ipa: '',
                  cefr: 4,
                  topic: 3,
                  media: 1,
                  order: 9,
                ),
                levelLabel: 'C1',
                topicLabel: _longTopic,
                onTap: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
