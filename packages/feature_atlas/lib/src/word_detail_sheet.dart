import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_network/network.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'atlas_controller.dart';

/// 词卡详情：图鉴列表与星图共用。
Future<void> showWordDetail(BuildContext context, String id) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => WordDetailSheet(id: id),
    );

class WordDetailSheet extends ConsumerWidget {
  const WordDetailSheet({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Translations.of(context);
    final async = ref.watch(_entryProvider(id));
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (_, controller) => async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (entry) => SingleChildScrollView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (MediaFlag.has(entry.m, MediaFlag.img))
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: CachedNetworkImage(
                    imageUrl: RemoteAtlasSource.imageUrlStatic(id),
                    width: double.infinity,
                    height: 200,
                    fit: BoxFit.cover,
                    errorWidget: (_, __, ___) => const SizedBox(height: 200),
                  ),
                ),
              const SizedBox(height: 16),
              Text(entry.w, style: Theme.of(context).textTheme.displayLarge),
              const SizedBox(height: 4),
              Text('${entry.uk}   ${entry.us}', style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 12),
              AudioBar(
                entry: entry,
                audioUrl: (kind) => switch (kind) {
                  'uk' when MediaFlag.has(entry.m, MediaFlag.uk) => _audio(id, 'uk'),
                  'us' when MediaFlag.has(entry.m, MediaFlag.us) => _audio(id, 'us'),
                  'ex' when MediaFlag.has(entry.m, MediaFlag.ex) => _audio(id, 'ex'),
                  _ => null,
                },
              ),
              const SizedBox(height: 20),
              _section(t.word.definition, entry.senses.map((s) => '${s.pos} ${s.zh} — ${s.en}').toList()),
              if (entry.ex.isNotEmpty)
                _section(t.word.examples, entry.ex.map((e) => '${e.en}\n${e.zh}').toList()),
              if (entry.col.isNotEmpty) _section(t.word.collocations, entry.col),
              if (entry.fam.isNotEmpty) _section(t.word.family, entry.fam),
              if (entry.syn.isNotEmpty) _section(t.word.synonyms, entry.syn),
              if (entry.ant.isNotEmpty) _section(t.word.antonyms, entry.ant),
              if (entry.tip.isNotEmpty) _section(t.word.tip, [entry.tip]),
              if (entry.note.isNotEmpty) _section(t.word.tip, [entry.note]),
            ],
          ),
        ),
      ),
    );
  }

  static String _audio(String id, String kind) => 'https://0xlei.tech/words/atlas/audio/$kind/$id.mp3';

  Widget _section(String title, List<String> lines) => Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeader(title: title),
            ...lines.map((l) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(l, style: const TextStyle(height: 1.5)),
                )),
          ],
        ),
      );
}

final _entryProvider = FutureProvider.family<WordEntry, String>((ref, id) async {
  final state = ref.watch(atlasControllerProvider).value;
  if (state == null) throw StateError('Atlas not loaded');
  final source = ref.read(atlasSourceProvider);
  final chunk = state.refs.firstWhere((r) => r.id == id).order ~/ state.info.chunk;
  final list = await source.loadChunk(chunk);
  return list.firstWhere((e) => e.id == id, orElse: () => list.first);
});
