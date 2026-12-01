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
        data: (entry) => _content(context, ref, t, entry, controller),
      ),
    );
  }

  Widget _content(
    BuildContext context,
    WidgetRef ref,
    Translations t,
    WordEntry entry,
    ScrollController controller,
  ) {
    final source = ref.read(atlasSourceProvider);
    final theme = Theme.of(context);
    final imageUrl = entry.media?.img ?? RemoteAtlasSource.imageUrlStatic(id);
    final hasImage = MediaFlag.has(entry.m, MediaFlag.img) || entry.media?.img != null;

    return SingleChildScrollView(
      controller: controller,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hasImage)
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: CachedNetworkImage(
                imageUrl: imageUrl,
                width: double.infinity,
                height: 200,
                fit: BoxFit.cover,
                placeholder: (_, __) => Container(
                  height: 200,
                  color: AppColors.border,
                  child: const Center(child: CircularProgressIndicator()),
                ),
                errorWidget: (_, __, ___) => const SizedBox(height: 200),
              ),
            ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: Text(entry.w, style: theme.textTheme.displayLarge)),
              if (entry.cefr.isNotEmpty)
                Chip(
                  label: Text(entry.cefr),
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 16,
            children: [
              Text('${t.word.uk}  ${entry.uk}', style: theme.textTheme.bodyMedium),
              Text('${t.word.us}  ${entry.us}', style: theme.textTheme.bodyMedium),
            ],
          ),
          const SizedBox(height: 12),
          AudioBar(
            entry: entry,
            audioUrl: (kind) => source.audioUrl(id, kind, entry.m),
          ),
          _senses(entry.senses, t),
          if (entry.ex.isNotEmpty) _examples(entry.ex, t),
          if (entry.col.isNotEmpty) _section(t.word.collocations, entry.col),
          if (entry.fam.isNotEmpty) _section(t.word.family, entry.fam),
          if (entry.syn.isNotEmpty) _section(t.word.synonyms, entry.syn),
          if (entry.ant.isNotEmpty) _section(t.word.antonyms, entry.ant),
          if (entry.tip.isNotEmpty) _section(t.word.tip, [entry.tip]),
          if (entry.note.isNotEmpty) _section(t.word.tip, [entry.note]),
        ],
      ),
    );
  }

  Widget _senses(List<Sense> senses, Translations t) => Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeader(title: t.word.definition),
            ...senses.map(
              (s) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (s.pos.isNotEmpty)
                          Container(
                            margin: const EdgeInsets.only(right: 8, top: 2),
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.goldSoft,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              s.pos,
                              style: const TextStyle(fontSize: 11, color: AppColors.ink),
                            ),
                          ),
                        Expanded(child: Text(s.zh, style: const TextStyle(height: 1.5))),
                      ],
                    ),
                    if (s.en.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2, left: 2),
                        child: Text(
                          s.en,
                          style: const TextStyle(height: 1.4, color: AppColors.muted),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );

  Widget _examples(List<Example> examples, Translations t) => Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeader(title: t.word.examples),
            ...examples.map(
              (e) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      e.en,
                      style: const TextStyle(height: 1.5, fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      e.zh,
                      style: const TextStyle(height: 1.5, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );

  Widget _section(String title, List<String> lines) => Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeader(title: title),
            ...lines.map(
              (l) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(l, style: const TextStyle(height: 1.5)),
              ),
            ),
          ],
        ),
      );
}

final _entryProvider = FutureProvider.family<WordEntry, String>((ref, id) async {
  final state = ref.watch(atlasControllerProvider).value;
  if (state == null) throw StateError('Atlas not loaded');
  final source = ref.read(atlasSourceProvider);
  final wordRef = state.refs.firstWhere((r) => r.id == id);
  final list = await source.loadChunk(wordRef.order ~/ state.info.chunk);
  return list.firstWhere((e) => e.id == id, orElse: () => list.first);
});
