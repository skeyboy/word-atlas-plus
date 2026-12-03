import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 一次「跳到图鉴 tab 并带上筛选」的请求。
///
/// 图鉴是 `MainShell` 的常驻 tab：`AtlasPage` 的 `?view/?topic/?level` 只在
/// `initState`/首次数据就绪时消费一次（深链语义）。因此从别的 tab 跳过来时
/// 不能只改 URL（重复 `navigatePath` 会因 route key 变化静默失效），需要显式
/// 把筛选意图交给页面。
///
/// [seq] 单调递增，用于区分「同一个请求被重复读取」与「用户又点了一次」。
class AtlasNavRequest {
  const AtlasNavRequest({
    required this.seq,
    this.view,
    this.topic,
    this.level,
  });

  final int seq;
  final String? view;
  final String? topic;
  final String? level;
}

/// 跨 tab 的图鉴跳转请求；`AtlasPage` 消费后按 [AtlasNavRequest.seq] 去重。
final atlasNavRequestProvider =
    NotifierProvider<AtlasNavRequestController, AtlasNavRequest?>(
      AtlasNavRequestController.new,
    );

class AtlasNavRequestController extends Notifier<AtlasNavRequest?> {
  int _seq = 0;

  @override
  AtlasNavRequest? build() => null;

  /// 提交一次筛选请求；三个参数都可为空（空表示不改对应维度）。
  void request({String? view, String? topic, String? level}) {
    state = AtlasNavRequest(
      seq: ++_seq,
      view: view,
      topic: topic,
      level: level,
    );
  }
}
