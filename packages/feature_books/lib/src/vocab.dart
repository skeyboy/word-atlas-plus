import 'package:word_atlas_core/core.dart';

/// 章末雅思词表：取全章 level>=2 的词，按小写去重，
/// level 降序、同 level 按首次出现顺序，最多 [maxCount] 个。
List<WordToken> buildChapterVocab(
  List<Paragraph> paras,
  {int maxCount = 24,
  int minLevel = 2}
) {
  final seen = <String>{};
  final picked = <WordToken>[];
  for (final para in paras) {
    for (final token in para.words) {
      if (token.level < minLevel) continue;
      final key = token.word.toLowerCase();
      if (!seen.add(key)) continue;
      picked.add(token);
    }
  }
  final indexed = List<(int, WordToken)>.generate(
    picked.length,
    (i) => (i, picked[i]),
  );
  indexed.sort((x, y) {
    final byLevel = y.$2.level.compareTo(x.$2.level);
    return byLevel != 0 ? byLevel : x.$1.compareTo(y.$1);
  });
  return indexed.take(maxCount).map((e) => e.$2).toList();
}

/// 词难度标签，对应 words 等级 0..3。
String vocabLevelLabel(int level) => switch (level) {
      3 => 'C1–C2',
      2 => 'B2',
      1 => 'B1',
      _ => '基础',
    };
