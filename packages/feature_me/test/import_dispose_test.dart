import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_me/src/me_controller.dart';
import 'package:word_atlas_feature_me/src/settings/data_section.dart';
import 'package:word_atlas_feature_me/src/settings/settings_format.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

/// 文件选择器返回值可延后到页面 dispose 之后再投递，
/// 用于覆盖「系统文件选择器期间 App 进后台 / 页面被 pop」。
class _DeferredPicker implements BackupFilePicker {
  final Completer<String?> completer = Completer<String?>();

  @override
  Future<String?> pickJson() => completer.future;

  @override
  Future<bool> saveJson(String content, String name) async => true;
}

class _FakeStore implements ProgressStore {
  @override
  Progress progress = const Progress();

  @override
  AppSettings settings = const AppSettings();

  @override
  Future<void> saveProgress(Progress value) async => progress = value;

  @override
  Future<void> saveSettings(AppSettings value) async => settings = value;

  @override
  Future<void> clear() async {}

  @override
  String exportBackup() => '{}';

  @override
  String exportAllBackups() => '{}';

  @override
  bool importBackup(String json) => false;

  @override
  int importedDatasetCount() => 0;
}

Future<void> _pumpDataSection(WidgetTester tester, _DeferredPicker picker) async {
  await appLocator.reset();
  appLocator.registerLazySingleton<BackupFilePicker>(() => picker);
  final container = ProviderContainer(
    overrides: [progressStoreProvider.overrideWithValue(_FakeStore())],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TranslationProvider(
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: DataSection()),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.tap(find.widgetWithText(ListTile, t.me.import));
  await tester.pump();

  // 文件选择器仍挂起时页面被 pop / 卸载。
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}

void main() {
  late List<FlutterErrorDetails> errors;
  late FlutterExceptionHandler? previousOnError;

  setUp(() {
    errors = <FlutterErrorDetails>[];
    previousOnError = FlutterError.onError;
    FlutterError.onError = (details) => errors.add(details);
    addTearDown(() => FlutterError.onError = previousOnError);
  });

  testWidgets('导入选择器返回过大文件后页面已 dispose：不抛 FlutterError',
      (tester) async {
    final picker = _DeferredPicker();
    await _pumpDataSection(tester, picker);

    // 超过 30 MiB 的 ASCII 内容，命中 backupTooLarge 分支。
    final oversized = 'x' * (backupMaxBytes + 1);
    await tester.runAsync(() async {
      picker.completer.complete(oversized);
      await Future<void>.delayed(const Duration(milliseconds: 10));
    });
    await tester.pump();

    expect(errors, isEmpty, reason: 'unmounted context 上不得调用 SnackBar');
    expect(tester.takeException(), isNull);
  });

  testWidgets('导入选择器抛异常后页面已 dispose：catch 分支不抛 FlutterError',
      (tester) async {
    final picker = _DeferredPicker();
    await _pumpDataSection(tester, picker);

    await tester.runAsync(() async {
      picker.completer.completeError(StateError('模拟文件读取失败'));
      await Future<void>.delayed(const Duration(milliseconds: 10));
    });
    await tester.pump();

    expect(errors, isEmpty, reason: 'unmounted context 上不得调用 SnackBar');
    expect(tester.takeException(), isNull);
  });
}
