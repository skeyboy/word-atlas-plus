import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 重播计数：每次「再看一遍」自增，[TourOverlay] 监听它从头播放。
class TourReplayController extends Notifier<int> {
  @override
  int build() => 0;

  /// 立即重播导览（不写 onboarded，下次启动不会重复弹）。
  void replay() => state++;
}

final tourReplayProvider = NotifierProvider<TourReplayController, int>(
  TourReplayController.new,
);
