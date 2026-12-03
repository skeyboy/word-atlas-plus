import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_atlas/src/widgets/word_illus_image.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

/// 内存版 ProgressStore：可读回 settings，验证持久化写入。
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

/// 立即完成的测试 provider，不依赖真实网络。
class _StaticProvider extends ImageProvider<Object> {
  const _StaticProvider(this._image);

  final ui.Image _image;

  @override
  Future<Object> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<Object>(this);

  @override
  ImageStreamCompleter loadImage(Object key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(
        Future<ImageInfo>.value(ImageInfo(image: _image.clone())),
      );
}

void main() {
  late ui.Image image;

  setUpAll(() async {
    image = await createTestImage(width: 8, height: 8);
  });

  Future<void> _pump(
    WidgetTester tester,
    _FakeProgressStore store,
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
              body: WordIllusImage(
                fullUrl: 'full',
                thumbUrl: 'thumb',
                height: 200,
                providerFactory: (url, {memCacheWidth}) =>
                    _StaticProvider(image),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('插画默认 atlas：按钮语义指向 classic，点按后持久化并立即生效', (tester) async {
    final store = _FakeProgressStore();
    await _pump(tester, store);

    // 默认 atlas：语义/tooltip 指向切换目标「经典插画」。
    expect(find.byTooltip(t.me.illusClassic), findsOneWidget);
    expect(store.settings.illus, 'atlas');

    await tester.tap(find.byTooltip(t.me.illusClassic));
    await tester.pumpAndSettle();

    // 持久化：写回 store（读回确认，而非只看 widget 状态）。
    expect(store.settings.illus, 'classic');
    // UI 立即生效：切换目标变为「新版插画」。
    expect(find.byTooltip(t.me.illusAtlas), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('classic 风格：点按切回 atlas 并持久化', (tester) async {
    final store = _FakeProgressStore(
      settings: const AppSettings(illus: 'classic'),
    );
    await _pump(tester, store);

    expect(find.byTooltip(t.me.illusAtlas), findsOneWidget);

    await tester.tap(find.byTooltip(t.me.illusAtlas));
    await tester.pumpAndSettle();

    expect(store.settings.illus, 'atlas');
    expect(find.byTooltip(t.me.illusClassic), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
