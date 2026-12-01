import 'package:flutter/widgets.dart';

/// 响应式断点：PC 与移动端共用一套业务页面，仅外壳不同。
class Breakpoints {
  static const double compact = 600;
  static const double medium = 1000;
}

enum ScreenSize { compact, medium, expanded }

class Responsive extends StatelessWidget {
  const Responsive({
    super.key,
    required this.compact,
    this.medium,
    required this.expanded,
  });

  final Widget compact;
  final Widget? medium;
  final Widget expanded;

  static ScreenSize of(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    if (w < Breakpoints.compact) return ScreenSize.compact;
    if (w < Breakpoints.medium) return ScreenSize.medium;
    return ScreenSize.expanded;
  }

  @override
  Widget build(BuildContext context) {
    return switch (of(context)) {
      ScreenSize.compact => compact,
      ScreenSize.medium => medium ?? expanded,
      ScreenSize.expanded => expanded,
    };
  }
}

/// 内容最大宽度约束，避免宽屏上文本无限拉长。
class ContentWidth extends StatelessWidget {
  const ContentWidth({super.key, required this.child, this.maxWidth = 900});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}
