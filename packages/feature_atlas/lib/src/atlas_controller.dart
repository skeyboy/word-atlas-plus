import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

part 'atlas_controller.g.dart';

class AtlasState {
  const AtlasState({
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

  List<WordRef> get filtered {
    final q = query.trim().toLowerCase();
    return refs.where((r) {
      if (level != null && info.cefr[r.cefr] != level) return false;
      if (topic != null && info.topics[r.topic][0] != topic) return false;
      if (q.isEmpty) return true;
      return r.word.toLowerCase().contains(q) || r.zh.contains(query.trim());
    }).toList(growable: false);
  }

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
