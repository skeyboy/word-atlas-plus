import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'article_page.dart';
import 'reading_controller.dart';

const List<String> _cefrLabels = ['入门', '基础', '进阶', '中高级', '高级', '熟练'];

@RoutePage()
class ReadingPage extends ConsumerWidget {
  const ReadingPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Translations.of(context);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(t.nav.read),
          centerTitle: false,
          bottom: const TabBar(
            tabs: [
              Tab(text: '短文'),
              Tab(text: '原版书'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            _ShortReadingTab(),
            _BooksPlaceholderTab(),
          ],
        ),
      ),
    );
  }
}

class _ShortReadingTab extends ConsumerWidget {
  const _ShortReadingTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(readingControllerProvider);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('短文暂时没能打开'),
            const SizedBox(height: 8),
            Text('$e', style: TextStyle(fontSize: 12, color: AppColors.muted)),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => ref.read(readingControllerProvider.notifier).retryIndex(),
              child: const Text('重试'),
            ),
          ],
        ),
      ),
      data: (state) {
        if (state.items.isEmpty) {
          return const Center(child: Text('短文还在路上，暂时没有可读内容。'));
        }
        final groups = <int, List<ReadingMeta>>{};
        for (final item in state.items) {
          groups.putIfAbsent(item.cefr, () => <ReadingMeta>[]).add(item);
        }
        final keys = groups.keys.toList()..sort();
        return ContentWidth(
          maxWidth: 900,
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
            itemCount: keys.length * 2,
            itemBuilder: (context, index) {
              final section = index ~/ 2;
              final cefr = keys[section];
              if (index.isOdd) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Column(
                    children: [
                      for (final item in groups[cefr]!)
                        Card(
                          child: ListTile(
                            title: Text(item.titleZh, maxLines: 1),
                            subtitle: Text(
                              '${item.title} · ${item.topic}',
                              maxLines: 1,
                              style: TextStyle(fontSize: 12, color: AppColors.muted),
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => ArticlePage(id: item.id),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              }
              return Padding(
                padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
                child: Row(
                  children: [
                    Text(
                      _label(cefr),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${groups[cefr]!.length} 篇',
                      style: TextStyle(fontSize: 12, color: AppColors.muted),
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }

  String _label(int cefr) => cefr >= 0 && cefr < _cefrLabels.length
      ? _cefrLabels[cefr]
      : 'CEFR $cefr';
}

class _BooksPlaceholderTab extends StatelessWidget {
  const _BooksPlaceholderTab();

  @override
  Widget build(BuildContext context) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.auto_stories, size: 56, color: AppColors.gold),
            const SizedBox(height: 16),
            const Text(
              '书房建设中',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              '原版书已独立为书架入口，稍后接入阅读页。',
              style: TextStyle(color: AppColors.muted, fontSize: 13),
            ),
          ],
        ),
      );
}
