import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_atlas/feature_atlas.dart';
import 'package:word_atlas_feature_books/feature_books.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'reading_controller.dart';
import 'reading_offline_download.dart';
import 'reading_recommend.dart';

String _cefrLabel(Translations t, int cefr) => switch (cefr) {
  0 => t.reading.cefr0,
  1 => t.reading.cefr1,
  2 => t.reading.cefr2,
  3 => t.reading.cefr3,
  4 => t.reading.cefr4,
  5 => t.reading.cefr5,
  _ => 'CEFR $cefr',
};

// 离线包文案：slang 为纯字符串 getter，占位符用 replaceAll 回填。
String readingOfflinePackLabelI18n(Translations t, int cached, int total) => t
    .reading
    .offlinePackLabel
    .replaceAll('{cached}', '$cached')
    .replaceAll('{total}', '$total');

String readingOfflineBadgeI18n(Translations t) => t.reading.offlineBadge;

String readingOfflineProgressI18n(Translations t, int done, int total) => t
    .reading
    .offlineProgress
    .replaceAll('{done}', '$done')
    .replaceAll('{total}', '$total');

String? readingOfflineFailureI18n(Translations t, int failed) =>
    failed == 0 ? null : t.reading.offlineFailed.replaceAll('{n}', '$failed');

@RoutePage()
class ReadingPage extends ConsumerStatefulWidget {
  const ReadingPage({super.key});

  @override
  ConsumerState<ReadingPage> createState() => _ReadingPageState();
}

