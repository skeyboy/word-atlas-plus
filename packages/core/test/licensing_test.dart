import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';

void main() {
  group('ContentPolicy', () {
    test('默认授权状态为 internalOnly', () {
      expect(ContentPolicy.license, ContentLicense.internalOnly);
      expect(ContentPolicy.licenseEnv, 'internal');
    });

    test('调试/测试构建允许远程书籍内容，便于内部验证', () {
      // dart test 下 dart.vm.product 为 false。
      expect(ContentPolicy.isProductBuild, isFalse);
      expect(ContentPolicy.remoteCopyrightedEnabled, isTrue);
    });

    test('分发说明始终带有授权状态前缀', () {
      expect(ContentPolicy.distributionNoteZh, startsWith('内容授权：'));
    });
  });

  group('AppSettings 考试计划字段', () {
    test('旧备份缺字段时取默认值', () {
      final s = AppSettings.fromJson(const <String, dynamic>{});
      expect(s.examDate, isEmpty);
      expect(s.targetBand, 6.5);
      expect(s.planAuto, isFalse);
    });

    test('往返序列化保留考试计划', () {
      final s = const AppSettings()
          .copyWith(examDate: '2027-03-06', targetBand: 7.5, planAuto: true);
      final back = AppSettings.fromJson(s.toJson());
      expect(back.examDate, '2027-03-06');
      expect(back.targetBand, 7.5);
      expect(back.planAuto, isTrue);
    });
  });

  group('BooksPrefs 高亮开关', () {
    test('旧数据默认开启高亮', () {
      expect(BooksPrefs.fromJson(const <String, dynamic>{}).highlight, isTrue);
    });
  });
}
