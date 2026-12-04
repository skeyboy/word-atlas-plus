import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_practice/feature_practice.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

class _DismissStore implements ProgressStore {
  @override
  Progress progress = const Progress();

  @override
  AppSettings get settings => const AppSettings();

  @override
  Future<void> saveProgress(Progress value) async => progress = value;

  @override
  Future<void> saveSettings(AppSettings value) async {}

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

class _DismissParaphraseSource implements ParaphraseSource {
  @override
  Future<List<ParaphraseLevel>> load() async => const <ParaphraseLevel>[];

  @override
  void invalidate() {}
}

class _DismissConfusableSource implements ConfusableSource {
  @override
  Future<List<ConfusableGroup>> load() async => const <ConfusableGroup>[];

  @override
  void invalidate() {}
}

Future<void> _pumpNarrowEntries(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(() => tester.view.reset());

  final container = ProviderContainer(
    overrides: [
      progressStoreProvider.overrideWithValue(_DismissStore()),
      paraphraseSourceProvider.overrideWithValue(_DismissParaphraseSource()),
      confusableSourceProvider.overrideWithValue(_DismissConfusableSource()),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TranslationProvider(
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: SpecialtyEntryButtons()),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

String _readSheetSource() {
  final relatives = <String>[
    'lib/src/specialty_sheet.dart',
    'packages/feature_practice/lib/src/specialty_sheet.dart',
    '../feature_practice/lib/src/specialty_sheet.dart',
  ];
  var dir = Directory.current;
  for (var i = 0; i < 8; i++) {
    for (final rel in relatives) {
      final file = File('${dir.path}/$rel');
      if (file.existsSync()) return file.readAsStringSync();
    }
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  throw StateError('找不到 specialty_sheet.dart（cwd=${Directory.current.path}）');
}

void main() {
  testWidgets('窄屏抽屉下滑与点击遮罩都不关闭，保留关闭按钮与系统返回', (tester) async {
    await _pumpNarrowEntries(tester);

    await tester.tap(
      find.widgetWithText(OutlinedButton, t.practice.synonymEntry),
    );
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.byType(Dialog), findsNothing);

    // 下滑手势：移动端误关会丢失整轮页内作答。
    await tester.drag(find.byType(BottomSheet), const Offset(0, 600));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);

    // 点击遮罩同样不应关闭。
    await tester.tapAt(const Offset(8, 8));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);

    // 右上角关闭按钮仍可用。
    await tester.tap(find.byTooltip(t.common.close));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);

    // 移动端系统返回走 platform popRoute，不受 barrierDismissible 影响。
    await tester.tap(
      find.widgetWithText(OutlinedButton, t.practice.confusableEntry),
    );
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('源码断言：贴底抽屉明确禁用拖拽与遮罩关闭，PC Dialog 不受影响', () {
    final src = _readSheetSource();
    final sheetStart = src.indexOf('showModalBottomSheet');
    final sheetEnd = src.indexOf('showDialog');
    expect(sheetStart, greaterThanOrEqualTo(0));
    expect(sheetEnd, greaterThan(sheetStart));

    final sheet = src.substring(sheetStart, sheetEnd);
    expect(sheet, contains('isDismissible: false'));
    expect(sheet, contains('enableDrag: false'));
    // 右上角关闭按钮在 _SpecialtySurface 中，仍走 Navigator.pop。
    expect(src, contains('Navigator.of(context).pop()'));

    final dialog = src.substring(sheetEnd);
    expect(dialog, contains('barrierDismissible: true'));
  });
}
