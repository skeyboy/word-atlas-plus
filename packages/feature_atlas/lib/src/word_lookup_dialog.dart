import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'word_detail_content.dart';
import 'word_detail_sheet.dart';

/// 查词卡：词光短文里的重点词、词卡例句里的单词共用同一张卡。
///
/// 与词卡详情 [showWordDetail] 不同，这里只承载「看一眼释义 + 听发音 + 跳到
/// 完整词卡」三件事，因此做成屏幕居中的小弹框：点击卡片外部（barrier）或按
/// ESC 即可取消，桌面与移动端表现一致。
Future<void> showWordLookup(BuildContext context, String id, {String? word}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierColor: Colors.black.withValues(alpha: 0.4),
    builder: (_) => WordLookupDialog(id: id, fallbackWord: word),
  );
}

/// [showWordLookup] 的内容卡片，独立暴露以便测试与复用。
class WordLookupDialog extends ConsumerWidget {
  const WordLookupDialog({super.key, required this.id, this.fallbackWord});

  final String id;

  /// 词条加载完成前用于无障碍标签与兜底显示的词形。
  final String? fallbackWord;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Translations.of(context);
    final async = ref.watch(wordEntryProvider(id));
    final word = fallbackWord ?? id;
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 26, vertical: 40),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: CallbackShortcuts(
          bindings: <ShortcutActivator, VoidCallback>{
            const SingleActivator(LogicalKeyboardKey.escape): () =>
                Navigator.of(context).maybePop(),
          },
          child: Focus(
            autofocus: true,
            child: Semantics(
              container: true,
              label: word,
              child: _surface(
                context,
                async.when(
                  loading: () => const SizedBox(
                    height: 168,
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (e, _) => SizedBox(
                    height: 168,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text(
                          t.lookup.error,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppPalette.of(context).muted),
                        ),
                      ),
                    ),
                  ),
                  data: (entry) => _body(context, ref, t, entry),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 卡片外壳：圆角 + 细边 + 柔和投影，深浅主题各自取色板。
  Widget _surface(BuildContext context, Widget child) {
    final cs = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: cs.outline.withValues(alpha: 0.7)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 30,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: ClipRRect(borderRadius: BorderRadius.circular(22), child: child),
    );
  }

  Widget _body(
    BuildContext context,
    WidgetRef ref,
    Translations t,
    WordEntry entry,
  ) {
    final cs = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final source = ref.read(atlasSourceProvider);
    final wordFont = ref.watch(appSettingsProvider.select((s) => s.wordFont));
    // 缩略图风格与词卡/网格统一跟随 AppSettings.illus。
    final illusStyle = ref.watch(appSettingsProvider.select((s) => s.illus));
    final classicIds = ref.watch(classicIllusIdsProvider).value;
    final word = entry.w.isEmpty ? (fallbackWord ?? id) : entry.w;
    final ipa = _trimSlashes(entry.uk.isNotEmpty ? entry.uk : entry.us);
    final sense = entry.senses.isEmpty ? null : entry.senses.first;
    final imageUrl =
        entry.media?.img ??
        illusImageUrl(classicIds, id, thumb: true, style: illusStyle);
    final hasImage =
        entry.media?.img != null || MediaFlag.has(entry.m, MediaFlag.img);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 14, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  width: 64,
                  height: 64,
                  child: hasImage
                      ? CachedNetworkImage(
                          imageUrl: imageUrl,
                          fit: BoxFit.cover,
                          placeholder: (_, __) => Container(
                            color: AppPalette.of(context).accentSoft,
                          ),
                          errorWidget: (_, __, ___) => _imageFallback(context),
                        )
                      : _imageFallback(context),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        word,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.wordStyle(
                          wordFont,
                          fontSize: 26,
                          color: cs.onSurface,
                        ),
                      ),
                      if (ipa.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            '/$ipa/',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: AppPalette.of(context).muted,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: IconButton(
                  tooltip: t.common.close,
                  iconSize: 20,
                  visualDensity: VisualDensity.compact,
                  color: AppPalette.of(context).muted,
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (sense != null)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (sense.pos.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(right: 8, top: 3),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppPalette.of(context).accentSoft,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      sense.pos,
                      style: TextStyle(
                        fontSize: 11,
                        color: AppPalette.of(context).onAccentSoft,
                      ),
                    ),
                  ),
                Expanded(
                  child: Text(
                    sense.zh,
                    style: TextStyle(
                      fontSize: 16,
                      height: 1.45,
                      color: cs.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          const SizedBox(height: 20),
          Row(
            children: [
              _LookupAudioButton(id: id, entry: entry, source: source),
              const Spacer(),
              OutlinedButton(
                onPressed: () {
                  final navigator = Navigator.of(context);
                  navigator.pop();
                  showWordDetail(navigator.context, id);
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: cs.onSurface,
                  minimumSize: const Size(0, 42),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  side: BorderSide(color: cs.outline),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(t.lookup.card),
              ),
              const SizedBox(width: 6),
            ],
          ),
        ],
      ),
    );
  }

  Widget _imageFallback(BuildContext context) => Container(
    color: AppPalette.of(context).accentSoft,
    child: Icon(
      Icons.image_not_supported,
      size: 24,
      color: AppPalette.of(context).onAccentSoft,
    ),
  );

  /// 词库里的音标自带 `/.../`，这里去掉后再统一加一层，避免 `//kləʊðz//`。
  static String _trimSlashes(String ipa) {
    var value = ipa.trim();
    while (value.startsWith('/')) {
      value = value.substring(1);
    }
    while (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    return value.trim();
  }
}

/// 「播放发音」胶囊：整张卡只保留一个发音入口，英音缺失时回落到美音。
class _LookupAudioButton extends StatefulWidget {
  const _LookupAudioButton({
    required this.id,
    required this.entry,
    required this.source,
  });

  final String id;
  final WordEntry entry;
  final AtlasSource source;

  @override
  State<_LookupAudioButton> createState() => _LookupAudioButtonState();
}

class _LookupAudioButtonState extends State<_LookupAudioButton> {
  final AudioPlayer _player = AudioPlayer();
  bool _loading = false;
  bool _playing = false;

  @override
  void initState() {
    super.initState();
    _player.playerStateStream.listen((state) {
      if (!mounted) return;
      if (state.processingState == ProcessingState.completed && _playing) {
        setState(() => _playing = false);
      }
    });
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  String? get _url =>
      widget.source.audioUrl(widget.id, 'uk', widget.entry.m) ??
      widget.source.audioUrl(widget.id, 'us', widget.entry.m);

  Future<void> _play() async {
    final url = _url;
    if (url == null || _loading) return;
    setState(() => _loading = true);
    try {
      await _player.setUrl(url);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _playing = true;
      });
      // just_audio 的 play() 在播放结束或暂停时才完成，正好用来复位图标。
      await _player.play();
      if (!mounted) return;
      setState(() => _playing = false);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _playing = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final cs = Theme.of(context).colorScheme;
    final enabled = _url != null;
    final foreground = enabled ? cs.onSurface : cs.onSurfaceVariant;
    return Semantics(
      button: true,
      enabled: enabled,
      label: t.lookup.play,
      child: Tooltip(
        message: t.lookup.play,
        child: Material(
          color: cs.surface,
          clipBehavior: Clip.antiAlias,
          shape: StadiumBorder(side: BorderSide(color: cs.outline)),
          child: InkWell(
            onTap: enabled ? _play : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: _loading
                        ? const CircularProgressIndicator(strokeWidth: 2)
                        : Icon(
                            _playing ? Icons.graphic_eq : Icons.volume_up,
                            size: 18,
                            color: foreground,
                          ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    t.lookup.play,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: foreground,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
