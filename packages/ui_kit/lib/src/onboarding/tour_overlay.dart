import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_localization/localization.dart';

import '../state/app_providers.dart';
import 'tour_pages.dart';
import 'tour_replay.dart';

/// 功能导览：首次启动自动播放，也可从「我的 → 功能导览 → 再看一遍」即时重播。
///
/// 以全屏遮罩覆盖在宿主路由之上（不改路由 / 外壳），关闭时把
/// `AppSettings.onboarded` 写回 true。
class TourOverlay extends ConsumerStatefulWidget {
  const TourOverlay({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<TourOverlay> createState() => _TourOverlayState();
}

class _TourOverlayState extends ConsumerState<TourOverlay> {
  final FocusNode _focus = FocusNode(debugLabel: 'tour');

  int _index = 0;
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    // 宿主在 runApp 之前已 await store.initialize()，设置同步可读，首帧即可
    // 判定，不会「先闪一下首页再弹遮罩」。读不到（未注入 DI）时下个微任务
    // 再试一次，仍失败则保持不显示、直接给 child。
    if (!_readVisibility()) {
      Future<void>.microtask(() {
        if (mounted && _readVisibility()) {
          setState(() {});
          _focusTour();
        }
      });
    } else if (_visible) {
      _focusTour();
    }
  }

  /// 首次显示时抢焦点：路由的 ModalScope 会在同一帧请求焦点，只靠
  /// `autofocus` 会被它盖掉，导致 Esc / Enter 失效；这里随后几帧重试直到生效。
  void _focusTour() {
    var attempts = 0;
    void attempt() {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_visible || _focus.hasFocus) return;
        _focus.requestFocus();
        if (!_focus.hasFocus && attempts++ < 3) attempt();
      });
    }

    attempt();
  }

  /// 同步读取设置：首次启动（onboarded == false）时直接显示遮罩。
  bool _readVisibility() {
    try {
      _visible = !ref.read(progressStoreProvider).settings.onboarded;
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 重播信号：计数器变化即回到第一页重新播放。
    ref.listen<int>(tourReplayProvider, (previous, next) {
      if (previous == next) return;
      setState(() {
        _index = 0;
        _visible = true;
      });
      _focusTour();
    });

    final showing = _visible;
    return Stack(
      children: [
        IgnorePointer(
          ignoring: showing,
          child: ExcludeSemantics(excluding: showing, child: widget.child),
        ),
        if (showing) _buildTour(context),
      ],
    );
  }

  Widget _buildTour(BuildContext context) {
    final t = Translations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final page = tourPages[_index];
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 220);
    final last = isTourLastStep(_index);
    final step = tourStepLabel(t.tour.step, _index, tourPages.length);

    return Positioned.fill(
      child: Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _onKey,
        child: Semantics(
          scopesRoute: true,
          namesRoute: true,
          explicitChildNodes: true,
          label: _titleOf(t, page),
          // 遮罩盖住状态栏区域，浅色主题下也让状态栏图标保持反白可读。
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle.light,
            child: ColoredBox(
              color: scheme.scrim.withValues(alpha: 0.6),
              child: SafeArea(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Material(
                        color: scheme.surfaceContainerHighest,
                        clipBehavior: Clip.antiAlias,
                        borderRadius: BorderRadius.circular(24),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(step, style: theme.textTheme.bodySmall),
                              const SizedBox(height: 18),
                              AnimatedSwitcher(
                                duration: duration,
                                switchInCurve: Curves.easeOut,
                                switchOutCurve: Curves.easeIn,
                                transitionBuilder: (child, animation) =>
                                    FadeTransition(
                                      opacity: animation,
                                      child: SlideTransition(
                                        position: Tween<Offset>(
                                          begin: const Offset(0, 0.04),
                                          end: Offset.zero,
                                        ).animate(animation),
                                        child: child,
                                      ),
                                    ),
                                child: _pageContent(
                                  context,
                                  key: ValueKey<int>(_index),
                                  page: page,
                                  title: _titleOf(t, page),
                                  body: _bodyOf(t, page),
                                ),
                              ),
                              const SizedBox(height: 20),
                              _footer(t, scheme, last: last),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _pageContent(
    BuildContext context, {
    required Key key,
    required TourPage page,
    required String title,
    required String body,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      key: key,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 56,
          height: 56,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Icon(_iconOf(page.icon), size: 28, color: scheme.primary),
        ),
        const SizedBox(height: 16),
        Text(title, style: theme.textTheme.headlineMedium),
        const SizedBox(height: 8),
        Text(body, style: theme.textTheme.bodyMedium),
      ],
    );
  }

  Widget _footer(Translations t, ColorScheme scheme, {required bool last}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: ExcludeSemantics(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < tourPages.length; i++) _dot(scheme, i),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 8,
          children: [
            TextButton(
              // 默认按钮色是强调色（金/紫），浅色主题下压在白卡上对比不足。
              style: TextButton.styleFrom(
                foregroundColor: scheme.onSurfaceVariant,
              ),
              onPressed: _finish,
              child: Text(t.tour.skip),
            ),
            FilledButton(
              onPressed: last ? _finish : _next,
              child: Text(last ? t.tour.done : t.tour.next),
            ),
          ],
        ),
      ],
    );
  }

  Widget _dot(ColorScheme scheme, int i) {
    final active = i == _index;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return AnimatedContainer(
      duration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 180),
      margin: EdgeInsets.only(right: i == tourPages.length - 1 ? 0 : 6),
      width: active ? 18 : 6,
      height: 6,
      decoration: BoxDecoration(
        color: active ? scheme.primary : scheme.outlineVariant,
        borderRadius: BorderRadius.circular(3),
      ),
    );
  }

  /// 键盘：Esc 跳过；Enter / → 下一步。按钮获得焦点时把 Enter 交给按钮，
  /// 避免一次按键翻两页。
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      _finish();
      return KeyEventResult.handled;
    }
    if (!identical(FocusManager.instance.primaryFocus, node)) {
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.arrowRight) {
      if (isTourLastStep(_index)) {
        _finish();
      } else {
        _next();
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _next() {
    if (isTourLastStep(_index)) {
      _finish();
      return;
    }
    setState(() => _index++);
  }

  /// 关闭导览（跳过与完成等价）：写回 onboarded = true，下次启动不再弹。
  Future<void> _finish() async {
    if (!_visible) return;
    setState(() => _visible = false);
    _focus.unfocus();
    try {
      final store = ref.read(progressStoreProvider);
      final settings = store.settings;
      if (settings.onboarded) return;
      await store.saveSettings(settings.copyWith(onboarded: true));
      if (!mounted) return;
      ref.invalidate(appSettingsProvider);
    } catch (_) {
      // 落盘失败不影响本次关闭，下次启动会再次提示。
    }
  }

  String _titleOf(Translations t, TourPage page) => switch (page.id) {
    'welcome' => t.tour.welcomeTitle,
    'today' => t.tour.todayTitle,
    'atlas' => t.tour.atlasTitle,
    'read' => t.tour.readTitle,
    'practice' => t.tour.practiceTitle,
    _ => t.tour.meTitle,
  };

  String _bodyOf(Translations t, TourPage page) => switch (page.id) {
    'welcome' => t.tour.welcomeBody,
    'today' => t.tour.todayBody,
    'atlas' => t.tour.atlasBody,
    'read' => t.tour.readBody,
    'practice' => t.tour.practiceBody,
    _ => t.tour.meBody,
  };

  IconData _iconOf(TourIcon icon) => switch (icon) {
    TourIcon.welcome => Icons.auto_awesome,
    TourIcon.today => Icons.today,
    TourIcon.atlas => Icons.public,
    TourIcon.read => Icons.menu_book,
    TourIcon.practice => Icons.keyboard,
    TourIcon.me => Icons.person,
  };
}
