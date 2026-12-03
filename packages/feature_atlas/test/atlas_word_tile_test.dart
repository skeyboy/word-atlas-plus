import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_atlas/src/atlas_word_tile.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

/// 内存版 ProgressStore：AtlasWordTile 现为 ConsumerWidget，跟随
/// AppSettings.illus，测试需注入 store 与 classic 清单。
class _FakeProgressStore implements ProgressStore {
  _FakeProgressStore({AppSettings? settings})
    : settings = settings ?? const AppSettings();

  @override
  AppSettings settings;

  @override
  Progress progress = const Progress();

  @override
  Future<void> saveProgress(Progress progress) async {}

  @override
  Future<void> saveSettings(AppSettings value) async => settings = value;

  @override
  Future<void> clear() async {}

  @override
  String exportBackup() => '';

  @override
  String exportAllBackups() => '';

  @override
  bool importBackup(String json) => false;

  @override
  int importedDatasetCount() => 0;
}

/// 私有词库形态的假源（非 RemoteAtlasSource）：统一入口会透传其 URL。
class _FakeAtlasSource implements AtlasSource {
  @override
  String imageUrl(String id, {bool thumb = false}) =>
      'https://local.example/${thumb ? 'thumb' : 'img'}/$id.webp';

  @override
  Future<AtlasInfo> loadIndex() => throw UnimplementedError();

  @override
  Future<List<WordRef>> loadWordRefs() => throw UnimplementedError();

  @override
  Future<List<WordEntry>> loadChunk(int chunkIndex) =>
      throw UnimplementedError();

  @override
  String? audioUrl(String id, String kind, int mediaFlags) => null;
}

Widget _scope(Widget child) {
  final container = ProviderContainer(
    overrides: [
      progressStoreProvider.overrideWithValue(_FakeProgressStore()),
      atlasSourceProvider.overrideWithValue(_FakeAtlasSource()),
    ],
  );
  return UncontrolledProviderScope(container: container, child: child);
}

/// 与 atlas_page.dart `_scrollable` 的 GridView 配置保持一致：
/// 列数随宽度 2/3 切换，单元高度用 [AtlasWordTile.gridMainAxisExtent]
/// 按主题行高 × 文字缩放计算（atlas_page 也是这么算的）。
Widget _grid(
  double width,
  double height, {
  required String topicLabel,
  double textScale = 1.0,
  WordRef? wordRef,
}) {
  return _scope(
    MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData().copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: Builder(
          builder: (context) => Scaffold(
            body: SizedBox(
              width: width,
              height: height,
              child: GridView.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: width >= 1100 ? 3 : 2,
                  mainAxisExtent: AtlasWordTile.gridMainAxisExtent(
                    MediaQuery.textScalerOf(context),
                    Theme.of(context).textTheme,
                  ),
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                ),
                itemCount: 1,
                itemBuilder: (_, _) => AtlasWordTile(
                  ref:
                      wordRef ??
                      const WordRef(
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
        ),
      ),
    ),
  );
}

/// 超长话题名：修复前换行撑高卡片，在固定高度的网格单元里溢出。
const _longTopic = '人际关系与社交活动中的情感表达方式';

/// 三种典型设备宽度 × 两档系统文字缩放，逐档断言无异常。
const _sizes = [(390.0, 844.0, '窄屏手机'), (768.0, 1024.0, '平板'), (1280.0, 800.0, '桌面')];
const _scales = [(1.0, '默认字号'), (1.3, '放大字号'), (2.0, '无障碍上限字号')];

void main() {
  for (final (w, h, label) in _sizes) {
    for (final (scale, scaleLabel) in _scales) {
      testWidgets('网格卡片在$label（${w.round()}×${h.round()}）$scaleLabel不溢出',
          (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(w, h);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          _grid(w, h, topicLabel: _longTopic, textScale: scale),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('放大字号 + 长词形与长释义同样省略显示，不撑破卡片', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _grid(
        390,
        844,
        topicLabel: _longTopic,
        textScale: 1.3,
        wordRef: const WordRef(
          id: 'inconspicuousness',
          word: 'inconspicuousness',
          zh: '不显眼；不引人注意的性质与状态',
          ipa: '',
          cefr: 4,
          topic: 3,
          media: 1,
          order: 9,
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('gridMainAxisExtent 随文字缩放变大，且不小于默认值', (tester) async {
    late double base;
    late double scaled;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            base = AtlasWordTile.gridMainAxisExtent(
              TextScaler.noScaling,
              Theme.of(context).textTheme,
            );
            scaled = AtlasWordTile.gridMainAxisExtent(
              const TextScaler.linear(1.3),
              Theme.of(context).textTheme,
            );
            return const SizedBox();
          },
        ),
      ),
    );
    expect(scaled, greaterThan(base));
    // 默认字号下应容纳内容（88）并留余量，且不再贴着旧的 92 极限。
    expect(base, greaterThanOrEqualTo(92));
  });
}
