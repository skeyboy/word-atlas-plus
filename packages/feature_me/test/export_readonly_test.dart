import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:word_atlas_feature_me/src/me_controller.dart';
import 'package:word_atlas_feature_me/src/settings/data_section.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_storage/storage.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

const String _openKey = 'word-atlas:v2:word-atlas-open';
const String _privateKey = 'word-atlas:v2:word-atlas-private';

const String _v3Raw = '{"version":3,"datasetId":"word-atlas-open",'
    '"cards":{"apple":{"due":1000,"seen":3}},"futureField":{"a":[1,2,3]}}';
const String _malformedRaw = '{"version":"3","datasetId":"word-atlas-open",'
    '"cards":{"apple":{"due":1000,"seen":3}}}';
const String _openV2Raw = '{"version":2,"datasetId":"word-atlas-open",'
    '"cards":{"apple":{"due":1000,"seen":7}}}';

/// 记录调用次数与内容的假文件选择器：saveJson 的返回值模拟保存成功/取消。
class _FakePicker implements BackupFilePicker {
  _FakePicker({this.result = true});

  bool result;
  int calls = 0;
  String? lastContent;
  String? lastName;

  @override
  Future<String?> pickJson() async => null;

  @override
  Future<bool> saveJson(String content, String name) async {
    calls++;
    lastContent = content;
    lastName = name;
    return result;
  }
}

Future<LocalProgressStore> _storeWith(Map<String, Object> values) async {
  SharedPreferences.setMockInitialValues(values);
  final store = LocalProgressStore();
  await store.initialize();
  return store;
}

Future<void> _pumpDataSection(
  WidgetTester tester,
  LocalProgressStore store,
  _FakePicker picker,
) async {
  await appLocator.reset();
  appLocator.registerLazySingleton<BackupFilePicker>(() => picker);
  final container = ProviderContainer(
    overrides: [progressStoreProvider.overrideWithValue(store)],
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
}

Future<void> _tapExport(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(ListTile, t.me.export));
  await tester.pumpAndSettle();
}

Future<void> _tapExportAll(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(ListTile, t.me.exportAll));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('newerVersion 只读：单库导出被拒绝，不调 picker 且不提示已保存',
      (tester) async {
    final store = await _storeWith(<String, Object>{_openKey: _v3Raw});
    final picker = _FakePicker();
    await _pumpDataSection(tester, store, picker);

    await _tapExport(tester);

    expect(picker.calls, 0, reason: '只读时绝不打开文件保存对话框');
    expect(find.text(t.me.backupReadOnlyExportDetail), findsOneWidget);
    expect(find.text(t.me.backupSaved), findsNothing);
  });

  testWidgets('malformed 只读：单库导出同样被拒绝', (tester) async {
    final store = await _storeWith(<String, Object>{_openKey: _malformedRaw});
    final picker = _FakePicker();
    await _pumpDataSection(tester, store, picker);

    await _tapExport(tester);

    expect(picker.calls, 0);
    expect(find.text(t.me.backupReadOnlyExportDetail), findsOneWidget);
    expect(find.text(t.me.backupSaved), findsNothing);
  });

  testWidgets('只读导出被拒后磁盘原文逐字节不变', (tester) async {
    final store = await _storeWith(<String, Object>{_openKey: _v3Raw});
    final picker = _FakePicker();
    await _pumpDataSection(tester, store, picker);

    await _tapExport(tester);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(_openKey), _v3Raw);
    expect(picker.lastContent, isNull);
  });

  testWidgets('取消保存：picker 返回 false 时不提示备份已保存', (tester) async {
    final store = await _storeWith(<String, Object>{_openKey: _openV2Raw});
    final picker = _FakePicker(result: false);
    await _pumpDataSection(tester, store, picker);

    await _tapExport(tester);

    expect(picker.calls, 1);
    expect(find.text(t.me.backupSaved), findsNothing);
  });

  testWidgets('正常保存：picker 返回 true 时提示备份已保存', (tester) async {
    final store = await _storeWith(<String, Object>{_openKey: _openV2Raw});
    final picker = _FakePicker(result: true);
    await _pumpDataSection(tester, store, picker);

    await _tapExport(tester);

    expect(picker.calls, 1);
    final root = jsonDecode(picker.lastContent!) as Map<String, dynamic>;
    expect((root['progress'] as Map<String, dynamic>)['datasetId'],
        'word-atlas-open');
    expect(find.text(t.me.backupSaved), findsOneWidget);
  });

  testWidgets('分组导出全部跳过：不调用 picker 且不保存文件', (tester) async {
    final store = await _storeWith(<String, Object>{
      _privateKey: _v3Raw.replaceFirst('word-atlas-open', 'word-atlas-private'),
    });
    final picker = _FakePicker();
    await _pumpDataSection(tester, store, picker);

    await _tapExportAll(tester);

    expect(picker.calls, 0, reason: '全部跳过时不得保存空分组备份');
    expect(find.text(t.me.backupAllNoneExported), findsOneWidget);
    expect(find.text(t.me.backupSaved), findsNothing);
  });

  testWidgets('分组导出部分跳过：正常保存并提示跳过数量', (tester) async {
    final store = await _storeWith(<String, Object>{
      _openKey: _openV2Raw,
      _privateKey: _v3Raw.replaceFirst('word-atlas-open', 'word-atlas-private'),
    });
    final picker = _FakePicker();
    await _pumpDataSection(tester, store, picker);

    await _tapExportAll(tester);

    expect(picker.calls, 1);
    final root = jsonDecode(picker.lastContent!) as Map<String, dynamic>;
    expect((root['progresses'] as Map<String, dynamic>).keys,
        <String>['word-atlas-open']);
    expect(find.text(t.me.backupAllPartialSkipped.replaceAll('{n}', '1')),
        findsOneWidget);
    expect(find.text(t.me.backupSaved), findsNothing);
  });
}
