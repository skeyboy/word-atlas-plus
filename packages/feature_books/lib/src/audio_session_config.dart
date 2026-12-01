import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';

/// 音频会话协调器（BK-19）。
///
/// 首次播放前配置 [AudioSessionConfiguration.music]（幂等，单 Future 缓存）；
/// 系统中断（来电 / 其他 App 抢占）与拔耳机时标记 [interrupted] 并通知监听者。
/// 中断结束后不自动续播，由 UI 提示用户手动恢复。
class AudioSessionCoordinator {
  AudioSessionCoordinator._();

  static final AudioSessionCoordinator instance = AudioSessionCoordinator._();

  Future<void>? _configured;
  bool _interrupted = false;
  final List<VoidCallback> _listeners = <VoidCallback>[];

  /// 是否处于被系统中断 / 拔耳机的状态；播放时自动复位。
  bool get interrupted => _interrupted;

  /// 配置音频会话，可重复调用。
  Future<void> ensureConfigured() => _configured ??= _configure();

  Future<void> _configure() async {
    try {
      final session = await AudioSession.instance;
      await session.configure(AudioSessionConfiguration.music());
      session.interruptionEventStream.listen((event) {
        if (event.begin) {
          _markInterrupted();
        } else if (_interrupted) {
          // 中断结束：保留标记供 UI 提示一次，不自动续播。
          _notify();
        }
      });
      session.becomingNoisyEventStream.listen((_) => _markInterrupted());
    } on Object {
      // 无音频子系统（如测试环境）时静默降级，朗读仍走 just_audio 默认会话。
      _configured = null;
    }
  }

  void _markInterrupted() {
    _interrupted = true;
    _notify();
  }

  void _notify() {
    for (final listener in List<VoidCallback>.of(_listeners)) {
      try {
        listener();
      } on Object {
        // 单个监听者异常不影响其他监听者。
      }
    }
  }

  void addListener(VoidCallback listener) => _listeners.add(listener);

  void removeListener(VoidCallback listener) => _listeners.remove(listener);

  /// 用户主动恢复播放时清除中断标记。
  void clearInterruption() {
    if (!_interrupted) return;
    _interrupted = false;
    _notify();
  }
}
