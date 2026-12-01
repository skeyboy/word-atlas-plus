import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';

/// ReadingEngine 暴露给媒体通知栏的控制回调（BK-19）。
class BooksAudioHandlerCallbacks {
  const BooksAudioHandlerCallbacks({
    required this.onPlay,
    required this.onPause,
    required this.onNext,
    required this.onPrev,
    required this.onSeek,
  });

  final VoidCallback onPlay;
  final VoidCallback onPause;
  final VoidCallback onNext;
  final VoidCallback onPrev;
  final void Function(Duration position) onSeek;
}

/// 媒体通知控制表面：只镜像 ReadingEngine 的状态并转发系统控件事件，
/// 不持有播放器。未 [attach] 时所有系统事件为 no-op。
class BooksAudioHandler extends BaseAudioHandler {
  BooksAudioHandlerCallbacks? _callbacks;

  void attach(BooksAudioHandlerCallbacks callbacks) => _callbacks = callbacks;

  void detach() => _callbacks = null;

  @override
  Future<void> play() async => _callbacks?.onPlay();

  @override
  Future<void> pause() async => _callbacks?.onPause();

  @override
  Future<void> skipToNext() async => _callbacks?.onNext();

  @override
  Future<void> skipToPrevious() async => _callbacks?.onPrev();

  @override
  Future<void> seek(Duration position) async => _callbacks?.onSeek(position);
}

/// 书房后台音频（BK-19）：audio_service 初始化与状态发布的唯一入口。
///
/// - 仅 Android / iOS 生效；init 失败时 [available] 为 false，所有方法降级为
///   no-op，前台朗读不受影响。
/// - ReadingEngine 播放前 [bind]，状态变化时 [publish]，dispose 时 [idle] +
///   [unbind]，避免通知残留。
class BooksBackgroundAudio {
  BooksBackgroundAudio._();

  static final BooksBackgroundAudio instance = BooksBackgroundAudio._();

  static const AudioServiceConfig _config = AudioServiceConfig(
    androidNotificationChannelId: 'tech.0xlei.wordatlas.audio',
    androidNotificationChannelName: '书房朗读',
    androidNotificationOngoing: false,
    androidStopForegroundOnPause: true,
  );

  /// 后台媒体会话是否可用（false 时不产生任何系统通知）。
  bool available = false;

  Future<void>? _initFuture;
  BooksAudioHandler? _handler;

  /// 初始化媒体会话；幂等（单 Future 缓存），异常静默降级。
  static Future<void> init() => instance._ensureInit();

  Future<void> _ensureInit() {
    if (!available && _initFuture == null && _supported()) {
      _initFuture = _init();
    }
    return _initFuture ?? Future<void>.value();
  }

  /// 用 `defaultTargetPlatform` 而非 `dart:io`，避免 Web 构建时拖入 io 库。
  static bool _supported() =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> _init() async {
    try {
      final handler = BooksAudioHandler();
      await AudioService.init(builder: () => handler, config: _config);
      _handler = handler;
      available = true;
    } on Object {
      // 测试环境或平台不支持：静默降级，前台播放不受影响。
      available = false;
    }
  }

  /// 注册引擎控制回调；重复 bind 覆盖旧回调。
  void bind(BooksAudioHandlerCallbacks callbacks) {
    unawaited(_ensureInit());
    _handler?.attach(callbacks);
  }

  /// 解除回调绑定（引擎 dispose 时调用）。
  void unbind() {
    _handler?.detach();
  }

  /// 镜像当前播放状态到通知栏 / 锁屏。
  ///
  /// [id] 为章节 key（`book:chapter`），作为 MediaItem.id。
  void publish({
    required String id,
    required String title,
    required String subtitle,
    required bool playing,
    required Duration position,
    required Duration duration,
  }) {
    if (!available) return;
    final handler = _handler;
    if (handler == null) return;
    handler.mediaItem.add(
      MediaItem(
        id: id,
        title: title,
        artist: subtitle,
        displaySubtitle: subtitle,
        duration: duration,
      ),
    );
    handler.playbackState.add(
      PlaybackState(
        processingState: AudioProcessingState.ready,
        playing: playing,
        controls: <MediaControl>[
          if (playing) MediaControl.pause else MediaControl.play,
          MediaControl.skipToPrevious,
          MediaControl.skipToNext,
        ],
        systemActions: const <MediaAction>{MediaAction.seek},
        updatePosition: position,
      ),
    );
  }

  /// 停止时清空媒体通知，避免残留。
  Future<void> idle() async {
    if (!available) return;
    final handler = _handler;
    if (handler == null) return;
    handler.playbackState.add(
      PlaybackState(
        processingState: AudioProcessingState.idle,
        playing: false,
      ),
    );
    handler.mediaItem.add(null);
  }
}
