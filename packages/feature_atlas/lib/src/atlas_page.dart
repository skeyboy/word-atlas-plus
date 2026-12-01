import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'atlas_controller.dart';
import 'word_detail_sheet.dart';

@RoutePage()
class AtlasPage extends ConsumerStatefulWidget {
  const AtlasPage({super.key});

  @override
  ConsumerState<AtlasPage> createState() => _AtlasPageState();
}

class _AtlasPageState extends ConsumerState<AtlasPage> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final async = ref.watch(atlasControllerProvider);
    final progress = ref.watch(progressStreamProvider).value ?? const Progress();
    final scheduler = ref.watch(fsrsSchedulerProvider);

    return Scaffold(
      appBar: AppBar(title: Text(t.atlas.title), centerTitle: false),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('${t.common.loading} · $e')),
        data: (s) => ContentWidth(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: TextField(
                  controller: _search,
                  decoration: InputDecoration(
                    hintText: t.common.search,
                    prefixIcon: const Icon(Icons.search),
                  ),
                  onChanged: ref.read(atlasControllerProvider.notifier).setQuery,
                ),
              ),
              _filters(context, s, t),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: s.filtered.length,
                  itemBuilder: (context, i) {
                    final ref = s.filtered[i];
                    return WordTile(
                      ref: ref,
                      levelLabel: s.info.cefr[ref.cefr],
                      topicLabel: s.info.topics[ref.topic][1],
                      isMastered: scheduler.isMastered(progress.cards[ref.id]),
                      onTap: () => showWordDetail(context, ref.id),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _filters(BuildContext context, AtlasState s, Translations t) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            FilterChip(
              label: Text(t.common.all),
              selected: s.level == null,
              onSelected: (_) => ref.read(atlasControllerProvider.notifier).setLevel(null),
            ),
            const SizedBox(width: 8),
            ...s.info.cefr.map(
              (l) => Padding(
                padding: const EdgeInsets.only(right: 8),
                child: FilterChip(
                  label: Text(l),
                  selected: s.level == l,
                  onSelected: (_) => ref.read(atlasControllerProvider.notifier).setLevel(l),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
