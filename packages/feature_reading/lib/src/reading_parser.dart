import 'package:word_atlas_core/core.dart';

/// 线上短文正文里的重点词标记：`[[词id|显示文本]]`。
final RegExp readingTokenPattern = RegExp(r'\[\[([^|\]]+)\|([^\]]+)\]\]');

/// 把一段正文拆成普通文本与可点击重点词 token。
///
/// 非法/未闭合的标记保持为普通文本，避免吞掉正文。
List<ReadingToken> parseReadingTokens(String paragraph) {
  final tokens = <ReadingToken>[];
  var cursor = 0;
  for (final match in readingTokenPattern.allMatches(paragraph)) {
    if (match.start > cursor) {
      tokens.add(ReadingTokenText(paragraph.substring(cursor, match.start)));
    }
    final id = match.group(1)!;
    final text = match.group(2)!;
    if (id.isNotEmpty && text.isNotEmpty) {
      tokens.add(
        ReadingTokenWord(id: id, text: text),
      );
    } else {
      tokens.add(ReadingTokenText(match.group(0)!));
    }
    cursor = match.end;
  }
  if (cursor < paragraph.length) {
    tokens.add(ReadingTokenText(paragraph.substring(cursor)));
  }
  return tokens;
}

/// 去掉 `[[id|text]]` 标记，得到纯文本（用于词数估算等）。
String readingPlainText(String paragraph) => paragraph.replaceAllMapped(
      readingTokenPattern,
      (match) => match.group(2) ?? '',
    );

/// 估算阅读分钟数：约 150 词/分钟，至少 1 分钟。
int readingMinutes(Iterable<String> paragraphs) {
  final words = paragraphs
      .map(readingPlainText)
      .expand((text) => text.split(RegExp(r'\s+')))
      .where((word) => word.isNotEmpty)
      .length;
  return words == 0 ? 1 : (words / 150).round().clamp(1, 60);
}
