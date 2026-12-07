import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:word_atlas_core/core.dart';

import '../theme/app_theme.dart';

/// 英音 / 美音 / 例句 三个播放按钮，URL 由词库数据源按媒体位标记构造。
class AudioBar extends StatefulWidget {
  const AudioBar({super.key, required this.entry, required this.audioUrl});

  final WordEntry entry;
  final String? Function(String kind) audioUrl;

  @override
  State<AudioBar> createState() => _AudioBarState();
}

class _AudioBarState extends State<AudioBar> {
  final AudioPlayer _player = AudioPlayer();
  String? _playing;

  @override
  void initState() {
    super.initState();
    _player.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed && mounted) {
        setState(() => _playing = null);
      }
    });
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _play(String kind) async {
    final url = widget.audioUrl(kind);
    if (url == null) return;
    setState(() => _playing = kind);
    try {
      await _player.setUrl(url);
      await _player.play();
    } catch (_) {
      if (mounted) setState(() => _playing = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _button('uk', Icons.record_voice_over, 'UK'),
        _button('us', Icons.record_voice_over, 'US'),
        _button('ex', Icons.volume_up, 'EX'),
      ],
    );
  }

  Widget _button(String kind, IconData icon, String label) {
    final enabled = widget.audioUrl(kind) != null;
    return OutlinedButton.icon(
      onPressed: enabled ? () => _play(kind) : null,
      icon: Icon(icon, size: 16),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 36),
        side: BorderSide(
          color: _playing == kind
              ? AppPalette.of(context).accentText
              : AppPalette.of(context).border,
        ),
      ),
    );
  }
}
