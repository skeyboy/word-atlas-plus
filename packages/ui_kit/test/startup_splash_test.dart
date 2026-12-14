import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

/// 启动页回归：倒计时数字与环形进度必须逐帧推进。
///
/// 真机录屏曾发现二者整段冻结（数字恒为 2、进度环不动），原因是 value/秒数
/// 在 `build()` 里算好后被 `AnimatedBuilder` 的闭包捕获，重建时不会重算。
void main() {
  Widget harness(Widget child, {Duration? duration}) {
    return ProviderScope(
      overrides: [
        if (duration != null) startupDurationProvider.overrideWithValue(duration),
      ],
      child: TranslationProvider(child: MaterialApp(home: child)),
    );
  }

  testWidgets('倒计时数字与环形进度随时间推进', (tester) async {
    var finished = 0;
    await tester.pumpWidget(
      harness(
        StartupSplashPage(onFinished: () => finished++),
        duration: const Duration(seconds: 2),
      ),
    );
    await tester.pump();
    expect(find.text('2'), findsOneWidget);

    // 推进 1.1s：剩余 0.9s，应显示 1，且环形进度过半。
    await tester.pump(const Duration(milliseconds: 1100));
    expect(find.text('1'), findsOneWidget, reason: '倒计时数字必须递减');
    final indicator = tester.widget<CircularProgressIndicator>(
      find.byType(CircularProgressIndicator),
    );
    expect(indicator.value, greaterThan(0.4), reason: '环形进度必须推进');

    // 走完倒计时回调一次，且不会重复回调。
    await tester.pump(const Duration(milliseconds: 1000));
    expect(finished, 1);
    await tester.pump(const Duration(milliseconds: 600));
    expect(finished, 1);
  });

  testWidgets('零时长（测试默认）首帧后立即回调一次', (tester) async {
    var finished = 0;
    await tester.pumpWidget(
      harness(StartupSplashPage(onFinished: () => finished++)),
    );
    await tester.pump();
    expect(finished, 1);
    await tester.pump(const Duration(milliseconds: 300));
    expect(finished, 1, reason: 'onFinished 必须幂等');
  });
}
