import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_feature_books/src/background_audio.dart';

/// 记录回调触发次数，便于断言通知栏控件是否真正生效。
class _CallbackLog {
  int plays = 0;
  int pauses = 0;
  int nexts = 0;
  int prevs = 0;
  final List<Duration> seeks = <Duration>[];

  BooksAudioHandlerCallbacks get callbacks => BooksAudioHandlerCallbacks(
        onPlay: () => plays++,
        onPause: () => pauses++,
        onNext: () => nexts++,
        onPrev: () => prevs++,
        onSeek: seeks.add,
      );
}

/// 让 init 的异步 continuation 跑完。
Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  final background = BooksBackgroundAudio.instance;

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  test('init 前 bind：init 完成后通知栏控件能触发回调', () async {
    final init = Completer<void>();
    final log = _CallbackLog();
    background.resetForTesting(initOverride: () => init.future);

    background.bind(log.callbacks);
    // init 未完成，handler 尚未创建，回调应先暂存。
    expect(background.handlerForTesting, isNull);
    expect(background.available, isFalse);
    expect(log.plays, 0);

    init.complete();
    await init.future;
    await _settle();

    final handler = background.handlerForTesting;
    expect(handler, isNotNull);
    expect(background.available, isTrue);
    await handler!.play();
    await handler.pause();
    await handler.skipToNext();
    await handler.skipToPrevious();
    await handler.seek(const Duration(seconds: 3));
    expect(log.plays, 1);
    expect(log.pauses, 1);
    expect(log.nexts, 1);
    expect(log.prevs, 1);
    expect(log.seeks, <Duration>[const Duration(seconds: 3)]);
  });

  test('init 完成后 bind：回调立即生效', () async {
    final init = Completer<void>()..complete();
    final log = _CallbackLog();
    background.resetForTesting(initOverride: () => init.future);

    await BooksBackgroundAudio.init();
    await _settle();
    expect(background.available, isTrue);

    background.bind(log.callbacks);
    final handler = background.handlerForTesting!;
    await handler.play();
    expect(log.plays, 1);
  });

  test('init 前重复 bind：只有最后一次回调生效', () async {
    final init = Completer<void>();
    final oldLog = _CallbackLog();
    final newLog = _CallbackLog();
    background.resetForTesting(initOverride: () => init.future);

    background.bind(oldLog.callbacks);
    background.bind(newLog.callbacks);
    init.complete();
    await init.future;
    await _settle();

    final handler = background.handlerForTesting!;
    await handler.play();
    expect(oldLog.plays, 0);
    expect(newLog.plays, 1);
  });

  test('重复 bind 覆盖旧回调：旧 onPlay 不再触发，新 onPlay 触发', () async {
    final init = Completer<void>()..complete();
    final oldLog = _CallbackLog();
    final newLog = _CallbackLog();
    background.resetForTesting(initOverride: () => init.future);

    await BooksBackgroundAudio.init();
    await _settle();
    background.bind(oldLog.callbacks);
    background.bind(newLog.callbacks);

    final handler = background.handlerForTesting!;
    await handler.play();
    expect(oldLog.plays, 0);
    expect(newLog.plays, 1);
  });

  test('init 未完成时 bind 后立刻 unbind：init 完成也不会挂回回调', () async {
    final init = Completer<void>();
    final log = _CallbackLog();
    background.resetForTesting(initOverride: () => init.future);

    background.bind(log.callbacks);
    background.unbind();
    init.complete();
    await init.future;
    await _settle();

    final handler = background.handlerForTesting!;
    expect(background.available, isTrue);
    await handler.play();
    await handler.pause();
    expect(log.plays, 0);
    expect(log.pauses, 0);
  });

  test('init 完成后 unbind：handler 上的旧回调被摘除', () async {
    final init = Completer<void>()..complete();
    final log = _CallbackLog();
    background.resetForTesting(initOverride: () => init.future);

    await BooksBackgroundAudio.init();
    await _settle();
    background.bind(log.callbacks);
    final handler = background.handlerForTesting!;
    background.unbind();
    await handler.play();
    expect(log.plays, 0);
  });

  test('taskRemoved 后 pause 发布被抑制，play 发布恢复', () async {
    final init = Completer<void>()..complete();
    final log = _CallbackLog();
    background.resetForTesting(initOverride: () => init.future);

    await BooksBackgroundAudio.init();
    await _settle();
    background.bind(log.callbacks);

    final handler = background.handlerForTesting!;
    var itemPosts = 0;
    final sub = handler.mediaItem.listen((item) {
      if (item?.id == 'book:1') itemPosts++;
    });

    await handler.onTaskRemoved();
    // taskRemoved 先暂停朗读，再由宿主标记抑制。
    expect(log.pauses, 1);

    // 迟到的 pause 不应把刚清掉的通知挂回来。
    background.publish(
      id: 'book:1',
      title: '标题',
      subtitle: '句子',
      playing: false,
      position: Duration.zero,
      duration: Duration.zero,
    );
    await _settle();
    expect(itemPosts, 0);

    // 真正的重新播放解除抑制并恢复通知；随后的 pause 也不再被拦截。
    background.publish(
      id: 'book:1',
      title: '标题',
      subtitle: '句子',
      playing: true,
      position: Duration.zero,
      duration: Duration.zero,
    );
    await _settle();
    expect(itemPosts, 1);
    background.publish(
      id: 'book:1',
      title: '标题',
      subtitle: '句子',
      playing: false,
      position: Duration.zero,
      duration: Duration.zero,
    );
    await _settle();
    expect(itemPosts, 2);
    await sub.cancel();
  });

  test('平台不支持时所有操作 no-op 且不抛异常', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    final log = _CallbackLog();
    background.resetForTesting();

    expect(() => background.bind(log.callbacks), returnsNormally);
    expect(() {
      background.publish(
        id: 'book:1',
        title: '标题',
        subtitle: '句子',
        playing: true,
        position: Duration.zero,
        duration: Duration.zero,
      );
    }, returnsNormally);
    await expectLater(background.idle(), completes);
    expect(() => background.unbind(), returnsNormally);
    expect(background.available, isFalse);
    expect(background.handlerForTesting, isNull);
  });

  test('init 失败时静默降级，所有操作 no-op 且不抛异常', () async {
    background.resetForTesting(
      initOverride: () async {
        throw StateError('init failed');
      },
    );
    final log = _CallbackLog();

    expect(() => background.bind(log.callbacks), returnsNormally);
    await expectLater(BooksBackgroundAudio.init(), completes);
    await _settle();
    expect(background.available, isFalse);
    expect(background.handlerForTesting, isNull);

    expect(() {
      background.publish(
        id: 'book:1',
        title: '标题',
        subtitle: '句子',
        playing: true,
        position: Duration.zero,
        duration: Duration.zero,
      );
    }, returnsNormally);
    await expectLater(background.idle(), completes);
    expect(() => background.unbind(), returnsNormally);
  });
}
