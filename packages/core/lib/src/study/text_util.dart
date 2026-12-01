import 'dart:math';

/// 与参考项目 lib/text.ts 对齐的确定性文本工具：
/// 同一输入产生同一伪随机序列，保证题中选项与重试顺序可复现。

/// 归一化：小写、去除首尾空白与多余标点。
String normalize(String s) => s
    .toLowerCase()
    .replaceAll(RegExp("[’']"), '')
    .replaceAll(RegExp(r'[^\p{L}\p{N}\s]', unicode: true), '')
    .trim();

/// FNV-1a 风格字符串哈希，返回非负整数。
int hashSeed(String s) {
  var h = 2166136261;
  for (final code in s.codeUnits) {
    h ^= code;
    h = (h * 16777619) & 0xffffffff;
  }
  return h & 0x7fffffff;
}

/// 用种子对列表做原地洗牌（Fisher-Yates），确定性可复现。
void shuffle<T>(List<T> list, int seed) {
  final rand = Random(seed);
  for (var i = list.length - 1; i > 0; i--) {
    final j = rand.nextInt(i + 1);
    final tmp = list[i];
    list[i] = list[j];
    list[j] = tmp;
  }
}

/// 中文释义按分隔符切成独立义项，并剥离词性前缀。
Set<String> senses(String zh) => zh
    .split(RegExp(r'[｜|；;，,、/]'))
    .map((part) => part.replaceFirst(RegExp(r'^[a-z.]+\s*'), '').trim())
    .map(normalize)
    .where((s) => s.isNotEmpty)
    .toSet();
