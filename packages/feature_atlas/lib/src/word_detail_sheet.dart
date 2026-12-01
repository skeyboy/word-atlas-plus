import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'word_detail_content.dart';

/// 词卡详情：图鉴列表与星图共用。
Future<void> showWordDetail(BuildContext context, String id) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => WordDetailSheet(id: id),
    );

class WordDetailSheet extends ConsumerWidget {
  const WordDetailSheet({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (_, controller) =>
          WordDetailContent(id: id, controller: controller),
    );
  }
}
