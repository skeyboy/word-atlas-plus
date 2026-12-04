// 星图 widget 级手势测试：滚轮缩放锚点、双指平移、双击回全景，
// 以及「缩放/平移后点击命中仍落在同一颗星」的端到端证明。
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_feature_galaxy/feature_galaxy.dart';
import 'package:word_atlas_feature_galaxy/src/galaxy_gesture.dart';
import 'package:word_atlas_localization/localization.dart';

/// 固定星图状态：不访问网络与磁盘。
class _FakeGalaxy extends GalaxyController {
  _FakeGalaxy(this.fixture);

  final GalaxyState fixture;

  @override
  Future<GalaxyState> build() async => fixture;
}

Star _star(String id, String word, double x, double y) => Star(
  id: id,
  word: word,
  zh: word,
  x: x,
  y: y,
  topic: 0,
  status: StarStatus.learning,
);

GalaxyState _state(List<Star> stars) => GalaxyState(
  stars: stars,
  topics: const <TopicStat>[],
  total: stars.length,
  learned: stars.length,
  mastered: 0,
  masteryRate: 0,
);

/// 单星图片：alpha 在 (0.7, 0.7)，bravo 在 (0.3, 0.3)，双星布局用于区分命中。
GalaxyState _twoStars() =>
    _state([_star('a', 'alpha', 0.7, 0.7), _star('b', 'bravo', 0.3, 0.3)]);

Widget _app(GalaxyState state, {ValueChanged<String>? onWordTap}) =>
    UncontrolledProviderScope(
      container: ProviderContainer(
        overrides: [
          galaxyControllerProvider.overrideWith(() => _FakeGalaxy(state)),
        ],
      ),
      child: TranslationProvider(
        child: MaterialApp(
          home: Scaffold(
            body: GalaxyView(
              showStats: false,
              showHud: false,
              onWordTap: onWordTap,
            ),
          ),
        ),
      ),
    );

/// 画布区域：Column 里画布在星座面板之上，面板 padding.top = 10。
Rect _canvasRect(WidgetTester tester) {
  final view = tester.getRect(find.byType(GalaxyView));
  final panel = tester.getRect(find.byType(ConstellationPanel));
  return Rect.fromLTRB(view.left, view.top, view.right, panel.top - 10);
}

/// 归一化星点 → 画布本地坐标。
Offset _starLocal(Rect canvas, double x, double y) =>
    Offset(x * canvas.width, y * canvas.height);

/// 正向变换（与 painter / screenToCanvas 互逆）：屏幕 = 中心 + pan + R·s·(p - 中心)。
Offset _apply(GalaxyTransform tr, Rect canvas, Offset local) {
  final c = canvas.size.center(Offset.zero);
  final dx = local.dx - c.dx;
  final dy = local.dy - c.dy;
  final cos = math.cos(tr.rotation);
  final sin = math.sin(tr.rotation);
  return c +
      Offset(tr.panX, tr.panY) +
      Offset(
        tr.scale * (dx * cos - dy * sin),
        tr.scale * (dx * sin + dy * cos),
      );
}

Future<void> _pumpGalaxy(WidgetTester tester, Widget app) async {
  await tester.pumpWidget(app);
  // 呼吸动画是无限循环，不能用 pumpAndSettle。
  await tester.pump();
  await tester.pump();
}

Future<void> _tapAt(WidgetTester tester, Offset global) async {
  await tester.tapAt(global);
  await tester.pump();
}

Finder _selectedBanner(String word) => find.textContaining(word);

