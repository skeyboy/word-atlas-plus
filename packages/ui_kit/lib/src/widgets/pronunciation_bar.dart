import 'dart:async';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../theme/app_theme.dart';

/// 音标与发音按钮的一一对照条：UK / UK 音标 / UK 播放，US 同理。
///
/// 与 [AudioBar] 的三按钮结构不同，这里不允许「一个音标配两个口音按钮」：
/// [ipas] 的键是口音，值是该口音对应音标（已去掉 `/`；为空则只显示口音）。
/// 没有音标但有录音的口音也会渲染按钮，保证录音入口不会因数据缺失消失。
class PronunciationBar extends StatefulWidget {
  const PronunciationBar({
    super.key,
    required this.ipas,
    required this.audioUrl,
  });

  /// kind → 音标；只识别 `uk` / `us`。
  final Map<String, String> ipas;

  /// 由词库数据源按媒体位构造 URL；返回 null 表示该口音无录音。
  final String? Function(String kind) audioUrl;

  @override
  State<PronunciationBar> createState() => _PronunciationBarState();
}

class _PronunciationBarState extends State<PronunciationBar> {
  static const _accents = <String, String>{'uk': 'UK', 'us': 'US'};

  final AudioPlayer _player = AudioPlayer();
  String? _playing;

  /// 递增代号：切到另一口音后，上一条 play() Future 完成不再复位新状态。
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _player.playerStateStream.listen((state) {
      if (!mounted) return;
      if (state.processingState == ProcessingState.completed &&
          _playing != null) {
        setState(() => _playing = null);
      }
    });
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle(String kind) async {
    final url = widget.audioUrl(kind);
    if (url == null) return;
    final generation = ++_generation;
    if (_playing == kind) {
      setState(() => _playing = null);
      await _player.stop();
      return;
    }
    setState(() => _playing = kind);
    try {
      await _player.setUrl(url);
      if (!mounted || generation != _generation) return;
      // just_audio 的 play() 在播完/停止时才完成，不能等它返回再显示播放态。
      unawaited(_player.play());
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(() => _playing = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final kinds = _accents.keys
        .where(
          (k) => widget.ipas.containsKey(k) || widget.audioUrl(k) != null,
        )
        .toList();
    if (kinds.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final kind in kinds)
          Semantics(
            button: true,
            enabled: widget.audioUrl(kind) != null,
            label: [
              _accents[kind],
              if (widget.ipas[kind]?.isNotEmpty ?? false)
                '/${widget.ipas[kind]}/',
            ].join(' '),
            child: OutlinedButton.icon(
              key: ValueKey('pronunciation-$kind'),
              onPressed: widget.audioUrl(kind) == null
                  ? null
                  : () => unawaited(_toggle(kind)),
              icon: Icon(
                _playing == kind ? Icons.stop : Icons.volume_up,
                size: 16,
              ),
              label: Text(
                [
                  _accents[kind],
                  if (widget.ipas[kind]?.isNotEmpty ?? false)
                    '/${widget.ipas[kind]}/',
                ].join('  '),
              ),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 36),
                side: BorderSide(
                  color: _playing == kind
                      ? AppPalette.of(context).accentText
                      : AppPalette.of(context).border,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
