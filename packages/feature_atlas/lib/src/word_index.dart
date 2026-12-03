import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';

import 'atlas_controller.dart';

/// 例句点按查词用的词形索引：小写原形 → 词条 id。
///
/// 短文正文带 `[[id|text]]` 标记，词卡例句只是纯字符串，只能反查词库；
/// [resolveWordId] 负责把 declined / studies 这类屈折形式落回原形。
final wordFormIndexProvider = Provider<Map<String, String>>((ref) {
  final refs = ref.watch(atlasControllerProvider).value?.refs;
  if (refs == null || refs.isEmpty) return const <String, String>{};
  final index = <String, String>{};
  for (final wordRef in refs) {
    index.putIfAbsent(normalize(wordRef.word), () => wordRef.id);
  }
  return index;
});
