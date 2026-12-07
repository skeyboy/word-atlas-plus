import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_atlas/feature_atlas.dart'
    show ExampleSentences, showWordDetail;
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

/// 今日一词卡：日期哈希选词，词条从 chunk 懒加载，失败时用 refs 数据降级。
///
/// 词条加载完成后展示例句与逐句播放；点单词本身打开词卡详情，
/// 不再把整张卡当成「跳图鉴」入口。
class WordOfDayCard extends ConsumerStatefulWidget {
  const WordOfDayCard({
    super.key,
    required this.word,
    required this.chunkSize,
  });

  final WordRef word;
  final int chunkSize;

  @override
  ConsumerState<WordOfDayCard> createState() => _WordOfDayCardState();
}

class _WordOfDayCardState extends ConsumerState<WordOfDayCard> {
  WordEntry? _entry;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant WordOfDayCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.word.id != widget.word.id) {
      _entry = null;
      _load();
    }
  }

  Future<void> _load() async {
    final id = widget.word.id;
    try {
      final chunk = await ref
          .read(atlasSourceProvider)
          .loadChunk(widget.word.order ~/ widget.chunkSize);
      WordEntry? found;
      for (final entry in chunk) {
        if (entry.id == id) {
          found = entry;
          break;
        }
      }
      if (mounted && found != null) setState(() => _entry = found);
    } catch (_) {
      // 词条加载失败时保留 refs 数据与读音按钮，不阻断页面。
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final word = widget.word;
    final entry = _entry ?? _fallbackEntry(word);
    // 音频位以词条为准；降级时沿用 refs 的位标记。
    final media = _entry != null && _entry!.m != 0 ? _entry!.m : word.media;
    final source = ref.read(atlasSourceProvider);
    // 插画风格与图鉴/词卡统一跟随 AppSettings.illus（私有词库透传词条地址）。
    final image = ref.watch(illusImageUrlProvider((id: word.id, thumb: true)));

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 2.6,
            child: Image.network(
              image,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _imageFallback(dark),
              loadingBuilder: (context, child, progress) =>
                  progress == null ? child : _imageFallback(dark),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.auto_awesome_rounded,
                      size: 14,
                      color: AppPalette.of(context).accentText,
                    ),
                    const SizedBox(width: 6),
                    Text(t.today.wordOfDay, style: theme.textTheme.bodySmall),
                  ],
                ),
                const SizedBox(height: 6),
                Semantics(
                  button: true,
                  label: word.word,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      key: const ValueKey('wotd-word'),
                      onTap: () => showWordDetail(context, word.id),
                      child: Text(
                        word.word,
                        style: theme.textTheme.headlineMedium?.copyWith(
                          decoration: TextDecoration.underline,
                          decorationColor: AppPalette.of(context).accentText,
                          decorationThickness: 1.5,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '/${word.ipa}/',
                  style: theme.textTheme.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Text(
                  word.zh,
                  style: theme.textTheme.bodyMedium,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 10),
                AudioBar(
                  entry: entry,
                  audioUrl: (kind) => source.audioUrl(word.id, kind, media),
                ),
                if (_entry != null && _entry!.ex.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  ExampleSentences(
                    key: const ValueKey('wotd-examples'),
                    entry: _entry!,
                    showHeading: false,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _imageFallback(bool dark) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? [
                  AppPalette.of(context).card,
                  AppPalette.of(context).accent.withValues(alpha: 0.18),
                ]
              : [
                  AppPalette.of(context).accentSoft.withValues(alpha: 0.7),
                  AppPalette.of(context).card,
                ],
        ),
      ),
      alignment: Alignment.center,
      child: Icon(
        Icons.auto_stories_rounded,
        size: 38,
        color: AppPalette.of(context).accentText,
      ),
    );
  }

  /// 词条不可用时以 refs 数据构造最小词条，保证发音按钮仍可工作。
  WordEntry _fallbackEntry(WordRef word) => WordEntry(
    id: word.id,
    w: word.word,
    uk: word.ipa,
    us: word.ipa,
    senses: const <Sense>[],
    ex: const <Example>[],
  );
}
