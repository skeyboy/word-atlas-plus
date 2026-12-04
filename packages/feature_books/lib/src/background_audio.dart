import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';

import 'foreground_logic.dart';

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
  BooksAudioHandler({this.onTaskRemovedCallback});

  /// 最近任务被划掉时的额外清理（由 [BooksBackgroundAudio] 注入）。
  final VoidCallback? onTaskRemovedCallback;

  BooksAudioHandlerCallbacks? _callbacks;

  void attach(BooksAudioHandlerCallbacks callbacks) => _callbacks = callbacks;

  void detach() => _callbacks = null;

  /// 置 idle 并清空媒体项；audio_service 会据此退出前台（见
  /// `androidStopForegroundOnPause`）。
  void emitIdle() {
    playbackState.add(
      PlaybackState(
        processingState: AudioProcessingState.idle,
        playing: false,
      ),
    );
    mediaItem.add(null);
  }

  @override
  Future<void> onTaskRemoved() async {
    // 先暂停朗读，再清通知；抑制标记由宿主同步置位，避免 pause 的异步
    // publish 把刚清掉的通知重新挂回来。
    _callbacks?.onPause();
    onTaskRemovedCallback?.call();
    emitIdle();
  }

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

  /// 尚未 init 完成时暂存的回调；init 成功后 attach，[unbind] 时清空。
  /// 保证「首次播放前 bind」不会因 _handler == null 而丢回调。
  BooksAudioHandlerCallbacks? _pendingCallbacks;

  /// 仅测试用：替换真实的 AudioService.init，便于控制 init 完成时机。
  Future<void> Function()? _initOverride;

  /// 已主动释放前台（idle / 划掉任务）后抑制迟到的状态发布。
  bool _released = false;

  /// 仅测试用：把单例恢复初始状态，并可注入可控的 init 实现。
  @visibleForTesting
  void resetForTesting({Future<void> Function()? initOverride}) {
    available = false;
    _initFuture = null;
    _handler = null;
    _pendingCallbacks = null;
    _released = false;
    _initOverride = initOverride;
  }

  /// 仅测试用：当前媒体会话 handler（init 未完成时可能为 null）。
  @visibleForTesting
  BooksAudioHandler? get handlerForTesting => _handler;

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
      final handler =
          BooksAudioHandler(onTaskRemovedCallback: _handleTaskRemoved);
      final override = _initOverride;
      if (override != null) {
        await override();
      } else {
        await AudioService.init(builder: () => handler, config: _config);
      }
      _handler = handler;
      available = true;
      // init 期间 bind 的回调在此时才补齐；若期间已 unbind 则 _pendingCallbacks
      // 已被清空，迟到的 init 不会把已解绑的回调重新挂上。
      final pending = _pendingCallbacks;
      if (pending != null) {
        handler.attach(pending);
        _pendingCallbacks = null;
      }
    } on Object {
      // 测试环境或平台不支持：静默降级，前台播放不受影响。
      available = false;
    }
  }

  /// 最近任务被划掉：抑制迟到的状态发布（通知清理由 handler 完成）。
  void _handleTaskRemoved() {
    _released = true;
  }

  /// 注册引擎控制回调；重复 bind 覆盖旧回调。
  ///
  /// init 未完成时先暂存回调，待 [_init] 成功后 attach；init 已完成则立即
  /// attach。不要用 `_handler?.attach` 在 await 之前取 handler —— 首次 bind
  /// 时它仍为 null，会导致通知栏控件永远 no-op。
  void bind(BooksAudioHandlerCallbacks callbacks) {
    _released = false;
    _pendingCallbacks = callbacks;
    final handler = _handler;
    if (handler != null) {
      handler.attach(callbacks);
      _pendingCallbacks = null;
      return;
    }
    unawaited(_ensureInit());
  }

  /// 解除回调绑定（引擎 dispose 时调用）。
  ///
  /// 同时清空暂存回调，避免 init 仍在进行时迟到的完成把已解绑回调挂回。
  void unbind() {
    _pendingCallbacks = null;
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
    // 已释放前台后忽略暂停态迟到发布；真正的重新播放会解除抑制。
    if (_released && !playing) return;
    if (playing) _released = false;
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

  /// 停止时清空媒体通知并退出前台服务，避免残留。
  Future<void> idle() async {
    if (!available) return;
    final handler = _handler;
    if (handler == null) return;
    _released = true;
    if (shouldReleaseForeground(
      playing: false,
      available: available,
      state: AudioProcessingState.idle,
    )) {
      handler.emitIdle();
    }
  }
}
