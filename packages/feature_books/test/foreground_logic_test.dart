import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_feature_books/src/foreground_logic.dart';

void main() {
  test('播放中不释放前台服务', () {
    expect(
      shouldReleaseForeground(
        playing: true,
        available: true,
        state: AudioProcessingState.ready,
      ),
      isFalse,
    );
  });

  test('idle 且未播放时释放', () {
    expect(
      shouldReleaseForeground(
        playing: false,
        available: true,
        state: AudioProcessingState.idle,
      ),
      isTrue,
    );
  });

  test('媒体会话不可用时直接返回 false', () {
    expect(
      shouldReleaseForeground(
        playing: false,
        available: false,
        state: AudioProcessingState.idle,
      ),
      isFalse,
    );
  });

  test('未知状态保守不释放', () {
    expect(
      shouldReleaseForeground(
        playing: false,
        available: true,
        state: null,
      ),
      isFalse,
    );
  });

  test('播放中暂停（ready 且 playing=false）等非 idle 状态不主动释放', () {
    for (final state in <AudioProcessingState>[
      AudioProcessingState.ready,
      AudioProcessingState.loading,
      AudioProcessingState.buffering,
      AudioProcessingState.completed,
      AudioProcessingState.error,
    ]) {
      expect(
        shouldReleaseForeground(
          playing: false,
          available: true,
          state: state,
        ),
        isFalse,
        reason: '$state 不应触发主动释放',
      );
    }
  });

  test('播放优先级高于 idle：playing 为 true 时永不释放', () {
    expect(
      shouldReleaseForeground(
        playing: true,
        available: true,
        state: AudioProcessingState.idle,
      ),
      isFalse,
    );
  });
}
