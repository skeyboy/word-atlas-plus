import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_feature_atlas/src/widgets/word_image.dart';

void main() {
  late ui.Image thumbImage;
  late ui.Image fullImage;

  // createTestImage 需要真实异步，放在 setUpAll（FakeAsync 之外）执行。
  setUpAll(() async {
    thumbImage = await createTestImage(width: 8, height: 8);
    fullImage = await createTestImage(width: 16, height: 16);
  });

  ImageProvider<Object> staticProvider(ui.Image image) => _StaticProvider(image);

  final thumbKey = find.byKey(const ValueKey('word-image-thumb'));
  final fullKey = find.byKey(const ValueKey('word-image-full'));

  Future<void> _pump(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: Center(child: child))),
    );
    await tester.pump();
  }

  testWidgets('只有缩略图时显示缩略图，不渲染大图层', (tester) async {
    await _pump(
      tester,
      WordImage(
        thumbUrl: 'thumb',
        providerFactory: (url, {memCacheWidth}) => staticProvider(thumbImage),
      ),
    );

    expect(thumbKey, findsOneWidget);
    expect(fullKey, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('缩略图先出，大图就绪后淡入替换', (tester) async {
    final full = _DeferredProvider(Completer<ImageInfo>());

    await _pump(
      tester,
      WordImage(
        thumbUrl: 'thumb',
        fullUrl: 'full',
        providerFactory: (url, {memCacheWidth}) => switch (url) {
          'thumb' => staticProvider(thumbImage),
          'full' => full,
          _ => throw ArgumentError(url),
        },
      ),
    );

    // 阶段一：大图未就绪，只有缩略图。
    expect(thumbKey, findsOneWidget);
    expect(fullKey, findsNothing);

    // 阶段二：大图完成后进入替换层（淡入 200ms）。
    full.complete(ImageInfo(image: fullImage.clone()));
    await tester.pumpAndSettle();
    expect(thumbKey, findsOneWidget); // 缩略图始终垫底，切换不闪白。
    expect(fullKey, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('大图失败时保留缩略图且不抛异常', (tester) async {
    final full = _DeferredProvider(Completer<ImageInfo>());

    await _pump(
      tester,
      WordImage(
        thumbUrl: 'thumb',
        fullUrl: 'full',
        providerFactory: (url, {memCacheWidth}) => switch (url) {
          'thumb' => staticProvider(thumbImage),
          'full' => full,
          _ => throw ArgumentError(url),
        },
      ),
    );

    full.fail(StateError('network unavailable'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(thumbKey, findsOneWidget);
    expect(fullKey, findsNothing);
  });

  testWidgets('同步 provider 大图立即进入替换层', (tester) async {
    await _pump(
      tester,
      WordImage(
        thumbUrl: 'thumb',
        fullUrl: 'full',
        providerFactory: (url, {memCacheWidth}) => switch (url) {
          'thumb' => staticProvider(thumbImage),
          'full' => staticProvider(fullImage),
          _ => throw ArgumentError(url),
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(fullKey, findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

/// 立即完成的测试 provider：模拟缓存命中的缩略图 / 大图。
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

/// 延迟就绪的 provider：模拟网络大图，完成时机由测试控制。
class _DeferredProvider extends ImageProvider<Object> {
  _DeferredProvider(this._completer);

  final Completer<ImageInfo> _completer;

  void complete(ImageInfo info) => _completer.complete(info);

  void fail(Object error) => _completer.completeError(error);

  @override
  Future<Object> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<Object>(this);

  @override
  ImageStreamCompleter loadImage(Object key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(_completer.future);
}