class _ReadingPageState extends ConsumerState<ReadingPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  int _shelfSeq = 0;

  @override
  void initState() {
    super.initState();
    // 深链 ?tab=books 只在页面首次创建时生效；从章节页「回到书架」时
    // ReadingPage 已常驻，由 booksShelfRequestProvider 把内层 tab 切回来。
    final requestedSeq = ref.read(booksShelfRequestProvider);
    final fromQuery = context.routeData.queryParams.optString('tab') == 'books';
    _shelfSeq = requestedSeq;
    _tabs = TabController(
      length: 2,
      initialIndex: requestedSeq > 0 || fromQuery ? 1 : 0,
      vsync: this,
    );
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    ref.listen(booksShelfRequestProvider, (_, next) {
      if (next <= _shelfSeq) return;
      _shelfSeq = next;
      if (_tabs.index != 1) _tabs.animateTo(1);
    });
    return Scaffold(
      appBar: AppBar(
        title: Text(t.nav.read),
        centerTitle: false,
        bottom: TabBar(
          controller: _tabs,
          tabs: [
            Tab(text: t.reading.tabShort),
            Tab(text: t.reading.tabBooks),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: const [_ShortReadingTab(), BooksView()],
      ),
    );
  }
}

class _ShortReadingTab extends ConsumerStatefulWidget {
  const _ShortReadingTab();

  @override
  ConsumerState<_ShortReadingTab> createState() => _ShortReadingTabState();
}

class _ShortReadingTabState extends ConsumerState<_ShortReadingTab> {
  int? _cefrFilter;
  int _visibleCount = readingPageSize;

  @override
  void initState() {
    super.initState();
    // 离线角标异步补齐，不进入 controller.build 的等待链。
    Future<void>.microtask(
      () => ref.read(readingControllerProvider.notifier).loadOfflineIds(),
    );
  }

  void _selectCefr(int? cefr) {
    if (_cefrFilter == cefr) return;
    setState(() {
      _cefrFilter = cefr;
      _visibleCount = readingPageSize;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final async = ref.watch(readingControllerProvider);
    final manager = ref.watch(readingOfflineManagerProvider);
    // 离线下载状态住在进程级下载器里：切走再回来，进度 / 失败篇数仍可查。
    final download = ref.watch(readingOfflineDownloadProvider);
    // 下载轮结束（含后台续传完成）后刷新磁盘角标。
    ref.listen(readingOfflineDownloadProvider, (prev, next) {
      if (prev?.progress != null && next.progress == null) {
        ref.read(readingControllerProvider.notifier).loadOfflineIds();
      }
    });
    final progress =
        ref.watch(progressStreamProvider).value ?? const Progress();
    final refs = ref.watch(atlasControllerProvider).value?.refs;
    final orderMap = <String, int>{
      for (final wordRef in refs ?? const <WordRef>[])
        wordRef.id: wordRef.order,
    };
    int order(String id) => orderMap[id] ?? -1;

    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => _StatusView(
        icon: Icons.error_outline,
        iconColor: AppPalette.of(context).danger,
        title: t.reading.errorTitle,
        body: t.reading.errorBody,
        detail: '$e',
        actions: [
          FilledButton(
            onPressed: () =>
                ref.read(readingControllerProvider.notifier).retryIndex(),
            child: Text(t.reading.retry),
          ),
          OutlinedButton(
            onPressed: () => context.router.pop(),
            child: Text(t.reading.backToday),
          ),
        ],
      ),
      data: (state) {
        if (state.items.isEmpty) {
          return _StatusView(
            icon: Icons.article_outlined,
            iconColor: AppPalette.of(context).accentText,
            title: t.reading.emptyTitle,
            body: t.reading.emptyBody,
            actions: [
              OutlinedButton(
                onPressed: () => context.router.pop(),
                child: Text(t.reading.backToday),
              ),
            ],
          );
        }

        final kinds = state.items.map((e) => e.cefr).toSet().toList()..sort();
        final selected = _cefrFilter != null && kinds.contains(_cefrFilter)
            ? _cefrFilter
            : null;
        final learned = progress.cards.keys.toSet();
        final filtered = filterReadings(state.items, selected);
        final ranked = rankReadings(filtered, learned, progress.drills, order);
        final visible = visibleReadings(ranked, _visibleCount);
        final remaining = ranked.length - visible.length;
        final practiced = practicedReadingCount(state.items, progress.drills);
        final offlineProgress = download.progress;

        return ContentWidth(
          maxWidth: 900,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.reading.libraryEyebrow,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppPalette.of(context).accentText,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      t.reading.libraryCount
                          .replaceAll('{n}', '${state.items.length}')
                          .replaceAll('{m}', '$practiced'),
                      style: TextStyle(
                        fontSize: 12,
                        color: AppPalette.of(context).muted,
                      ),
                    ),
                    if (manager != null) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          OutlinedButton.icon(
                            onPressed: offlineProgress != null
                                ? null
                                : () => ref
                                      .read(readingOfflineDownloadProvider
                                          .notifier)
                                      .start(
                                        state.items.map((e) => e.id).toList(),
                                      ),
                            icon: const Icon(Icons.download_outlined, size: 16),
                            label: Text(
                              readingOfflinePackLabelI18n(
                                t,
                                state.offlineIds.length,
                                state.items.length,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              offlineProgress != null
                                  ? readingOfflineProgressI18n(
                                      t,
                                      offlineProgress.$1,
                                      offlineProgress.$2,
                                    )
                                  : readingOfflineFailureI18n(
                                          t,
                                          download.lastResult?.failed.length ??
                                              0,
                                        ) ??
                                        '',
                              style: TextStyle(
                                fontSize: 11,
                                color: offlineProgress != null
                                    ? AppPalette.of(context).accentText
                                    : AppPalette.of(context).muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (offlineProgress != null) ...[
                        const SizedBox(height: 6),
                        LinearProgressIndicator(
                          value: offlineProgress.$2 == 0
                              ? null
                              : (offlineProgress.$1 / offlineProgress.$2)
                                    .clamp(0.0, 1.0)
                                    .toDouble(),
                          minHeight: 4,
                          color: AppPalette.of(context).accentText,
                          backgroundColor: AppPalette.of(context).border,
                        ),
                      ],
                    ],
                    if (kinds.length > 1) ...[
                      const SizedBox(height: 14),
                      Text(
                        t.reading.filterTitle,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            ChoiceChip(
                              label: Text(t.reading.filterAll),
                              selected: selected == null,
                              visualDensity: VisualDensity.compact,
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              onSelected: (_) => _selectCefr(null),
                            ),
                            for (final cefr in kinds) ...[
                              const SizedBox(width: 8),
                              ChoiceChip(
                                label: Text(_cefrLabel(t, cefr)),
                                selected: selected == cefr,
                                visualDensity: VisualDensity.compact,
                                materialTapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                                onSelected: (_) => _selectCefr(cefr),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                  itemCount: visible.length + (remaining > 0 ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index >= visible.length) {
                      final next = remaining < readingPageSize
                          ? remaining
                          : readingPageSize;
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Center(
                          child: OutlinedButton(
                            onPressed: () => setState(
                              () => _visibleCount += readingPageSize,
                            ),
                            child: Text(
                              t.reading.loadMore.replaceAll('{n}', '$next'),
                            ),
                          ),
                        ),
                      );
                    }
                    final item = visible[index];
                    return _ReadingCard(
                      item: item,
                      learned: learnedWordCount(item, learned),
                      total: item.ids.length,
                      practiced: isReadingPracticed(progress.drills, item.id),
                      current: state.detail?.id == item.id,
                      offline: state.offlineIds.contains(item.id),
                      // 顶层 /article/:id：path 回填 id，URL 与页面栈同源。
                      onTap: () => unawaited(
                        context.router.pushPath(
                          Uri(
                            pathSegments: <String>['', 'article', item.id],
                          ).toString(),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ReadingCard extends StatelessWidget {
  const _ReadingCard({
    required this.item,
    required this.learned,
    required this.total,
    required this.practiced,
    required this.current,
    required this.offline,
    required this.onTap,
  });

  final ReadingMeta item;
  final int learned;
  final int total;
  final bool practiced;
  final bool current;
  final bool offline;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final double ratio = total == 0
        ? 0.0
        : (learned / total).clamp(0.0, 1.0).toDouble();
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.titleZh,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppPalette.of(context).muted,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Chip(
                          label: Text(
                            _cefrLabel(t, item.cefr),
                            style: const TextStyle(fontSize: 11),
                          ),
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                        ),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 180),
                          child: Text(
                            item.topic,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: AppPalette.of(context).muted,
                            ),
                          ),
                        ),
                        if (offline) ...[
                          Chip(
                            avatar: const Icon(Icons.offline_bolt, size: 13),
                            label: Text(
                              readingOfflineBadgeI18n(t),
                              style: const TextStyle(fontSize: 11),
                            ),
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: LinearProgressIndicator(
                            value: ratio,
                            minHeight: 4,
                            color: AppPalette.of(context).accentText,
                            backgroundColor: AppPalette.of(context).border,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 3,
                          child: Text(
                            t.reading.learnedCount
                                .replaceAll('{a}', '$learned')
                                .replaceAll('{m}', '$total'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: AppPalette.of(context).muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(
                          practiced
                              ? Icons.check_circle
                              : Icons.circle_outlined,
                          size: 14,
                          color: practiced
                              ? AppPalette.of(context).success
                              : AppPalette.of(context).muted,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          practiced
                              ? t.reading.practiced
                              : t.reading.notPracticed,
                          style: TextStyle(
                            fontSize: 11,
                            color: practiced
                                ? AppPalette.of(context).success
                                : AppPalette.of(context).muted,
                          ),
                        ),
                        if (current) ...[
                          const SizedBox(width: 10),
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppPalette.of(context).accentSoft,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                t.reading.practicing,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: AppPalette.of(context).onAccentSoft,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Padding(
                padding: const EdgeInsets.only(top: 18),
                child: Icon(
                  Icons.chevron_right,
                  color: AppPalette.of(context).muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusView extends StatelessWidget {
  const _StatusView({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.body,
    required this.actions,
    this.detail,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String body;
  final String? detail;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Center(
    child: ContentWidth(
      maxWidth: 480,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(icon, size: 48, color: iconColor),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              body,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: AppPalette.of(context).muted,
              ),
            ),
            if (detail != null && detail!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                detail!,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: AppPalette.of(context).muted,
                ),
              ),
            ],
            const SizedBox(height: 20),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: actions,
            ),
          ],
        ),
      ),
    ),
  );
}
