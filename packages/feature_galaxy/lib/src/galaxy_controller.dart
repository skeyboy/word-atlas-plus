import 'dart:math';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

part 'galaxy_controller.g.dart';

/// 星点状态：未学星尘 / 学习中 / 已掌握。
enum StarStatus { dust, learning, mastered }

/// 一颗星对应一个词条，坐标归一化到 0..1。
class Star {
  const Star({
    required this.id,
    required this.word,
    required this.zh,
    required this.x,
    required this.y,
    required this.topic,
    required this.status,
  });

  final String id;
  final String word;
  final String zh;
  final double x;
  final double y;
  final int topic;
  final StarStatus status;
}

/// 一个话题星座簇的统计，供详情面板与点击命中使用。
class TopicStat {
  const TopicStat({
    required this.index,
    required this.key,
    required this.label,
    required this.total,
    required this.learned,
    required this.mastered,
    required this.pendingIds,
    required this.cx,
    required this.cy,
  });

  final int index;
  final String key;
  final String label;
  final int total;
  final int learned;
  final int mastered;

  /// 该话题尚未学习的词 id，按词库顺序排列。
  final List<String> pendingIds;

  /// 簇中心的归一化坐标。
  final double cx;
  final double cy;

  double get learnedRate => total == 0 ? 0 : learned / total;
  double get masteredRate => total == 0 ? 0 : mastered / total;
}

class GalaxyState {
  const GalaxyState({
    required this.stars,
    required this.topics,
    required this.total,
    required this.learned,
    required this.mastered,
    required this.masteryRate,
  });

  final List<Star> stars;
  final List<TopicStat> topics;
  final int total;
  final int learned;
  final int mastered;

  /// 整体掌握率 0..1。
  final double masteryRate;

  /// 指定话题的待学词 id；索引越界时返回空列表。
  List<String> pendingIdsFor(int topicIndex) =>
      topicIndex >= 0 && topicIndex < topics.length
          ? topics[topicIndex].pendingIds
          : const <String>[];
}

@riverpod
class GalaxyController extends _$GalaxyController {
  @override
  Future<GalaxyState> build() async {
    final source = ref.watch(atlasSourceProvider);
    final store = ref.watch(progressStoreProvider);
    final fsrs = ref.watch(fsrsSchedulerProvider);

    final info = await source.loadIndex();
    final refs = await source.loadWordRefs();
    final cards = store.progress.cards;

    final byTopic = <int, List<WordRef>>{};
    for (final ref in refs) {
      (byTopic[ref.topic] ??= <WordRef>[]).add(ref);
    }

    final stars = <Star>[];
    final stats = <TopicStat>[];
    final topicCount = info.topics.isEmpty ? 1 : info.topics.length;
    const goldenAngle = 2.399963229728653;

    for (var t = 0; t < topicCount; t++) {
      final names = t < info.topics.length ? info.topics[t] : const <String>[];
      final key = names.isNotEmpty ? names[0] : '$t';
      final label = names.length > 1 ? names[1] : key;
      final group = byTopic[t] ?? const <WordRef>[];

      // 簇中心沿椭圆分布，顶部/底部留出标题与统计条的空间。
      final angle = t / topicCount * 2 * pi - pi / 2;
      final cx = (0.5 + 0.30 * cos(angle)).clamp(0.12, 0.88).toDouble();
      final cy = (0.5 + 0.32 * sin(angle)).clamp(0.14, 0.86).toDouble();

      var learned = 0;
      var mastered = 0;
      final pending = <String>[];

      for (var i = 0; i < group.length; i++) {
        final r = group[i];
        final card = cards[r.id];
        final isLearned = card != null;
        final isMastered = fsrs.isMastered(card);
        if (isLearned) learned++;
        if (isMastered) mastered++;
        if (!isLearned) pending.add(r.id);

        // 黄金角螺旋：同簇内的星点既聚拢又不互相重叠。
        final a = i * goldenAngle + angle;
        final rad = 0.012 + 0.085 * sqrt((i + 1) / max(1, group.length));
        stars.add(Star(
          id: r.id,
          word: r.word,
          zh: r.zh,
          x: (cx + rad * cos(a)).clamp(0.02, 0.98).toDouble(),
          y: (cy + rad * sin(a)).clamp(0.02, 0.98).toDouble(),
          topic: t,
          status: isMastered
              ? StarStatus.mastered
              : isLearned
                  ? StarStatus.learning
                  : StarStatus.dust,
        ));
      }

      stats.add(TopicStat(
        index: t,
        key: key,
        label: label,
        total: group.length,
        learned: learned,
        mastered: mastered,
        pendingIds: List<String>.unmodifiable(pending),
        cx: cx,
        cy: cy,
      ));
    }

    // 防御：topic 索引越界的词也纳入总览中心，避免漏统计。
    for (final r in refs) {
      if (r.topic >= 0 && r.topic < topicCount) continue;
      final card = cards[r.id];
      stars.add(Star(
        id: r.id,
        word: r.word,
        zh: r.zh,
        x: 0.5,
        y: 0.5,
        topic: 0,
        status: fsrs.isMastered(card)
            ? StarStatus.mastered
            : card != null
                ? StarStatus.learning
                : StarStatus.dust,
      ));
    }

    final total = refs.length;
    final learned = stars.where((s) => s.status != StarStatus.dust).length;
    final mastered = stars.where((s) => s.status == StarStatus.mastered).length;

    return GalaxyState(
      stars: List<Star>.unmodifiable(stars),
      topics: List<TopicStat>.unmodifiable(stats),
      total: total,
      learned: learned,
      mastered: mastered,
      masteryRate: total == 0 ? 0 : mastered / total,
    );
  }
}
