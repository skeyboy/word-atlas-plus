import 'dart:convert';

import 'package:word_atlas_core/core.dart';

/// 离线下载相关测试的公共 fixture：短文详情 JSON / 字节 / id 解析 / 内存详情。
Map<String, dynamic> detailJson(String id) => <String, dynamic>{
      'id': id,
      'title': 'Title $id',
      'titleZh': '标题 $id',
      'topic': 'topic',
      'cefr': 2,
      'ids': <String>['w1'],
      'paras': <String>['Hello world.'],
      'zh': <String>['你好，世界。'],
      'q': <Map<String, dynamic>>[
        <String, dynamic>{'s': 'It is a test.', 'a': 'T', 'why': 'why'},
      ],
    };

List<int> detailBytes(String id) => utf8.encode(jsonEncode(detailJson(id)));

String idFromPath(String path) =>
    path.split('/').last.replaceFirst(RegExp(r'\.json$'), '');

ReadingDetail detail(String id) => ReadingDetail(
      id: id,
      title: 'Title $id',
      titleZh: '标题 $id',
      topic: 'topic',
      cefr: 2,
      ids: const <String>['w1'],
      paras: const <String>['Hello world.'],
      zh: const <String>['你好，世界。'],
      quizzes: <ReadingQuiz>[
        ReadingQuiz(statement: 'It is a test.', answer: QuizAnswer.t, why: 'why'),
      ],
    );
