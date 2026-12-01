import 'package:audio_service/audio_service.dart';

/// 判定是否应主动把 Android 前台服务降级 / 释放。
///
/// 语义：
/// - 媒体会话不可用（未初始化 / 平台不支持）时无需操作，返回 false；
/// - 正在播放时绝不释放；
/// - 只有显式的 [AudioProcessingState.idle] 才主动释放（对应 [idle] 与
///   taskRemoved 清理路径）；
/// - 暂停 / ready / 未知状态一律保守返回 false，暂停场景交给
///   `androidStopForegroundOnPause` 处理，避免误杀仍可恢复的通知。
bool shouldReleaseForeground({
  required bool playing,
  required bool available,
  required AudioProcessingState? state,
}) {
  if (!available) return false;
  if (playing) return false;
  return state == AudioProcessingState.idle;
}
