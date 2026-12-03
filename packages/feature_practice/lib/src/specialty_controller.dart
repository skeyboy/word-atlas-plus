import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'specialty_logic.dart';

/// 专项数据源：由宿主 DI 注册，测试可整体覆盖 provider。
final paraphraseSourceProvider =
    Provider<ParaphraseSource>((ref) => appLocator<ParaphraseSource>());

final confusableSourceProvider =
    Provider<ConfusableSource>((ref) => appLocator<ConfusableSource>());

/// 加载失败 / ContentPolicy 关闭时统一收敛为空列表，由 UI 展示空态。
final paraphraseLevelsProvider = FutureProvider<List<ParaphraseLevel>>((ref) async {
  try {
    return await ref.read(paraphraseSourceProvider).load();
  } on Object {
    return const <ParaphraseLevel>[];
  }
});

final confusableGroupsProvider = FutureProvider<List<ConfusableGroup>>((ref) async {
  try {
    return await ref.read(confusableSourceProvider).load();
  } on Object {
    return const <ConfusableGroup>[];
  }
});

/// drill 写入口：只经 progressStoreProvider 保存，不碰其它进度字段。
final specialtyDrillWriterProvider = Provider<SpecialtyDrillWriter>(
  (ref) => SpecialtyDrillWriter(ref.read(progressStoreProvider)),
);
