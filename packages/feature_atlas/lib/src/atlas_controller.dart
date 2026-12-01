import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'atlas_filter.dart';

part 'atlas_controller.g.dart';

class AtlasState {
  AtlasState({
    required this.info,
    required this.refs,
    this.query = '',
    this.level,
    this.topic,
  });

  final AtlasInfo info;
  final List<WordRef> refs;
  final String query;
  final String? level;
  final String? topic;

  /// 过滤结果缓存：状态不可变，实例创建后只计算一次（约 7300 词全量扫描）。
  /// 此前是 getter，每次访问都重新 O(n) 扫描，滚动与计数会反复触发。
  late final List<WordRef> filtered = filterWordRefs(
    refs: refs,
    info: info,
    query: query,
    level: level,
    topic: topic,
  );

  AtlasState copyWith({String? query, String? level, String? topic, bool clearLevel = false, bool clearTopic = false}) =>
      AtlasState(
        info: info,
        refs: refs,
        query: query ?? this.query,
        level: clearLevel ? null : (level ?? this.level),
        topic: clearTopic ? null : (topic ?? this.topic),
      );
}

@riverpod
class AtlasController extends _$AtlasController {
  @override
  Future<AtlasState> build() async {
    final source = ref.watch(atlasSourceProvider);
    final info = await source.loadIndex();
    final refs = await source.loadWordRefs();
    return AtlasState(info: info, refs: refs);
  }

  void setQuery(String q) => state = AsyncData(state.requireValue.copyWith(query: q));
  void setLevel(String? l) => state = AsyncData(state.requireValue.copyWith(level: l, clearLevel: l == null));
  void setTopic(String? t) => state = AsyncData(state.requireValue.copyWith(topic: t, clearTopic: t == null));

  Future<WordEntry?> entry(String id) async {
    final source = ref.read(atlasSourceProvider);
    final s = state.value;
    if (s == null) return null;
    final chunk = s.refs.firstWhere((r) => r.id == id).order ~/ s.info.chunk;
    final list = await source.loadChunk(chunk);
    return list.firstWhere((e) => e.id == id, orElse: () => list.first);
  }

  String? imageUrl(String id) => ref.read(atlasSourceProvider).imageUrl(id, thumb: true);
}
