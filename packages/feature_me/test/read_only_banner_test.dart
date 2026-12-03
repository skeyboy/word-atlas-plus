import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_me/src/settings/data_section.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

/// 内存进度端口，同时实现只读保护扩展能力。
///
/// 覆盖 [progressStoreProvider] 后，[MeActions] 会通过 `is ProgressReadOnlyGuard`
/// 探测到它，因此这里走的是真实 controller → 真实横幅 → 真实二次确认链路，
/// 只有底层存储是假的。
class _FakeReadOnlyProgressStore implements ProgressStore, ProgressReadOnlyGuard {
  _FakeReadOnlyProgressStore(this._reason);

  ProgressReadOnlyReason _reason;

  /// discardReadOnly() 实际到达存储层的次数。
  int discardCalls = 0;

  @override
  ProgressReadOnlyReason get progressReadOnlyReason => _reason;

  @override
  Future<void> discardReadOnlyProgress() async {
    discardCalls++;
    _reason = ProgressReadOnlyReason.none;
  }

  @override
  Progress get progress => const Progress();

  @override
  AppSettings get settings => const AppSettings();

  @override
  Future<void> saveProgress(Progress progress) async {}

  @override
  Future<void> saveSettings(AppSettings settings) async {}

  @override
  Future<void> clear() async {}

  @override
  String exportBackup() => jsonEncode(const Progress().toJson());

  @override
  String exportAllBackups() => jsonEncode(<String, dynamic>{});

  @override
  bool importBackup(String json) => false;

  @override
  int importedDatasetCount() => 0;
}

/// 用公开页面 + 语义查找驱动横幅，配合 TranslationProvider 提供 t.me.*。
/// DataSection 自己 watch meActionsProvider 的只读状态，无需额外宿主参与。
Future<void> pumpDataSection(
  WidgetTester tester,
  _FakeReadOnlyProgressStore store,
) async {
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

void main() {
  testWidgets('newerVersion：横幅可见且显示更新版本文案', (tester) async {
    final store = _FakeReadOnlyProgressStore(ProgressReadOnlyReason.newerVersion);
    await pumpDataSection(tester, store);

    expect(find.text(t.me.progressReadOnlyTitle), findsOneWidget);
    expect(find.text(t.me.progressReadOnlyNewer), findsOneWidget);
    expect(find.text(t.me.progressReadOnlyMalformed), findsNothing);
    expect(
      find.widgetWithText(TextButton, t.me.progressReadOnlyDiscard),
      findsOneWidget,
    );
  });

  testWidgets('malformed：横幅显示解析失败文案', (tester) async {
    final store = _FakeReadOnlyProgressStore(ProgressReadOnlyReason.malformed);
    await pumpDataSection(tester, store);

    expect(find.text(t.me.progressReadOnlyTitle), findsOneWidget);
    expect(find.text(t.me.progressReadOnlyMalformed), findsOneWidget);
    expect(find.text(t.me.progressReadOnlyNewer), findsNothing);
    expect(
      find.widgetWithText(TextButton, t.me.progressReadOnlyDiscard),
      findsOneWidget,
    );
  });

  testWidgets('none：横幅不存在', (tester) async {
    final store = _FakeReadOnlyProgressStore(ProgressReadOnlyReason.none);
    await pumpDataSection(tester, store);

    expect(find.text(t.me.progressReadOnlyTitle), findsNothing);
    expect(find.text(t.me.progressReadOnlyNewer), findsNothing);
    expect(find.text(t.me.progressReadOnlyMalformed), findsNothing);
    expect(
      find.widgetWithText(TextButton, t.me.progressReadOnlyDiscard),
      findsNothing,
    );
  });

  testWidgets('点击覆盖：二次确认后 discardReadOnly 且横幅消失', (tester) async {
    final store = _FakeReadOnlyProgressStore(ProgressReadOnlyReason.newerVersion);
    await pumpDataSection(tester, store);

    await tester.tap(
      find.widgetWithText(TextButton, t.me.progressReadOnlyDiscard),
    );
    await tester.pumpAndSettle();

    expect(find.text(t.me.progressReadOnlyDiscardBody), findsOneWidget);
    expect(find.widgetWithText(TextButton, t.common.cancel), findsOneWidget);
    expect(find.widgetWithText(TextButton, t.common.confirm), findsOneWidget);
    expect(store.discardCalls, 0, reason: '仅弹确认框时不得解除只读');

    await tester.tap(find.widgetWithText(TextButton, t.common.confirm));
    await tester.pumpAndSettle();

    expect(store.discardCalls, 1, reason: '确认后应调用 discardReadOnly()');
    expect(store.progressReadOnlyReason, ProgressReadOnlyReason.none);
    expect(find.text(t.me.progressReadOnlyTitle), findsNothing);
    expect(
      find.widgetWithText(TextButton, t.me.progressReadOnlyDiscard),
      findsNothing,
    );
  });

  testWidgets('点击覆盖后取消：状态不变且横幅仍在', (tester) async {
    final store = _FakeReadOnlyProgressStore(ProgressReadOnlyReason.newerVersion);
    await pumpDataSection(tester, store);

    await tester.tap(
      find.widgetWithText(TextButton, t.me.progressReadOnlyDiscard),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, t.common.cancel));
    await tester.pumpAndSettle();

    expect(store.discardCalls, 0, reason: '取消不得调用 discardReadOnly()');
    expect(store.progressReadOnlyReason, ProgressReadOnlyReason.newerVersion);
    expect(find.text(t.me.progressReadOnlyNewer), findsOneWidget);
    expect(
      find.widgetWithText(TextButton, t.me.progressReadOnlyDiscard),
      findsOneWidget,
    );
  });
}
