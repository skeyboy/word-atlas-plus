import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'audio_progress.dart';
import 'books_controller.dart';
import 'offline_controller.dart';
import 'shelf_navigation.dart';

/// 线上书架中的 8 本占位书：仅元数据，无正文，点击提示敬请期待。
const List<_Upcoming> _upcoming = <_Upcoming>[
  _Upcoming(
    'the-old-man-and-the-sea',
    '老人与海',
    'The Old Man and the Sea',
    '欧内斯特·海明威',
    'B1',
  ),
  _Upcoming(
    'pride-and-prejudice',
    '傲慢与偏见',
    'Pride and Prejudice',
    '简·奥斯汀',
    'C1',
  ),
  _Upcoming('sherlock-holmes', '福尔摩斯探案集', 'Sherlock Holmes', '阿瑟·柯南·道尔', 'B2'),
  _Upcoming(
    'alice-in-wonderland',
    '爱丽丝漫游奇境',
    'Alice in Wonderland',
    '刘易斯·卡罗尔',
    'B2',
  ),
  _Upcoming('the-time-machine', '时间机器', 'The Time Machine', '赫伯特·乔治·威尔斯', 'B2'),
  _Upcoming(
    'the-call-of-the-wild',
    '野性的呼唤',
    'The Call of the Wild',
    '杰克·伦敦',
    'B2',
  ),
  _Upcoming('a-christmas-carol', '圣诞颂歌', 'A Christmas Carol', '查尔斯·狄更斯', 'B2'),
  _Upcoming(
    'the-great-gatsby',
    '了不起的盖茨比',
    'The Great Gatsby',
    'F. 司各特·菲茨杰拉德',
    'C1',
  ),
];

class _Upcoming {
  const _Upcoming(this.id, this.titleZh, this.title, this.authorZh, this.level);

  final String id;
  final String titleZh;
  final String title;
  final String authorZh;
  final String level;
}

@RoutePage()
class BooksPage extends ConsumerWidget {
  const BooksPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: Text(t.books.title), centerTitle: false),
      body: const BooksView(),
    );
  }
}