void main() {
  testWidgets('滚轮在光标处缩放：光标下的星仍命中，远处的星随缩放移位', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(900, 900);
    addTearDown(tester.view.reset);
    String? tapped;
    await _pumpGalaxy(
      tester,
      _app(_twoStars(), onWordTap: (id) => tapped = id),
    );

    final canvas = _canvasRect(tester);
    final origin = canvas.topLeft;
    final alphaAt = origin + _starLocal(canvas, 0.7, 0.7);
    final bravoAt = origin + _starLocal(canvas, 0.3, 0.3);

    // 缩放前：点 alpha 命中。
    await _tapAt(tester, alphaAt);
    expect(_selectedBanner('alpha'), findsOneWidget);
    expect(tapped, isNull);

    // 在 alpha 的光标位置滚轮放大：alpha 是锚点，应原地不动。
    final scroll = TestPointer(21, PointerDeviceKind.mouse);
    scroll.hover(alphaAt);
    await tester.sendEventToBinding(scroll.scroll(const Offset(0, -120)));
    await tester.pump();

    final expected = GalaxyTransform.identity.zoomedByWheel(
      -120,
      focalDx: _starLocal(canvas, 0.7, 0.7).dx - canvas.width / 2,
      focalDy: _starLocal(canvas, 0.7, 0.7).dy - canvas.height / 2,
    );
    expect(expected.scale, greaterThan(1.1), reason: '一次滚轮应真实放大');

    // 锚点不变：光标处再点一次仍是 alpha（两段式点击的第二段触发词卡）。
    await _tapAt(tester, alphaAt);
    expect(tapped, 'a');
    tapped = null;

    // 非锚点的 bravo 被变换挪走，原位置不再命中。
    await _tapAt(tester, bravoAt);
    expect(_selectedBanner('bravo'), findsNothing);
    expect(tapped, isNull);

    // 用同一变换算出的 bravo 新位置能命中（证明命中随变换联动）。
    final bravoNow =
        origin + _apply(expected, canvas, _starLocal(canvas, 0.3, 0.3));
    await _tapAt(tester, bravoNow);
    expect(_selectedBanner('bravo'), findsOneWidget);
  });

  testWidgets('触控板捏合与双指拖动（PointerPanZoom）同样驱动缩放和平移', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(900, 900);
    addTearDown(tester.view.reset);
    String? tapped;
    await _pumpGalaxy(
      tester,
      _app(_twoStars(), onWordTap: (id) => tapped = id),
    );

    final canvas = _canvasRect(tester);
    final origin = canvas.topLeft;
    final alphaAt = origin + _starLocal(canvas, 0.7, 0.7);

    // 触控板捏合到 1.8×，锚点在 alpha 上。
    final pad = TestPointer(51, PointerDeviceKind.trackpad);
    await tester.sendEventToBinding(pad.panZoomStart(alphaAt));
    await tester.sendEventToBinding(pad.panZoomUpdate(alphaAt, scale: 1.8));
    await tester.sendEventToBinding(pad.panZoomEnd());
    await tester.pump();

    // 锚点不动：alpha 仍在原位置命中。
    await _tapAt(tester, alphaAt);
    expect(_selectedBanner('alpha'), findsOneWidget);
    expect(tapped, isNull);

    // 清掉选中，再用触控板双指拖动平移 (30, 20)。
    await _tapAt(tester, origin + const Offset(60, 60));
    expect(_selectedBanner('alpha'), findsNothing);
    final blank = origin + const Offset(60, 60);
    await tester.sendEventToBinding(pad.panZoomStart(blank));
    await tester.sendEventToBinding(
      pad.panZoomUpdate(
        blank + const Offset(30, 20),
        pan: const Offset(30, 20),
      ),
    );
    await tester.sendEventToBinding(pad.panZoomEnd());
    await tester.pump();

    await _tapAt(tester, alphaAt + const Offset(30, 20));
    expect(_selectedBanner('alpha'), findsOneWidget);
  });

  testWidgets('双指同向拖动平移视图，原位置失效、新位置命中', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(900, 900);
    addTearDown(tester.view.reset);
    String? tapped;
    await _pumpGalaxy(
      tester,
      _app(
        _state([_star('a', 'alpha', 0.5, 0.5)]),
        onWordTap: (id) => tapped = id,
      ),
    );

    final canvas = _canvasRect(tester);
    final origin = canvas.topLeft;
    final at = origin + _starLocal(canvas, 0.5, 0.5);

    // 两指相距 300px，同时右移 40、下移 30。
    final g1 = await tester.startGesture(at - const Offset(150, 0));
    final g2 = await tester.startGesture(at + const Offset(150, 0));
    await g1.moveBy(const Offset(40, 30));
    await g2.moveBy(const Offset(40, 30));
    await g1.up();
    await g2.up();
    await tester.pump();

    // 原位置不再命中。
    await _tapAt(tester, at);
    expect(_selectedBanner('alpha'), findsNothing);

    // 平移 (40,30) 后的位置命中。
    await _tapAt(tester, at + const Offset(40, 30));
    expect(_selectedBanner('alpha'), findsOneWidget);
    expect(tapped, isNull);
  });

  testWidgets('双击空白回到全景：缩放平移被复位，原位置重新命中', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(900, 900);
    addTearDown(tester.view.reset);
    await _pumpGalaxy(tester, _app(_twoStars()));

    final canvas = _canvasRect(tester);
    final origin = canvas.topLeft;
    final alphaAt = origin + _starLocal(canvas, 0.7, 0.7);
    final bravoAt = origin + _starLocal(canvas, 0.3, 0.3);
    // 远离两颗星的空白处。
    final blank = origin + const Offset(60, 60);

    final scroll = TestPointer(31, PointerDeviceKind.mouse);
    scroll.hover(alphaAt);
    await tester.sendEventToBinding(scroll.scroll(const Offset(0, -180)));
    await tester.pump();

    // 复位前 bravo 已移位。
    await _tapAt(tester, bravoAt);
    expect(_selectedBanner('bravo'), findsNothing);

    // 双击空白 → 回到全景。
    await _tapAt(tester, blank);
    await tester.pump(const Duration(milliseconds: 80));
    await _tapAt(tester, blank);
    await tester.pump();

    await _tapAt(tester, bravoAt);
    expect(_selectedBanner('bravo'), findsOneWidget);
  });

  testWidgets('单指轻点仍是点击，超过阈值才是拖拽旋转', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(900, 900);
    addTearDown(tester.view.reset);
    await _pumpGalaxy(tester, _app(_state([_star('a', 'alpha', 0.5, 0.5)])));

    final canvas = _canvasRect(tester);
    final origin = canvas.topLeft;
    final at = origin + _starLocal(canvas, 0.5, 0.5);

    // 轻点（位移 2px，低于阈值 6px）→ 选中。
    final tap = await tester.startGesture(at);
    await tap.moveBy(const Offset(2, 0));
    await tap.up();
    await tester.pump();
    expect(_selectedBanner('alpha'), findsOneWidget);

    // 拖拽 120px → 旋转，抬起不触发点击，也不清除选中。
    final drag = await tester.startGesture(at + const Offset(0, 100));
    await drag.moveBy(const Offset(120, 0));
    await drag.up();
    await tester.pump();
    expect(_selectedBanner('alpha'), findsOneWidget);
  });
}
