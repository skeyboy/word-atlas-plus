import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui show Image, ImageByteFormat;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'constellation_panel.dart';
import 'constellation_poster.dart';
import 'galaxy_controller.dart';
import 'galaxy_gesture.dart';
import 'galaxy_hud_logic.dart';

/// 可嵌入的星图画布：只依赖 core/ui_kit/localization 与 galaxy_controller，
/// 词卡与「送入学习」等外部能力通过回调注入，不依赖 atlas / learn 包。
class GalaxyView extends ConsumerStatefulWidget {
  const GalaxyView({
    super.key,
    this.focusIds,
    this.onWordTap,
    this.onStartLearning,
    this.showStats = true,
    this.showHud = true,
  });

  /// 搜索命中的词 id，命中星点画金色高亮环。
  final Set<String>? focusIds;

  /// 点击星点 / 词条 → 外部展示词卡。
  final ValueChanged<String>? onWordTap;

  /// 「送入学习」回调，传该话题尚未学习的词 id。
  final ValueChanged<List<String>>? onStartLearning;

  /// 图鉴内嵌时隐藏顶部统计卡与底部概览。
  final bool showStats;

  /// 是否显示画布 HUD（放大/缩小/回到全景/随机已学/分享）。
  final bool showHud;

  @override
  ConsumerState<GalaxyView> createState() => _GalaxyViewState();
}

class _GalaxyViewState extends ConsumerState<GalaxyView> {
  /// 星座面板展开态：只存在本页，不持久化。
  bool _constellationExpanded = false;

  /// HUD 星座入口点击后的短暂高亮。
  bool _panelHighlighted = false;
  Timer? _panelHighlightTimer;

  /// 海报分享进行中，防止重复触发。
  bool _posterSharing = false;

