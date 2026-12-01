import 'dart:convert';

import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';

String _book(Object words, {String? name}) => jsonEncode(<String, dynamic>{
      if (name != null) 'name': name,
      'words': words,
    });

void main() {
  group('validateWordbook 根因', () {
    test('非法 JSON 返回唯一根因且 ok=false', () {
      final report = validateWordbook('not-json');
      expect(report.ok, isFalse);
      expect(report.words, 0);
      expect(report.topics, 0);
      expect(report.issues, ['不是合法的 JSON']);
    });

    test('顶层不是对象时返回唯一根因', () {
      expect(validateWordbook('[]').issues, ['顶层不是 JSON 对象']);
      expect(validateWordbook('"hello"').issues, ['顶层不是 JSON 对象']);
      expect(validateWordbook('[]').ok, isFalse);
    });

    test('缺少 words / words 非数组 / 空数组分别给出根因', () {
      expect(validateWordbook('{"name":"x"}').issues, ['缺少 words 数组']);
      expect(validateWordbook('{"words":"oops"}').issues, ['words 不是数组']);
      expect(validateWordbook('{"words":{}}').issues, ['words 不是数组']);
      expect(validateWordbook('{"words":[]}').issues, ['words 数组为空']);
    });
  });

  group('validateWordbook 逐条校验', () {
    test('统计有效词与去重话题数，缺 topic 归入 local', () {
      final report = validateWordbook(_book([
        {'w': 'apple', 'topic': 'food'},
        {'word': 'banana', 'topic': 'food'},
        {'w': 'run'},
      ]));

      expect(report.ok, isTrue);
      expect(report.words, 3);
      expect(report.topics, 2);
      expect(report.issues, isEmpty);
    });

    test('缺单词字段逐条报告，仍有有效词时 ok=true', () {
      final report = validateWordbook(_book([
        {'w': 'apple'},
        {'zh': '没有单词'},
        {'w': '  '},
        {'word': 'pear'},
      ]));

      expect(report.ok, isTrue);
      expect(report.words, 2);
      expect(report.issues, ['第 2 条缺少单词', '第 3 条缺少单词']);
    });

    test('全部条目无效时 ok=false', () {
      final report = validateWordbook(_book([
        {'zh': '只有释义'},
        'plain-string',
      ]));

      expect(report.ok, isFalse);
      expect(report.words, 0);
      expect(report.issues, ['第 1 条缺少单词', '第 2 条不是对象']);
    });

    test('重复 id / 重复单词计为提示但不影响 ok', () {
      final report = validateWordbook(_book([
        {'id': 'a', 'w': 'apple'},
        {'id': 'a', 'w': 'Apple'},
      ]));

      expect(report.ok, isTrue);
      expect(report.words, 2);
      expect(report.issues, hasLength(2));
      expect(report.issues[0], contains('id 重复'));
      expect(report.issues[1], contains('单词重复'));
    });

    test('问题超过 10 条时合并为「另有 N 处问题」且每条不超过 40 字', () {
      final report = validateWordbook(_book([
        for (var i = 0; i < 12; i++) {'zh': '第 $i 条没有单词'},
      ]));

      expect(report.ok, isFalse);
      expect(report.issues, hasLength(10));
      expect(report.issues.last, '另有 3 处问题');
      for (final issue in report.issues) {
        expect(issue.length, lessThanOrEqualTo(40));
      }
    });
  });

  group('wordbookTemplate', () {
    test('模板自身校验通过：3 个词、3 个话题、无问题', () {
      final template = wordbookTemplate();
      final report = validateWordbook(template);

      expect(report.ok, isTrue);
      expect(report.words, 3);
      expect(report.topics, 3);
      expect(report.issues, isEmpty);
      // 末尾无多余空白。
      expect(template, template.trimRight());
    });

    test('模板可直接被 AtlasWordbook 解析，缺 id 的条目自动生成', () {
      final book = AtlasWordbook.tryParse(wordbookTemplate());

      expect(book, isNotNull);
      expect(book!.name, '我的词库');
      expect(book.words, hasLength(3));
      expect(book.words.map((w) => w.id), ['tpl-1', 'local-2', 'tpl-3']);
      expect(book.words.first.zh, isNotEmpty);
      expect(book.words.first.ipa, isNotEmpty);
      expect(book.words.map((w) => w.cefr), ['C1', 'B2', 'B1']);
      expect(book.topics, hasLength(3));
      expect(book.toInfo().count, 3);
    });
  });
}
