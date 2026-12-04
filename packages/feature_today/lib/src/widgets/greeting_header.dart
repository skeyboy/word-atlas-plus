import 'dart:async';

import 'package:flutter/material.dart';
import 'package:word_atlas_localization/localization.dart';

import '../today_logic.dart';

/// 时段问候 + 日期 eyebrow；每分钟重算一次，跨时段/跨天自动刷新。
class GreetingHeader extends StatefulWidget {
  const GreetingHeader({super.key, this.now});

  /// 宿主今日页的基准时间：同天 resumed / 下拉刷新时更新，
  /// 用于让问候语与今日数据立即对齐；未传时回落到本地时钟。
  final DateTime? now;

  @override
  State<GreetingHeader> createState() => _GreetingHeaderState();
}

class _GreetingHeaderState extends State<GreetingHeader> {
  DateTime _now = DateTime.now();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _now = widget.now ?? DateTime.now();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void didUpdateWidget(covariant GreetingHeader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.now != null && widget.now != oldWidget.now) {
      setState(() => _now = widget.now!);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final greeting = switch (daypartOf(_now)) {
      Daypart.dawn => t.today.greetDawn,
      Daypart.morning => t.today.greetMorning,
      Daypart.noon => t.today.greetNoon,
      Daypart.afternoon => t.today.greetAfternoon,
      Daypart.evening => t.today.greetEvening,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          dayEyebrow(_now, zh: zh),
          style: theme.textTheme.bodySmall?.copyWith(letterSpacing: 1.1),
        ),
        const SizedBox(height: 6),
        Text(greeting, style: theme.textTheme.displayLarge),
      ],
    );
  }
}
