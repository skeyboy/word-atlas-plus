import 'package:test/test.dart';
import 'package:word_atlas_feature_atlas/src/atlas_deeplink.dart';

const _topics = [
  ['thinking', '思考'],
  ['life', '生活'],
];

void main() {
  group('deepLinkTopic', () {
    test('存在的 key 且与当前话题不同 → 返回该 key', () {
      expect(
        deepLinkTopic(topics: _topics, key: 'life', current: null),
        'life',
      );
      expect(
        deepLinkTopic(topics: _topics, key: 'life', current: 'thinking'),
        'life',
      );
    });

    test('与当前话题相同 → null（避免重复应用）', () {
      expect(
        deepLinkTopic(topics: _topics, key: 'thinking', current: 'thinking'),
        isNull,
      );
    });

    test('不存在的 key → null', () {
      expect(
        deepLinkTopic(topics: _topics, key: 'food', current: null),
        isNull,
      );
    });

    test('null / 空串 / 纯空白 → null', () {
      expect(deepLinkTopic(topics: _topics, key: null, current: null), isNull);
      expect(deepLinkTopic(topics: _topics, key: '', current: null), isNull);
      expect(deepLinkTopic(topics: _topics, key: '   ', current: null), isNull);
    });

    test('话题显示名不能当 key 使用', () {
      expect(
        deepLinkTopic(topics: _topics, key: '思考', current: null),
        isNull,
      );
    });

    test('首尾空白被忽略后仍能命中 key', () {
      expect(
        deepLinkTopic(topics: _topics, key: ' life ', current: null),
        'life',
      );
    });
  });
}
