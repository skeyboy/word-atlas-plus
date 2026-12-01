import 'package:word_atlas_core/core.dart';

/// 线上 `atlas/extras/readings` JSON 到 core 领域模型的转换器。
class ReadingIndexDto {
  ReadingIndexDto.fromJson(Map<String, dynamic> json) {
    if (json['v'] != 1 || json['items'] is! List) {
      throw const FormatException('短文暂时没能打开');
    }
    items = [
      for (final item in json['items'] as List)
        if (item is Map<String, dynamic>) _meta(item),
    ];
  }

  late final List<ReadingMeta> items;

  List<ReadingMeta> toDomain() => items;

  static ReadingMeta _meta(Map<String, dynamic> m) {
    final id = m['id'];
    final title = m['title'];
    final titleZh = m['titleZh'];
    final topic = m['topic'];
    final cefr = m['cefr'];
    final ids = m['ids'];
    if (id is! String ||
        title is! String ||
        titleZh is! String ||
        topic is! String ||
        cefr is! int ||
        ids is! List) {
      throw const FormatException('短文暂时没能打开');
    }
    return ReadingMeta(
      id: id,
      title: title,
      titleZh: titleZh,
      topic: topic,
      cefr: cefr,
      ids: [for (final v in ids) if (v is String) v],
    );
  }
}

/// 单篇短文详情：[ReadingDetail.quizzes] 由线上 `q` 字段转换而来。
class ReadingDetailDto {
  ReadingDetailDto.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final title = json['title'];
    final titleZh = json['titleZh'];
    final topic = json['topic'];
    final cefr = json['cefr'];
    final ids = json['ids'];
    final paras = json['paras'];
    final zh = json['zh'];
    if (id is! String ||
        title is! String ||
        titleZh is! String ||
        topic is! String ||
        cefr is! int ||
        ids is! List ||
        paras is! List ||
        zh is! List) {
      throw const FormatException('这篇短文还没有准备好，请稍后重试。');
    }
    final enParas = [for (final v in paras) if (v is String) v];
    final zhParas = [for (final v in zh) if (v is String) v];
    if (enParas.isEmpty) {
      throw const FormatException('这篇短文还没有准备好，请稍后重试。');
    }
    // 中文缺失时按段降级为空串，保证逐段一一对应。
    final alignedZh = zhParas.length == enParas.length
        ? zhParas
        : [
            for (var i = 0; i < enParas.length; i++)
              i < zhParas.length ? zhParas[i] : '',
          ];
    final rawQuizzes = json['q'];
    final quizzes = <ReadingQuiz>[];
    if (rawQuizzes is List) {
      for (final item in rawQuizzes) {
        if (item is! Map<String, dynamic>) continue;
        final statement = item['s'];
        final why = item['why'];
        final answer = item['a'];
        if (statement is! String || statement.isEmpty || why is! String) continue;
        if (answer is! String) continue;
        quizzes.add(
          ReadingQuiz(
            statement: statement,
            answer: QuizAnswer.from(answer),
            why: why,
          ),
        );
      }
    }
    detail = ReadingDetail(
      id: id,
      title: title,
      titleZh: titleZh,
      topic: topic,
      cefr: cefr,
      ids: [for (final v in ids) if (v is String) v],
      paras: enParas,
      zh: alignedZh,
      quizzes: quizzes,
    );
  }

  late final ReadingDetail detail;

  ReadingDetail toDomain() => detail;
}
