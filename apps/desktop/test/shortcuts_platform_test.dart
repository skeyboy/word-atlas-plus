import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_desktop/src/shell.dart';
import 'package:word_atlas_localization/localization.dart';

/// PC 快捷键的平台映射与动作分派回归。
///
/// 这里直接用 shell.dart 暴露的 `desktopShortcutsFor` / `desktopShortcutActions`，
/// 与真实 `FocusableActionDetector` 用的是同一份映射与 actions，避免测试
/// 自己抄一份键位后与生产代码漂移。不依赖 DI、网络与真实路由。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('平台映射（纯逻辑）', () {
    test('defaultTargetPlatform 分叉：macOS 用 Meta，其余按 Windows 用 Ctrl', () {
      expect(desktopShortcutPlatformOf(TargetPlatform.macOS), DesktopShortcutPlatform.macOS);
      for (final platform in [
        TargetPlatform.windows,
        TargetPlatform.linux,
        TargetPlatform.android,
        TargetPlatform.iOS,
        TargetPlatform.fuchsia,
      ]) {
        expect(desktopShortcutPlatformOf(platform), DesktopShortcutPlatform.windows);
      }
    });

    test('展示文案：macOS ⌘1–5 / ⌘B，Windows Ctrl+1–5 / Ctrl+B', () {
      for (final platform in [DesktopShortcutPlatform.macOS, DesktopShortcutPlatform.windows]) {
        final isMac = platform == DesktopShortcutPlatform.macOS;
        expect(tabShortcutLabel(platform, count: 5), isMac ? '⌘1–5' : 'Ctrl+1–5');
        expect(toggleSidebarShortcutLabel(platform), isMac ? '⌘B' : 'Ctrl+B');
      }
    });

    test('macOS 切 tab：Meta + Control 双绑定，无 Alt', () {
      final keys = tabShortcutActivatorsFor(DesktopShortcutPlatform.macOS, tabCount: 5);
      expect(keys, hasLength(10));
      expect(keys.every((key) => key.keys.length == 2), isTrue);
      expect(
        keys.every((key) =>
            key.keys.contains(LogicalKeyboardKey.meta) ||
            key.keys.contains(LogicalKeyboardKey.control)),
        isTrue,
      );
      expect(keys.any((key) => key.keys.contains(LogicalKeyboardKey.alt)), isFalse);
      expect(keys.any((key) => key.keys.contains(LogicalKeyboardKey.meta)), isTrue);
    });

    test('Windows 切 tab：仅 Ctrl+1–5，不注册与系统冲突的 Alt / Meta', () {
      final keys = tabShortcutActivatorsFor(DesktopShortcutPlatform.windows, tabCount: 5);
      expect(keys, hasLength(5));
      expect(
        keys.every((key) => key.keys.contains(LogicalKeyboardKey.control)),
        isTrue,
      );
      expect(keys.any((key) => key.keys.contains(LogicalKeyboardKey.alt)), isFalse);
      expect(keys.any((key) => key.keys.contains(LogicalKeyboardKey.meta)), isFalse);
    });

    test('侧栏 toggle：macOS 仅 ⌘B（Ctrl+B 留给文本编辑），Windows Ctrl+B/Alt+S', () {
      final mac = toggleSidebarShortcutActivatorsFor(DesktopShortcutPlatform.macOS);
      expect(
        mac.map((key) => key.keys.toSet()),
        containsAll(<Set<LogicalKeyboardKey>>[
          {LogicalKeyboardKey.meta, LogicalKeyboardKey.keyB},
        ]),
      );
      expect(
        mac.any((key) => key.keys.contains(LogicalKeyboardKey.control)),
        isFalse,
        reason: 'SDK 在 macOS 把 Ctrl+B 映射为文本光标左移，'
            'shell 注册它会把输入框内的光标左移吞掉',
      );
      final win = toggleSidebarShortcutActivatorsFor(DesktopShortcutPlatform.windows);
      expect(
        win.map((key) => key.keys.toSet()),
        containsAll(<Set<LogicalKeyboardKey>>[
          {LogicalKeyboardKey.control, LogicalKeyboardKey.keyB},
          {LogicalKeyboardKey.alt, LogicalKeyboardKey.keyS},
        ]),
      );
      expect(
        win.any((key) => key.keys.contains(LogicalKeyboardKey.meta)),
        isFalse,
        reason: 'Windows 的 Meta 被系统保留，不能注册',
      );
    });

    test('shortcuts 映射把每个键位指向正确的 tab 下标与 toggle', () {
      for (final platform in DesktopShortcutPlatform.values) {
        final shortcuts = desktopShortcutsFor(platform, tabCount: 5);
        final tabKeys = tabShortcutActivatorsFor(platform, tabCount: 5);
        for (var i = 0; i < 5; i++) {
          final pair = tabKeys.skip(i * (platform == DesktopShortcutPlatform.macOS ? 2 : 1)).take(
            platform == DesktopShortcutPlatform.macOS ? 2 : 1,
          );
          for (final key in pair) {
            final intent = shortcuts[key];
            expect(intent, isA<SelectTabIntent>(), reason: '$platform $key 应切 tab');
            expect((intent! as SelectTabIntent).index, i);
          }
        }
        for (final key in toggleSidebarShortcutActivatorsFor(platform)) {
          expect(shortcuts[key], isA<ToggleSidebarIntent>());
        }
        expect(
          tabShortcutActivatorsFor(platform, tabCount: 5).any(
            (key) => key.keys.contains(LogicalKeyboardKey.alt),
          ),
          isFalse,
          reason: 'Alt+数字会触发系统菜单助记键，切 tab 不能注册 Alt',
        );
      }
    });

    test('展示词条走 en/zh i18n，并拼入平台键位', () async {
      await LocaleSettings.setLocale(AppLocale.zh);
      addTearDown(() => LocaleSettings.setLocale(AppLocale.zh));
      expect(
        t.desktop.expandSidebar.replaceAll('{shortcut}', '⌘B'),
        '展开侧栏 · ⌘B',
      );
      expect(
        t.desktop.sidebarHint.replaceAll('{tabs}', 'Ctrl+1–5').replaceAll('{toggle}', 'Ctrl+B'),
        'Ctrl+1–5 · Ctrl+B 折叠',
      );

      await LocaleSettings.setLocale(AppLocale.en);
      expect(
        t.desktop.collapseSidebar.replaceAll('{shortcut}', 'Ctrl+B'),
        'Collapse sidebar · Ctrl+B',
      );
      expect(
        t.desktop.sidebarHint.replaceAll('{tabs}', '⌘1–5').replaceAll('{toggle}', '⌘B'),
        '⌘1–5 · ⌘B collapse',
      );
    });
  });

  group('快捷键真的触发动作（组件测试）', () {
    Future<void> pumpShortcuts(
      WidgetTester tester, {
      required DesktopShortcutPlatform platform,
      required List<int> selected,
      required List<int> toggled,
      bool withTextField = false,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FocusableActionDetector(
              autofocus: true,
              shortcuts: desktopShortcutsFor(platform, tabCount: 5),
              actions: desktopShortcutActions(
                onSelectTab: selected.add,
                onToggleSidebar: () => toggled.add(1),
              ),
              child: Column(
                children: [
                  if (withTextField) const TextField(),
                  const Expanded(child: SizedBox.expand()),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    Future<void> press(
      WidgetTester tester,
      LogicalKeyboardKey modifier,
      LogicalKeyboardKey key,
    ) async {
      await tester.sendKeyDownEvent(modifier);
      await tester.sendKeyEvent(key);
      await tester.sendKeyUpEvent(modifier);
      await tester.pump();
    }

    testWidgets('macOS：⌘3 切到第 3 个 tab，⌘B 折叠侧栏', (tester) async {
      final selected = <int>[];
      final toggled = <int>[];
      await pumpShortcuts(
        tester,
        platform: DesktopShortcutPlatform.macOS,
        selected: selected,
        toggled: toggled,
      );

      await press(tester, LogicalKeyboardKey.metaLeft, LogicalKeyboardKey.digit3);
      expect(selected, [2], reason: '⌘3 应调用 setActiveIndex(2)');

      await press(tester, LogicalKeyboardKey.metaLeft, LogicalKeyboardKey.keyB);
      expect(toggled, [1], reason: '⌘B 应调用侧栏 toggle');
    });

    testWidgets('Windows：Ctrl+3 切到第 3 个 tab，Ctrl+B 折叠侧栏', (tester) async {
      final selected = <int>[];
      final toggled = <int>[];
      await pumpShortcuts(
        tester,
        platform: DesktopShortcutPlatform.windows,
        selected: selected,
        toggled: toggled,
      );

      await press(tester, LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.digit3);
      expect(selected, [2], reason: 'Ctrl+3 应调用 setActiveIndex(2)');

      await press(tester, LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.keyB);
      expect(toggled, [1], reason: 'Ctrl+B 应调用侧栏 toggle');

      await press(tester, LogicalKeyboardKey.altLeft, LogicalKeyboardKey.keyS);
      expect(toggled, [1, 1], reason: 'Alt+S 是 Windows 侧栏 toggle 的次要绑定');
    });

    testWidgets('Windows：Meta/Alt+数字不再触发 tab（避开系统热键）', (tester) async {
      final selected = <int>[];
      final toggled = <int>[];
      await pumpShortcuts(
        tester,
        platform: DesktopShortcutPlatform.windows,
        selected: selected,
        toggled: toggled,
      );

      await press(tester, LogicalKeyboardKey.metaLeft, LogicalKeyboardKey.digit2);
      await press(tester, LogicalKeyboardKey.altLeft, LogicalKeyboardKey.digit1);
      expect(selected, isEmpty);
      expect(toggled, isEmpty);
    });

    testWidgets('输入框聚焦时不抢快捷键', (tester) async {
      final selected = <int>[];
      final toggled = <int>[];
      await pumpShortcuts(
        tester,
        platform: DesktopShortcutPlatform.windows,
        selected: selected,
        toggled: toggled,
        withTextField: true,
      );
      await tester.tap(find.byType(TextField));
      await tester.pump();

      await press(tester, LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.digit4);
      await press(tester, LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.keyB);
      expect(selected, isEmpty);
      expect(toggled, isEmpty);
    });
  });
}