  @override
  void dispose() {
    _panelHighlightTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final async = ref.watch(galaxyControllerProvider);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('$e')),
      data: (s) {
        final constellations = constellationsFromState(s);
        return Column(
          children: [
            if (widget.showStats) ...[
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: ContentWidth(
                  child: Row(
                    children: [
                      Expanded(
                        child: StatCard(
                          value: '${s.learned}',
                          label: t.me.learned,
                          color: AppPalette.of(context).accentText,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: StatCard(
                          value: '${s.mastered}',
                          label: t.me.mastered,
                          color: AppPalette.of(context).success,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: StatCard(
                          value: '${(s.masteryRate * 100).round()}%',
                          label: t.me.accuracy,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            Expanded(
              child: _GalaxyCanvas(
                state: s,
                showHud: widget.showHud,
                focusIds: widget.focusIds,
                onTopicTap: (topic) => _showTopic(context, s, topic, t),
                onStarTap: widget.onWordTap == null
                    ? null
                    : (star) => widget.onWordTap!(star.id),
                onConstellationTap: () => _revealConstellationPanel(),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: ContentWidth(
                child: ConstellationPanel(
                  constellations: constellations,
                  expanded: _constellationExpanded,
                  highlighted: _panelHighlighted,
                  onToggle: _toggleConstellationPanel,
                  onShare: _posterSharing
                      ? null
                      : (c) => _shareConstellationPoster(
                          context,
                          s,
                          constellations,
                          c,
                          t,
                        ),
                ),
              ),
            ),
            if (widget.showStats) ...[
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: ContentWidth(
                  child: Column(
                    children: [
                      Text(
                        t.galaxy.hint,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${t.galaxy.learned.replaceAll('{n}', '${s.learned}')}'
                        '  ·  '
                        '${t.galaxy.mastered.replaceAll('{n}', '${s.mastered}')}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  // ---------------- 星座面板（GAL-04） ----------------

  void _toggleConstellationPanel() {
    setState(() => _constellationExpanded = !_constellationExpanded);
  }

  /// HUD 入口：展开面板并短暂高亮。
  void _revealConstellationPanel() {
    setState(() {
      _constellationExpanded = true;
      _panelHighlighted = true;
    });
    _panelHighlightTimer?.cancel();
    _panelHighlightTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _panelHighlighted = false);
    });
  }

  /// 渲染星座海报（1080×1350 PNG）并调起跨平台分享。
  Future<void> _shareConstellationPoster(
    BuildContext context,
    GalaxyState state,
    List<Constellation> constellations,
    Constellation c,
    Translations t,
  ) async {
    if (_posterSharing) return;
    final theme = Theme.of(context);
    setState(() => _posterSharing = true);
    try {
      final index = constellations.indexOf(c);
      final layout = posterLayout(
        total: c.total,
        learned: c.learned,
        stars: posterStarsForTopic(state, c.topic),
      );
      final bytes = await renderConstellationPoster(
        layout: layout,
        title: t.galaxy.posterTitle,
        subtitle: t.galaxy.posterSubtitle
            .replaceAll('{i}', '${index + 1}')
            .replaceAll('{n}', '${constellations.length}'),
        name: c.name,
        progressLabel: t.galaxy.posterProgress.replaceAll(
          '{p}',
          '${layout.progressPercent}',
        ),
        footer: t.galaxy.constellationHint,
        brand: '词光 Word Atlas',
        accent: theme.colorScheme.primary,
        brandStyle: theme.textTheme.titleMedium,
        // 海报内英文文案（星座名/副标题/品牌词）跟随「英文字体」设置。
        wordFont: ref.read(appSettingsProvider).wordFont,
      );
      await _sharePngBytes(
        bytes,
        slug: _slugOf(c.name),
        text: t.galaxy.constellationShare.replaceAll('{name}', c.name),
      );
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(t.galaxy.shareDone)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(t.galaxy.shareFailed)));
      }
    } finally {
      if (mounted) setState(() => _posterSharing = false);
    }
  }

  // ---------------- 跨平台分享（GAL-04） ----------------

  /// 统一走 [XFile.fromData] 内存分享，不写临时文件（Web 也可用）。
  Future<void> _sharePngBytes(
    Uint8List bytes, {
    required String slug,
    required String text,
  }) async {
    final now = DateTime.now();
    String p2(int v) => v.toString().padLeft(2, '0');
    final stamp =
        '${now.year}${p2(now.month)}${p2(now.day)}-${p2(now.hour)}${p2(now.minute)}${p2(now.second)}';
    await SharePlus.instance.share(
      ShareParams(
        text: text,
        files: [
          XFile.fromData(
            bytes,
            mimeType: 'image/png',
            name: 'word-atlas-$slug-$stamp.png',
          ),
        ],
      ),
    );
  }

  /// 文件名 slug：仅保留字母数字，中文等退化为连字符；全失效用 constellation。
  String _slugOf(String name) {
    final s = name
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return s.isEmpty ? 'constellation' : s;
  }

  /// 点击星座：展示该话题统计与词条，并可把未学词交给外部「送入学习」。
  void _showTopic(
    BuildContext context,
    GalaxyState state,
    TopicStat topic,
    Translations t,
  ) {
    final words = state.stars.where((s) => s.topic == topic.index).toList();
    final onStartLearning = widget.onStartLearning;
    final onWordTap = widget.onWordTap;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: _topicColor(topic.index),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      topic.label,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: StatCard(
                      value: '${topic.learned}/${topic.total}',
                      label: t.me.learned,
                      color: AppPalette.of(context).accentText,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: StatCard(
                      value: '${topic.mastered}',
                      label: t.me.mastered,
                      color: AppPalette.of(context).success,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              LinearProgressIndicator(value: topic.learnedRate, minHeight: 8),
              const SizedBox(height: 6),
              Text(
                '${(topic.masteredRate * 100).round()}%',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 18),
              if (words.isNotEmpty) ...[
                SectionHeader(title: topic.label),
                ...words
                    .take(6)
                    .map(
                      (star) => ListTile(
                        dense: true,
                        leading: Icon(
                          switch (star.status) {
                            StarStatus.mastered => Icons.auto_awesome,
                            StarStatus.learning => Icons.star_half,
                            StarStatus.dust => Icons.star_border,
                          },
                          size: 18,
                          color: star.status == StarStatus.mastered
                              ? AppPalette.of(context).accentText
                              : _topicColor(topic.index),
                        ),
                        title: Text(
                          star.word,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          star.zh,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: const Icon(Icons.chevron_right, size: 16),
                        onTap: onWordTap == null
                            ? null
                            : () {
                                Navigator.of(sheetContext).pop();
                                onWordTap(star.id);
                              },
                      ),
                    ),
              ],
              if (onStartLearning != null) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: topic.pendingIds.isEmpty
                        ? null
                        : () {
                            Navigator.of(sheetContext).pop();
                            onStartLearning(topic.pendingIds);
                          },
                    icon: const Icon(Icons.play_arrow),
                    label: Text(
                      topic.pendingIds.isEmpty ? t.today.empty : t.today.start,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 有状态画布：手势状态机（拖拽旋转 / pinch 缩放与双指平移 / 滚轮与
/// 触控板缩放 / 两段式点击 / dwell 与长按选中 / 双击空白回到全景）+ 慢速呼吸动画。
///
/// 手势期间只更新 [_transform] / [_selectedId] 两个 ValueNotifier，
/// 经 [CustomPaint.repaint] 直接触发重绘，不重建组件树。
class _GalaxyCanvas extends StatefulWidget {
  const _GalaxyCanvas({
    required this.state,
    required this.onTopicTap,
    required this.showHud,
    required this.onConstellationTap,
    this.onStarTap,
    this.focusIds,
  });

  final GalaxyState state;
  final ValueChanged<TopicStat> onTopicTap;
  final ValueChanged<Star>? onStarTap;
  final Set<String>? focusIds;

  /// 是否叠加 HUD 控件。
  final bool showHud;

  /// HUD「话题星座」入口点击。
  final VoidCallback onConstellationTap;

  @override
  State<_GalaxyCanvas> createState() => _GalaxyCanvasState();
}

class _GalaxyCanvasState extends State<_GalaxyCanvas>
    with TickerProviderStateMixin {
  late final AnimationController _breath;
  late final Ticker _inertiaTicker;
  late final Listenable _repaint;

  /// 视图变换（rotation/scale/pan）：手势期间只改这里，不 setState。
  final ValueNotifier<GalaxyTransform> _transform =
      ValueNotifier<GalaxyTransform>(GalaxyTransform.identity);

  /// 当前选中的星点 id（两段式点击的第一段）。
  final ValueNotifier<String?> _selectedId = ValueNotifier<String?>(null);

  /// 只包住画布（不含 HUD）的截图边界，供分享导出 PNG。
  final GlobalKey _canvasKey = GlobalKey();

  /// HUD 触发的缩放/居中过渡动画。
  late final AnimationController _hudAnim;
  GalaxyTransform _hudFrom = GalaxyTransform.identity;
  GalaxyTransform _hudTarget = GalaxyTransform.identity;

  /// 分享流程进行中，防止重复触发。
  bool _sharing = false;

  final GalaxyGestureRecognizer _gesture = GalaxyGestureRecognizer();

  /// 触控板 PointerPanZoom* 序列（桌面双指捏合 / 双指拖动）。
  final GalaxyPanZoomTracker _panZoom = GalaxyPanZoomTracker();

  Size _size = Size.zero;
  bool _disableAnimations = false;

  Timer? _longPressTimer;
  Offset? _longPressPos;
  bool _longPressConsumed = false;

  Timer? _dwellTimer;
  String? _hoveredStarId;

  Timer? _resetPendingTimer;
  bool _resetPending = false;

  double _inertiaVelocity = 0;
  Duration? _inertiaLastElapsed;

  @override
  void initState() {
    super.initState();
    _breath = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
      value: 0.35,
    );
    _inertiaTicker = createTicker(_onInertiaTick);
    _hudAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    )..addListener(_onHudTick);
    _repaint = Listenable.merge([_transform, _selectedId, _breath]);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 无障碍降级：系统开启「减少动态效果」时停掉呼吸动画，保留静态绘制。
    final disable = MediaQuery.disableAnimationsOf(context);
    if (disable != _disableAnimations) {
      _disableAnimations = disable;
      if (disable) {
        _breath.stop();
        _breath.value = 0.35;
      } else if (!_breath.isAnimating) {
        _breath.repeat();
      }
    }
  }

  @override
  void dispose() {
    _longPressTimer?.cancel();
    _dwellTimer?.cancel();
    _resetPendingTimer?.cancel();
    _inertiaTicker.dispose();
    _hudAnim.dispose();
    _breath.dispose();
    _transform.dispose();
    _selectedId.dispose();
    super.dispose();
  }

  Offset get _center => Offset(_size.width / 2, _size.height / 2);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _size = constraints.biggest;
        return Semantics(
          onLongPress: _resetView,
          onLongPressHint: Translations.of(context).galaxy.resetView,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // 手势层只包住画布：HUD 上的指针事件不再进入手势状态机。
              MouseRegion(
                opaque: false,
                onHover: _onHover,
                onExit: (_) => _onHoverExit(),
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _onPointerDown,
                  onPointerMove: _onPointerMove,
                  onPointerUp: _onPointerUp,
                  onPointerCancel: (_) => _onGestureCancel(),
                  onPointerSignal: _onPointerSignal,
                  onPointerPanZoomStart: _onPanZoomStart,
                  onPointerPanZoomUpdate: _onPanZoomUpdate,
                  onPointerPanZoomEnd: (_) => _panZoom.end(),
                  child: RepaintBoundary(
                    key: _canvasKey,
                    child: CustomPaint(
                      size: _size,
                      painter: _GalaxyPainter(
                        state: widget.state,
                        focusIds: widget.focusIds,
                        transform: _transform,
                        selectedId: _selectedId,
                        breath: _breath,
                        repaint: _repaint,
                      ),
                    ),
                  ),
                ),
              ),
              ValueListenableBuilder<String?>(
                valueListenable: _selectedId,
                builder: (context, id, _) {
                  final star = id == null ? null : _starById(id);
                  if (star == null) return const SizedBox.shrink();
                  final t = Translations.of(context);
                  return Align(
                    alignment: Alignment.bottomCenter,
                    child: Semantics(
                      liveRegion: true,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.72),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: AppColors.gold.withValues(alpha: 0.6),
                            ),
                          ),
                          child: Text(
                            t.galaxy.selected.replaceAll('{word}', star.word),
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: Colors.white),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
              if (widget.showHud)
                _buildHud(
                  context,
                  _size.width <= 400,
                  Translations.of(context),
                ),
            ],
          ),
        );
      },
    );
  }

  // ---------------- HUD（GAL-03） ----------------

  /// HUD 背景：主题 surface 0.85 不透明度，深浅主题均可读。
  BoxDecoration _hudDecoration(ThemeData theme) => BoxDecoration(
    color: theme.colorScheme.surface.withValues(alpha: 0.85),
    borderRadius: BorderRadius.circular(16),
  );

  Widget _hudButton(
    BuildContext context, {
    required IconData icon,
    required String label,
    VoidCallback? onPressed,
  }) => Semantics(
    button: true,
    label: label,
    child: Tooltip(
      message: label,
      child: IconButton(icon: Icon(icon), onPressed: onPressed),
    ),
  );

  /// 宽屏：右上竖排（缩放组 + 随机已学），右下单颗分享。
  /// 窄屏（≤400px）：收成两行，避免遮挡话题标签。
  Widget _buildHud(BuildContext context, bool narrow, Translations t) {
    final theme = Theme.of(context);
    final zoomGroup = ValueListenableBuilder<GalaxyTransform>(
      valueListenable: _transform,
      builder: (context, tr, _) {
        final zoomIn = _hudButton(
          context,
          icon: Icons.add,
          label: t.galaxy.zoomIn,
          onPressed: () => _zoomBy(1.3),
        );
        final zoomOut = _hudButton(
          context,
          icon: Icons.remove,
          label: t.galaxy.zoomOut,
          onPressed: () => _zoomBy(1 / 1.3),
        );
        final reset = _hudButton(
          context,
          icon: Icons.home_outlined,
          label: t.galaxy.resetView,
          onPressed: _resetFromHud,
        );
        final children = [
          _withDisabled(zoomIn, galaxyCanZoomIn(tr.scale)),
          _withDisabled(zoomOut, galaxyCanZoomOut(tr.scale)),
          reset,
        ];
        return Container(
          padding: const EdgeInsets.all(4),
          decoration: _hudDecoration(theme),
          child: narrow
              ? Row(mainAxisSize: MainAxisSize.min, children: children)
              : Column(mainAxisSize: MainAxisSize.min, children: children),
        );
      },
    );
    final random = _buildRandomButton(context, t);
    final share = _hudButton(
      context,
      icon: _sharing ? Icons.hourglass_top : Icons.share,
      label: t.galaxy.share,
      onPressed: _sharing ? null : _shareCanvas,
    );
    // 第 6 按钮：话题星座点亮进度，点击展开并高亮面板。
    final constellations = constellationsFromState(widget.state);
    final lit = litCountOf(constellations);
    final constellation = _hudButton(
      context,
      icon: constellations.isEmpty
          ? Icons.auto_awesome_outlined
          : Icons.auto_awesome,
      label: t.galaxy.constellationProgress
          .replaceAll('{x}', '$lit')
          .replaceAll('{n}', '${constellations.length}'),
      onPressed: constellations.isEmpty ? null : widget.onConstellationTap,
    );

    Widget content;
    if (narrow) {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          zoomGroup,
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: _hudDecoration(theme),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [random, share, constellation],
            ),
          ),
        ],
      );
    } else {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          zoomGroup,
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: _hudDecoration(theme),
            child: random,
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: _hudDecoration(theme),
            child: constellation,
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: _hudDecoration(theme),
            child: share,
          ),
        ],
      );
    }

    return Align(
      alignment: Alignment.topRight,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Semantics(container: true, label: t.galaxy.hud, child: content),
      ),
    );
  }

  /// 缩放边界禁用：包一层 IgnorePointer + 半透明图标提示。
  Widget _withDisabled(Widget button, bool enabled) => IgnorePointer(
    ignoring: !enabled,
    child: Opacity(opacity: enabled ? 1 : 0.38, child: button),
  );

  Widget _buildRandomButton(BuildContext context, Translations t) {
    final learnedIds = widget.state.stars
        .where((s) => s.status != StarStatus.dust)
        .map((s) => s.id)
        .toList();
    final empty = learnedIds.isEmpty;
    return _hudButton(
      context,
      icon: Icons.shuffle,
      label: empty ? t.galaxy.empty : t.galaxy.randomLearned,
      onPressed: empty ? null : _jumpToRandomLearned,
    );
  }

  // ---------------- HUD 动作 ----------------

  /// HUD 缩放：围绕画布中心（focalD = 0）复用 GalaxyTransform.zoomedBy。
  void _zoomBy(double factor) {
    _animateTransformTo(
      _transform.value.zoomedBy(factor, focalDx: 0, focalDy: 0),
    );
  }

  /// HUD 回到全景：rotation=0 / scale=1 / 无平移，复用 resetView 的终态。
  void _resetFromHud() {
    _clearResetPending();
    _selectedId.value = null;
    _animateTransformTo(GalaxyTransform.identity);
  }

  /// 随机已学：取一颗已学星，居中并选中（不开词卡）。
  void _jumpToRandomLearned() {
    final ids = widget.state.stars
        .where((s) => s.status != StarStatus.dust)
        .map((s) => s.id)
        .toList();
    final id = galaxyRandomLearnedId(ids, Random());
    if (id == null) return;
    final star = _starById(id);
    if (star != null) _centerOnStar(star);
  }

  /// 把星点平移到画布中心，scale 提到 ≥1.4（不超上限），并选中它。
  void _centerOnStar(Star star) {
    final size = _size;
    if (size.width <= 0 || size.height <= 0) return;
    final tr = _transform.value;
    final scale = galaxyFocusScale(tr.scale);
    final pan = galaxyPanToCenter(
      px: star.x * size.width,
      py: star.y * size.height,
      canvasW: size.width,
      canvasH: size.height,
      rotation: tr.rotation,
      scale: scale,
    );
    _selectedId.value = star.id;
    _animateTransformTo(
      tr.copyWith(scale: scale, panX: pan.panX, panY: pan.panY),
    );
  }

  /// HUD 过渡动画：禁用动画（减少动态效果）时直接跳变。
  void _animateTransformTo(GalaxyTransform target) {
    _stopInertia();
    if (_disableAnimations || _transform.value == target) {
      _hudAnim.stop();
      _transform.value = target;
      return;
    }
    _hudFrom = _transform.value;
    _hudTarget = target;
    _hudAnim.forward(from: 0);
  }

  void _onHudTick() {
    final k = Curves.easeOutCubic.transform(_hudAnim.value);
    final a = _hudFrom;
    final b = _hudTarget;
    final dRot = galaxyNormalizeAngle(b.rotation - a.rotation);
    _transform.value = GalaxyTransform(
      rotation: a.rotation + dRot * k,
      scale: a.scale + (b.scale - a.scale) * k,
      panX: a.panX + (b.panX - a.panX) * k,
      panY: a.panY + (b.panY - a.panY) * k,
    );
  }

  // ---------------- 分享导出 ----------------

  /// 截取画布为 PNG 并调起系统分享；HUD 不在 RepaintBoundary 内，不会入图。
  /// 统一走 XFile.fromData 内存分享，不写临时文件（Web 也可用）。
  Future<void> _shareCanvas() async {
    if (_sharing) return;
    final boundary = _canvasKey.currentContext?.findRenderObject();
    if (boundary is! RenderRepaintBoundary) return;
    final t = Translations.of(context);
    setState(() => _sharing = true);
    ui.Image? image;
    try {
      image = await boundary.toImage(pixelRatio: 2.0);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw StateError('empty png data');
      final bytes = data.buffer.asUint8List();
      final now = DateTime.now();
      String p2(int v) => v.toString().padLeft(2, '0');
      final stamp =
          '${now.year}${p2(now.month)}${p2(now.day)}-${p2(now.hour)}${p2(now.minute)}${p2(now.second)}';
      await SharePlus.instance.share(
        ShareParams(
          text: t.galaxy.shareText.replaceAll('{n}', '${widget.state.learned}'),
          files: [
            XFile.fromData(
              bytes,
              mimeType: 'image/png',
              name: 'word-atlas-galaxy-$stamp.png',
            ),
          ],
        ),
      );
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(t.galaxy.shareDone)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(t.galaxy.shareFailed)));
      }
    } finally {
      image?.dispose();
      if (mounted) setState(() => _sharing = false);
    }
  }

  // ---------------- 手势事件 ----------------

  void _onPointerDown(PointerDownEvent event) {
    _stopInertia();
    _hudAnim.stop();
    _dwellTimer?.cancel();
    _longPressConsumed = false;
    _gesture.down(
      event.pointer,
      x: event.localPosition.dx,
      y: event.localPosition.dy,
      timestampMs: event.timeStamp.inMilliseconds,
    );
    // 触摸长按 500ms：星上选中、空白回到全景。
    if (event.kind == PointerDeviceKind.touch &&
        _gesture.phase == GalaxyGesturePhase.rotating) {
      _longPressPos = event.localPosition;
      _longPressTimer = Timer(kGalaxyLongPressDuration, _onLongPress);
    }
  }

  void _onPointerMove(PointerMoveEvent event) {
    final delta = _gesture.move(
      event.pointer,
      x: event.localPosition.dx,
      y: event.localPosition.dy,
      timestampMs: event.timeStamp.inMilliseconds,
    );
    if (_gesture.isDrag) _cancelLongPress();
    if (delta == null) return;
    var next = _transform.value;
    if (delta.zooms || delta.pans) {
      final c = _center;
      next = next.pinchedBy(
        delta.zoomFactor,
        panDx: delta.panDx,
        panDy: delta.panDy,
        focalDx: delta.focalX - c.dx,
        focalDy: delta.focalY - c.dy,
      );
    }
    if (delta.rotates) next = next.rotatedBy(delta.rotationDelta);
    if (next != _transform.value) _transform.value = next;
  }

  void _onPointerUp(PointerUpEvent event) {
    _cancelLongPress();
    final wasTap = _gesture.up(event.pointer);
    if (_gesture.phase != GalaxyGesturePhase.idle) return;
    if (wasTap && !_longPressConsumed) {
      _handleTap(event.localPosition, event.kind);
    } else if (_gesture.rotationVelocity.abs() >= kGalaxyInertiaMinVelocity) {
      _startInertia(_gesture.rotationVelocity);
    }
  }

  void _onGestureCancel() {
    _cancelLongPress();
    _stopInertia();
    _gesture.cancel();
  }

  /// 桌面滚轮：围绕光标位置缩放。
  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    _stopInertia();
    _cancelLongPress();
    final c = _center;
    _transform.value = _transform.value.zoomedByWheel(
      event.scrollDelta.dy,
      focalDx: event.localPosition.dx - c.dx,
      focalDy: event.localPosition.dy - c.dy,
    );
  }

  /// 触控板捏合 / 双指拖动（macOS 触控板映射为 PointerPanZoom*）。
  ///
  /// Start 事件没有 scale 字段，手势起点按累计基准 1 起算。
  void _onPanZoomStart(PointerPanZoomStartEvent event) {
    _stopInertia();
    _hudAnim.stop();
    _cancelLongPress();
    _panZoom.start(1);
  }

  void _onPanZoomUpdate(PointerPanZoomUpdateEvent event) {
    final d = _panZoom.update(
      scale: event.scale,
      panDx: event.panDelta.dx,
      panDy: event.panDelta.dy,
    );
    final c = _center;
    final next = _transform.value.pinchedBy(
      d.zoomFactor,
      panDx: d.panDx,
      panDy: d.panDy,
      focalDx: event.localPosition.dx - c.dx,
      focalDy: event.localPosition.dy - c.dy,
    );
    if (next != _transform.value) _transform.value = next;
  }

  /// 桌面 hover：600ms dwell 选中星点（不打开词卡）。
  void _onHover(PointerHoverEvent event) {
    if (_gesture.phase != GalaxyGesturePhase.idle) return;
    final star = _pickStar(event.localPosition, radiusPx: 16);
    if (star?.id == _hoveredStarId) return; // 同一颗星，dwell 继续倒计时。
    _dwellTimer?.cancel();
    _hoveredStarId = star?.id;
    if (star != null) {
      _dwellTimer = Timer(
        kGalaxyDwellDuration,
        () => _selectedId.value = star.id,
      );
    }
  }

  void _onHoverExit() {
    _dwellTimer?.cancel();
    _hoveredStarId = null;
  }

  void _onLongPress() {
    _longPressTimer = null;
    _longPressConsumed = true;
    final pos = _longPressPos;
    if (pos == null) return;
    final star = _pickStar(pos, radiusPx: 26);
    if (star != null) {
      _selectedId.value = star.id;
    } else {
      _resetView();
    }
  }

  void _cancelLongPress() {
    _longPressTimer?.cancel();
    _longPressTimer = null;
  }

  // ---------------- 点击的两段式逻辑 ----------------

  void _handleTap(Offset pos, PointerDeviceKind kind) {
    final size = _size;
    if (size.width <= 0 || size.height <= 0) return;

    // 第一段：选中；第二段：打开词卡。
    final star = _pickStar(
      pos,
      radiusPx: kind == PointerDeviceKind.mouse ? 16 : 26,
    );
    if (star != null) {
      _clearResetPending();
      if (_selectedId.value == star.id) {
        final onTap = widget.onStarTap;
        _selectedId.value = null;
        if (onTap != null) onTap(star);
      } else {
        _selectedId.value = star.id;
      }
      return;
    }

    // 簇心 → 话题弹层（未命中簇心时退化到最近星所属话题）。
    final topic = _pickTopic(pos);
    if (topic != null) {
      _clearResetPending();
      widget.onTopicTap(topic);
      return;
    }

    // 空白：单击清除选中，双击回到全景。
    if (_resetPending) {
      _clearResetPending();
      _resetView();
    } else {
      _selectedId.value = null;
      _resetPending = true;
      _resetPendingTimer = Timer(
        kGalaxyDoubleTapDuration,
        () => _resetPending = false,
      );
    }
  }

  void _clearResetPending() {
    _resetPendingTimer?.cancel();
    _resetPendingTimer = null;
    _resetPending = false;
  }

  /// 回到全景：rotation=0 / scale=1 / 无平移。
  void _resetView() {
    _stopInertia();
    _clearResetPending();
    _selectedId.value = null;
    _transform.value = GalaxyTransform.identity;
  }

  // ---------------- 命中测试（经逆变换） ----------------

  Star? _pickStar(Offset pos, {required double radiusPx}) {
    final size = _size;
    if (size.width <= 0 || size.height <= 0) return null;
    final tr = _transform.value;
    final c = _center;
    final p = tr.screenToCanvas(sx: pos.dx, sy: pos.dy, cx: c.dx, cy: c.dy);
    final r = radiusPx / tr.scale;
    final r2 = r * r;
    Star? best;
    var bestD = double.infinity;
    for (final star in widget.state.stars) {
      final dx = star.x * size.width - p.x;
      final dy = star.y * size.height - p.y;
      final d = dx * dx + dy * dy;
      if (d <= r2 && d < bestD) {
        bestD = d;
        best = star;
      }
    }
    return best;
  }

  TopicStat? _pickTopic(Offset pos) {
    final size = _size;
    if (size.width <= 0 || size.height <= 0) return null;
    final tr = _transform.value;
    final c = _center;
    final p = tr.screenToCanvas(sx: pos.dx, sy: pos.dy, cx: c.dx, cy: c.dy);
    final x = p.x / size.width;
    final y = p.y / size.height;
    final s = widget.state;

    TopicStat? hit;
    var best = 0.018;
    for (final topic in s.topics) {
      final d = pow(topic.cx - x, 2) + pow(topic.cy - y, 2);
      if (d < best) {
        best = d.toDouble();
        hit = topic;
      }
    }
    if (hit == null) {
      Star? nearest;
      var near = 0.0009;
      for (final star in s.stars) {
        final d = pow(star.x - x, 2) + pow(star.y - y, 2);
        if (d < near) {
          near = d.toDouble();
          nearest = star;
        }
      }
      if (nearest != null && nearest.topic < s.topics.length) {
        hit = s.topics[nearest.topic];
      }
    }
    return hit;
  }

  Star? _starById(String id) {
    for (final star in widget.state.stars) {
      if (star.id == id) return star;
    }
    return null;
  }

  // ---------------- 惯性 ----------------

  void _startInertia(double velocity) {
    if (_disableAnimations) return;
    _inertiaVelocity = velocity;
    _inertiaLastElapsed = null;
    if (!_inertiaTicker.isActive) _inertiaTicker.start();
  }

  void _stopInertia() {
    _inertiaTicker.stop();
    _inertiaVelocity = 0;
    _inertiaLastElapsed = null;
  }

  void _onInertiaTick(Duration elapsed) {
    final last = _inertiaLastElapsed;
    _inertiaLastElapsed = elapsed;
    if (last == null) return;
    final dt = (elapsed - last).inMicroseconds / 1e6;
    if (dt <= 0) return;
    final v = _inertiaVelocity * exp(-kGalaxyInertiaDecay * dt);
    _inertiaVelocity = v;
    if (v.abs() < 0.05) {
      _inertiaVelocity = 0;
      _inertiaTicker.stop();
      return;
    }
    _transform.value = _transform.value.rotatedBy(v * dt);
  }
}

