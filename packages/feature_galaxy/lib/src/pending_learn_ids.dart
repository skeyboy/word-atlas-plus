import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'pending_learn_ids.g.dart';

/// Today / Galaxy 设置待学词后，通过命名路由打开 LearnPage。
@riverpod
class PendingLearnIds extends _$PendingLearnIds {
  @override
  String build() => '';

  void set(String ids) => state = ids;
}