/// 书架内容（不含 Scaffold / AppBar）：供 ReadingPage「原版书」tab 内嵌复用，
/// 避免双层 Scaffold / AppBar。
class BooksView extends ConsumerWidget {
  const BooksView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 授权闸门：未取得译本授权的分发构建不加载远程正文。
    if (!ContentPolicy.remoteCopyrightedEnabled) {
      return SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.lock_outline,
                      size: 40,
                      color: AppPalette.of(context).muted,
                    ),
                    const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Text(
                        t.books.licenseBlocked,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                t.books.licenseNotice,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: AppPalette.of(context).muted,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final async = ref.watch(booksControllerProvider);

    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(t.books.shelfError),
            const SizedBox(height: 8),
            Text(
              '$e',
              style: TextStyle(
                color: AppPalette.of(context).muted,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => ref.invalidate(booksControllerProvider),
              child: Text(t.books.retry),
            ),
          ],
        ),
      ),
      data: (state) => RefreshIndicator(
        onRefresh: () async => ref.invalidate(booksControllerProvider),
        child: ContentWidth(
          maxWidth: 1200,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
            children: [
              Text(
                t.books.shelfHeadline,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                t.books.shelfSubtitle,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppPalette.of(context).muted,
                ),
              ),
              const SizedBox(height: 20),
              ..._continueListening(context, state),
              if (state.index.books.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 48),
                  child: Center(
                    child: Text(
                      '${t.books.emptyTitle}\n${t.books.empty}',
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              else
                LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = constraints.maxWidth >= 900
                        ? 3
                        : constraints.maxWidth >= 560
                        ? 2
                        : 1;
                    return GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        mainAxisExtent: 250,
                        crossAxisSpacing: 14,
                        mainAxisSpacing: 14,
                      ),
                      itemCount: state.index.books.length,
                      itemBuilder: (context, i) => _bookCard(
                        context,
                        ref,
                        state.index.books[i],
                        state.progress.pos[state.index.books[i].id],
                      ),
                    );
                  },
                ),
              const SizedBox(height: 28),
              Row(
                children: [
                  Text(
                    t.books.upcoming,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      t.books.upcomingHint,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppPalette.of(context).muted,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 900
                      ? 4
                      : constraints.maxWidth >= 560
                      ? 2
                      : 1;
                  return GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      mainAxisExtent: 132,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                    ),
                    itemCount: _upcoming.length,
                    itemBuilder: (context, i) =>
                        _upcomingCard(context, _upcoming[i]),
                  );
                },
              ),
              const SizedBox(height: 28),
              Center(
                child: Text(
                  t.books.licenseNotice,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppPalette.of(context).muted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 书架级「继续上次朗读」入口（跨进程恢复）。
  ///
  /// 不复用书卡上的「继续阅读」：那是每本书的 *阅读* 位置（滚动段落），
  /// 而这里只关心全局最近一次 *朗读*（含章节、句子与句内偏移），且需要在
  /// 书架顶部给用户一个明确的单条入口，而不是每本书一行小字。
  List<Widget> _continueListening(BuildContext context, BooksState state) {
    final pos = latestAudioPosition(state.progress.audio);
    if (pos == null) return const <Widget>[];
    final book = state.index.books.where((b) => b.id == pos.book).firstOrNull;
    if (book == null) return const <Widget>[];
    final meta = book.chapters.where((m) => m.n == pos.ch).firstOrNull;
    final palette = AppPalette.of(context);
    final subtitle = StringBuffer(
      '《${book.titleZh}》 · ${t.books.chapterN.replaceAll('{n}', '${pos.ch}')}',
    );
    if (pos.total > 0) {
      subtitle.write(
        ' · ${t.books.sentenceProgress.replaceAll('{i}', '${pos.index + 1}').replaceAll('{n}', '${pos.total}')}',
      );
    }
    return <Widget>[
      Card(
        color: palette.accentSoft,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => unawaited(
            context.router.pushPath(
              chapterPath(book.id, pos.ch, titleZh: meta?.titleZh),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            child: Row(
              children: [
                Icon(Icons.headphones, color: palette.onAccentSoft),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.books.resumeListening,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: palette.onAccentSoft,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle.toString(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: palette.onAccentSoft.withValues(alpha: 0.78),
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.play_circle, color: palette.onAccentSoft, size: 28),
              ],
            ),
          ),
        ),
      ),
      const SizedBox(height: 16),
    ];
  }

  Widget _bookCard(
    BuildContext context,
    WidgetRef ref,
    Book book,
    BookPos? pos,
  ) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        // 顶层 /books/:id 由宿主路由表回填 bookId，URL 与页面栈同源。
        onTap: () => unawaited(
          context.router.pushPath(
            Uri(pathSegments: <String>['', 'books', book.id]).toString(),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (pos != null)
              _PrefetchContinue(bookId: book.id, chapter: pos.ch),
            Expanded(
              child: Hero(
                tag: 'book-cover-${book.id}',
                child: CachedBookCover(bookId: book.id),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    book.titleZh,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${book.authorZh} · ${book.year}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppPalette.of(context).muted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _chip(context, book.level),
                      const SizedBox(width: 6),
                      _OfflineReadyDot(bookId: book.id),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          pos != null
                              ? '${t.books.continueReading} · ${t.books.chapterN.replaceAll('{n}', '${pos.ch}')}'
                              : '${book.chapterCount} ${t.books.chaptersUnit}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: pos != null
                                ? AppPalette.of(context).accentText
                                : AppPalette.of(context).muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _upcomingCard(BuildContext context, _Upcoming item) {
    return Card(
      child: InkWell(
        onTap: () => ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t.books.comingSoon.replaceAll('{title}', item.titleZh),
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.titleZh,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: AppPalette.of(context).muted,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                item.authorZh,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: AppPalette.of(context).muted,
                ),
              ),
              const Spacer(),
              Row(
                children: [
                  _chip(context, item.level),
                  const SizedBox(width: 8),
                  Text(t.books.upcoming, style: const TextStyle(fontSize: 12)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chip(BuildContext context, String label) {
    final palette = AppPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: palette.accentSoft,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, color: palette.onAccentSoft),
      ),
    );
  }
}

/// 书架「继续阅读」卡片出现时静默预取该章（BK-18）。
class _PrefetchContinue extends StatefulWidget {
  const _PrefetchContinue({required this.bookId, required this.chapter});

  final String bookId;
  final int chapter;

  @override
  State<_PrefetchContinue> createState() => _PrefetchContinueState();
}

class _PrefetchContinueState extends State<_PrefetchContinue> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 600), () {
      if (!mounted) return;
      unawaited(
        appLocator<BooksSource>().prefetch(widget.bookId, widget.chapter),
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// 书架封面（W3）：优先读磁盘缓存（离线可显示），未命中回退网络加载，
/// 两者都失败时降级现有占位样式。
class CachedBookCover extends ConsumerWidget {
  const CachedBookCover({super.key, required this.bookId});

  final String bookId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final file = ref.watch(bookCoverFileProvider(bookId)).value;
    final palette = AppPalette.of(context);
    final fallback = Container(
      color: palette.accentSoft,
      alignment: Alignment.center,
      child: Icon(Icons.auto_stories, color: palette.onAccentSoft, size: 40),
    );
    if (file != null && file.existsSync()) {
      return Image.file(
        file,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Image.network(
          ref.watch(booksSourceProvider).coverUrl(bookId, thumb: true),
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => fallback,
        ),
      );
    }
    return Image.network(
      ref.watch(booksSourceProvider).coverUrl(bookId, thumb: true),
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => fallback,
    );
  }
}

/// 整书离线包角标（W5）：已就绪 / 部分缓存（n/总 章）/ 隐藏。
class _OfflineReadyDot extends ConsumerWidget {
  const _OfflineReadyDot({required this.bookId});

  final String bookId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final manager = ref.watch(bookOfflineManagerProvider);
    if (manager == null || !ContentPolicy.remoteCopyrightedEnabled) {
      return const SizedBox.shrink();
    }
    final offline = ref.watch(offlinePackStateProvider(bookId)).value;
    if (offline == null || offline.phase == OfflinePackPhase.notDownloaded) {
      return const SizedBox.shrink();
    }
    if (offline.phase == OfflinePackPhase.ready) {
      return Icon(
        Icons.cloud_done_outlined,
        size: 14,
        color: AppPalette.of(context).accentText,
        semanticLabel: t.books.offlineReady,
      );
    }
    return Tooltip(
      message: offline.i18nLabel,
      child: Icon(
        Icons.sync,
        size: 14,
        color: AppPalette.of(context).muted,
        semanticLabel: offline.i18nLabel,
      ),
    );
  }
}