class _GalaxyPainter extends CustomPainter {
  _GalaxyPainter({
    required this.state,
    required this.focusIds,
    required this.transform,
    required this.selectedId,
    required this.breath,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final GalaxyState state;

  /// 搜索命中的词 id；命中星点画金色高亮环。
  final Set<String>? focusIds;

  /// 视图变换；paint 时读取实时值。
  final ValueListenable<GalaxyTransform> transform;

  /// 选中的星点 id。
  final ValueListenable<String?> selectedId;

  /// 呼吸动画进度（0..1 循环）。
  final ValueListenable<double> breath;

  @override
  void paint(Canvas canvas, Size size) {
    final tr = transform.value;
    final phase = breath.value;
    final sel = selectedId.value;

    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(
          center: Alignment.center,
          radius: 0.9,
          colors: [const Color(0xFF1A2140), AppColors.night],
        ).createShader(Offset.zero & size),
    );

    canvas.save();
    // 视图变换：中心 + pan → 旋转 → 缩放（与命中反变换严格互逆）。
    final center = size.center(Offset.zero);
    canvas.translate(center.dx + tr.panX, center.dy + tr.panY);
    canvas.rotate(tr.rotation);
    canvas.scale(tr.scale, tr.scale);
    canvas.translate(-center.dx, -center.dy);

    // 远景星尘，位置固定不随动画漂移。
    final dust = Paint()..color = Colors.white.withValues(alpha: 0.22);
    for (var i = 0; i < 90; i++) {
      final x = (i * 97 % 1000) / 1000 * size.width;
      final y = (i * 331 % 1000) / 1000 * size.height;
      canvas.drawCircle(Offset(x, y), i % 7 == 0 ? 1.2 : 0.6, dust);
    }

    // 每个话题一团微弱光晕，暗示一个星座簇。
    for (final topic in state.topics) {
      final glowCenter = Offset(topic.cx * size.width, topic.cy * size.height);
      final glow = 0.05 + 0.03 * sin(phase * 2 * pi + topic.index);
      canvas.drawCircle(
        glowCenter,
        32,
        Paint()
          ..color = _topicColor(topic.index).withValues(alpha: glow)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 24),
      );
    }

    // 星点：大小与亮度直接映射记忆状态。
    for (final star in state.stars) {
      final offset = Offset(star.x * size.width, star.y * size.height);
      final base = _topicColor(star.topic);
      final twinkle =
          0.85 + 0.15 * sin(phase * 4 * pi + star.x * 37 + star.y * 53);
      switch (star.status) {
        case StarStatus.dust:
          canvas.drawCircle(
            offset,
            1.3 * twinkle,
            Paint()..color = base.withValues(alpha: 0.35 * twinkle),
          );
        case StarStatus.learning:
          canvas.drawCircle(
            offset,
            2.6 * twinkle,
            Paint()
              ..color = base.withValues(alpha: 0.92)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
          );
        case StarStatus.mastered:
          canvas.drawCircle(
            offset,
            5.4 * twinkle,
            Paint()
              ..color = AppColors.gold.withValues(alpha: 0.28 * twinkle)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
          );
          canvas.drawCircle(
            offset,
            3.0 * twinkle,
            Paint()..color = AppColors.goldSoft.withValues(alpha: 0.98),
          );
          canvas.drawCircle(offset, 1.1, Paint()..color = Colors.white);
      }

      // 搜索命中：金色高亮环。
      if (focusIds != null && focusIds!.contains(star.id)) {
        canvas.drawCircle(
          offset,
          9.0,
          Paint()
            ..color = AppColors.gold.withValues(alpha: 0.9)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.0
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
        );
      }

      // 两段式点击第一段：选中环。
      if (sel == star.id) {
        canvas.drawCircle(
          offset,
          10.0,
          Paint()
            ..color = AppColors.gold
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4,
        );
      }
    }

    // 话题名标在簇中心下方。
    for (final topic in state.topics) {
      final glowCenter = Offset(topic.cx * size.width, topic.cy * size.height);
      final painter = TextPainter(
        text: TextSpan(
          text: topic.label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.78),
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: size.width * 0.3);
      painter.paint(
        canvas,
        Offset(glowCenter.dx - painter.width / 2, glowCenter.dy + 26),
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GalaxyPainter old) =>
      old.state != state ||
      old.focusIds != focusIds ||
      old.transform != transform ||
      old.selectedId != selectedId ||
      old.breath != breath ||
      old.transform.value != transform.value ||
      old.selectedId.value != selectedId.value ||
      old.breath.value != breath.value;
}

Color _topicColor(int index) =>
    Colors.primaries[index % Colors.primaries.length];
