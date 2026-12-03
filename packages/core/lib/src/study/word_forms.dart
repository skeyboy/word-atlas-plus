import 'text_util.dart';

/// 句中词形 → 词库原形 的匹配。
///
/// 词库只有原形索引（7298 条），而例句里出现的是 declined / declining /
/// studies 这类屈折形式。这里用一组确定性的后缀剥离规则逐级回退，命中词库
/// 即返回原形，供「点按例句单词查词」使用。
///
/// 规则只覆盖规则屈折（-s / -es / -ies / -ed / -ied / -ing / -er / -est /
/// -ly / -ily）；不规则形式（went、children）不在覆盖范围内，会返回 null，
/// 调用方按「不可点」处理，不会误配到无关词条。

/// 返回 [raw] 可能归属的原形候选，按优先级排列，首个即归一化后的原样。
///
/// 只做字符串变换，不查词库；是否命中由 [resolveWordId] 决定。
List<String> wordFormCandidates(String raw) {
  final word = normalize(raw);
  if (word.isEmpty) return const <String>[];
  final out = <String>[word];

  void add(String candidate) {
    if (candidate.length >= 2 && !out.contains(candidate)) out.add(candidate);
  }

  // 复数 / 第三人称单数。
  if (word.endsWith('ies') && word.length > 4) {
    add('${word.substring(0, word.length - 3)}y');
  }
  if (word.endsWith('es') && word.length > 3) {
    add(word.substring(0, word.length - 2));
  }
  if (word.endsWith('s') && !word.endsWith('ss') && word.length > 3) {
    add(word.substring(0, word.length - 1));
  }

  // 过去式 / 过去分词。
  if (word.endsWith('ied') && word.length > 4) {
    add('${word.substring(0, word.length - 3)}y');
  }
  if (word.endsWith('ed') && word.length > 3) {
    add(word.substring(0, word.length - 2));
    // hoped → hope，以及 stopped → stopp（下面再剥一个重复辅音）。
    add(word.substring(0, word.length - 1));
  }

  // 现在分词：making → mak → make；running → runn → run。
  if (word.endsWith('ing') && word.length > 4) {
    add(word.substring(0, word.length - 3));
    add('${word.substring(0, word.length - 3)}e');
  }

  // 比较级 / 最高级：bigger → bigg → big。
  if (word.endsWith('est') && word.length > 5) {
    add(word.substring(0, word.length - 3));
  }
  if (word.endsWith('er') && word.length > 4) {
    add(word.substring(0, word.length - 2));
  }

  // 副词：quickly → quick；happily → happi → happy。
  if (word.endsWith('ily') && word.length > 4) {
    add('${word.substring(0, word.length - 3)}y');
  }
  if (word.endsWith('ly') && word.length > 4) {
    add(word.substring(0, word.length - 2));
  }

  // 双写辅音还原：stopp → stop、runn → run、bigg → big。
  // 'll' / 'ss' / 'zz' 是合法词尾（call、pass、buzz），剥掉也不会误配，
  // 因为最终还要在词库里命中才生效。
  for (final candidate in List<String>.of(out)) {
    if (candidate.length < 3) continue;
    final last = candidate[candidate.length - 1];
    final prev = candidate[candidate.length - 2];
    if (last == prev && _isConsonant(last)) {
      add(candidate.substring(0, candidate.length - 1));
    }
  }

  return out;
}

/// 在 [index]（小写原形 → 词条 id）里查 [raw] 的词条 id，找不到返回 null。
String? resolveWordId(String raw, Map<String, String> index) {
  if (index.isEmpty) return null;
  for (final candidate in wordFormCandidates(raw)) {
    final id = index[candidate];
    if (id != null) return id;
  }
  return null;
}

bool _isConsonant(String char) =>
    !const <String>{'a', 'e', 'i', 'o', 'u'}.contains(char);
