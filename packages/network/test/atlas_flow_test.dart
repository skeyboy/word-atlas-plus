import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_network/network.dart';

/// 从 packages/network 运行时，../../ 指向仓库根目录。
const _indexPath = '../../reference/word-atlas/public/atlas/index.json';
const _entryPath = '../../reference/word-atlas/public/atlas/entries/0.json';

/// 兼容从 packages/network 或仓库根目录运行 dart test。
File _dataFile(String relativeToNetwork) {
  final file = _tryDataFile(relativeToNetwork);
  if (file != null) return file;
  throw StateError(
      '找不到数据文件 $relativeToNetwork，已尝试: ${_candidates(relativeToNetwork).join(' / ')}');
}

/// 只在文件存在时返回，用于判断参考数据是否就绪。
File? _tryDataFile(String relativeToNetwork) {
  for (final path in _candidates(relativeToNetwork)) {
    final file = File(path);
    if (file.existsSync()) return file;
  }
  return null;
}

List<String> _candidates(String relativeToNetwork) =>
    [relativeToNetwork, 'packages/network/$relativeToNetwork'];

void main() {
  // reference/word-atlas 是 git submodule（约 1.4G）。CI 的 checkout 默认不拉取
  // 子模块，本地未初始化时同理。数据缺失属于「环境未就绪」而非解析回归，
  // 因此显式跳过并给出原因，避免把缺文件误报成失败。
  if (_tryDataFile(_indexPath) == null || _tryDataFile(_entryPath) == null) {
    test(
      '真实词库回归需要 reference/word-atlas',
      () {},
      skip: 'reference/word-atlas 未初始化（CI 不拉取 submodule）；'
          '本地执行 `git submodule update --init reference/word-atlas` 后自动运行',
    );
    return;
  }

  late final AtlasIndexDto dto;
  late final List<WordRef> refs;
  late final StudySessionService service;
  final now = DateTime(2026, 1, 1, 9);

  setUpAll(() {
    final raw = jsonDecode(_dataFile(_indexPath).readAsStringSync()) as Map<String, dynamic>;
    dto = AtlasIndexDto.fromJson(raw);
    refs = [
      for (var i = 0; i < dto.words.length; i++) WordRef.fromList(dto.words[i], i),
    ];
    service = StudySessionService(refs);
  });

  group('真实词库索引解析', () {
    test('index.json 含 7298 词 / 19 topics / chunk=100', () {
      expect(dto.id, 'word-atlas-open');
      expect(dto.count, 7298);
      expect(dto.words, hasLength(7298));
      expect(dto.topics, hasLength(19));
      expect(dto.chunk, 100);
      expect(dto.cefr, ['A1', 'A2', 'B1', 'B2', 'C1', 'C2']);
    });

    test('WordRef.fromList 生成 7298 个 id 唯一、字段合理的引用', () {
      expect(refs, hasLength(dto.words.length));
      expect(refs.map((r) => r.id).toSet().length, refs.length);
      for (final r in refs) {
        expect(r.id, isNotEmpty, reason: 'id 不能为空: $r');
        expect(r.word, isNotEmpty, reason: 'word 不能为空: $r');
        expect(r.zh, isNotEmpty, reason: 'zh 不能为空: $r');
        expect(r.cefr, inInclusiveRange(0, 5), reason: 'cefr 越界: $r');
        expect(r.topic, inInclusiveRange(0, 18), reason: 'topic 越界: $r');
        expect(r.media, greaterThanOrEqualTo(0), reason: 'media 为负: $r');
      }
      expect(refs.first.order, 0);
      expect(refs.last.order, refs.length - 1);
      expect(service.byId.length, refs.length);
    });
  });

  group('今日计划与会话构建', () {
    test('空进度下 fresh 受 dailyNew 限制、minutes 至少为 1', () {
      const settings = AppSettings();
      final plan = service.todayPlan(Progress(), settings, now: now);
      expect(plan.due, isEmpty);
      expect(plan.fresh, hasLength(settings.dailyNew));
      expect(plan.fresh.length, lessThanOrEqualTo(settings.dailyNew));
      expect(plan.minutes, greaterThanOrEqualTo(1));

      final limited = service.todayPlan(Progress(), const AppSettings(dailyNew: 3), now: now);
      expect(limited.fresh, hasLength(3));
    });

    test('buildSession：新词先 intro 后 quiz，选项去重且含正确答案', () {
      final session = service.buildSession(
        Progress(),
        const AppSettings(dailyNew: 10),
        now: now,
      );
      expect(session.reviewIds, isEmpty);
      expect(session.newIds, hasLength(10));

      final intros = session.steps.whereType<StudyIntro>().toList();
      final quizzes = session.steps.whereType<StudyQuiz>().toList();
      expect(intros, hasLength(10));
      expect(quizzes, hasLength(10));

      // 每 5 个新词一组：先 5 个 intro，再 5 个乱序 quiz。
      expect(session.steps.sublist(0, 5).every((s) => s is StudyIntro), isTrue);
      expect(session.steps.sublist(5, 10).every((s) => s is StudyQuiz), isTrue);
      expect(session.steps.sublist(10, 15).every((s) => s is StudyIntro), isTrue);
      expect(session.steps.sublist(15, 20).every((s) => s is StudyQuiz), isTrue);

      final introIds = intros.map((s) => s.id).toList();
      expect(introIds.toSet().length, introIds.length);
      final quizIds = quizzes.map((s) => s.id).toList();
      expect(quizIds.toSet().length, quizIds.length);
      expect(quizIds.toSet(), session.newIds.toSet());
      expect(quizIds, isNot(introIds), reason: 'quiz 顺序经过洗牌，不应等于 intro 顺序');

      for (final q in quizzes) {
        if (q.kind == QuizKind.spell) {
          expect(q.options, isEmpty, reason: '拼写题不需要选项');
        } else {
          expect(q.options, hasLength(4), reason: '选择题应有 4 个选项: ${q.id}');
          expect(q.options.toSet().length, 4, reason: '选项应互不重复: ${q.id}');
          expect(q.options, contains(q.id), reason: '选项应包含正确答案: ${q.id}');
        }
      }
    });

    test('reviewOnly 只生成复习步骤且无 intro', () {
      final card = service.fsrs.newCard(now).copyWith(
            due: now.subtract(const Duration(days: 1)).millisecondsSinceEpoch,
          );
      final p = Progress(cards: {'library': card});
      final session = service.buildSession(p, const AppSettings(), reviewOnly: true, now: now);
      expect(session.reviewIds, ['library']);
      expect(session.newIds, isEmpty);
      expect(session.steps, hasLength(1));
      expect(session.steps.single, isA<StudyQuiz>());
    });
  });

  group('评分与 FSRS 调度', () {
    test('gradeFor 四档评分与 fsrs.review 产生合法 CardState', () {
      expect(service.gradeFor(QuizKind.meaning, correct: false, ms: 1000), Rating.again);
      expect(
        service.gradeFor(QuizKind.meaning, correct: true, ms: 1000, hinted: true),
        Rating.hard,
      );
      expect(service.gradeFor(QuizKind.spell, correct: true, ms: 1000), Rating.easy);
      expect(service.gradeFor(QuizKind.meaning, correct: true, ms: 1000), Rating.good);
      expect(FsrsScheduler.defaultWeights, hasLength(21));

      const legalStates = {
        FsrsScheduler.stateNew,
        FsrsScheduler.stateLearning,
        FsrsScheduler.stateReview,
        FsrsScheduler.stateRelearning,
      };
      for (final grade in [Rating.again, Rating.hard, Rating.good, Rating.easy]) {
        final card = service.fsrs.review(null, grade, now);
        expect(card.s, greaterThan(0), reason: '复习后稳定度应大于 0: grade=$grade');
        expect(card.due, greaterThan(now.millisecondsSinceEpoch), reason: 'due 应晚于现在');
        expect(card.st, anyOf(legalStates.toList()));
        expect(card.reps, 1);
        expect(
          service.fsrs.preview(null, now)[grade],
          card.due - now.millisecondsSinceEpoch,
          reason: 'preview 应与 review 的 due 一致',
        );
      }
    });
  });

  group('持久化往返', () {
    test('Progress 与 AppSettings：JSON 字符串往返一致', () {
      final card = service.fsrs.review(null, Rating.good, now);
      final session = service.buildSession(
        Progress(),
        const AppSettings(dailyNew: 10),
        now: now,
      );
      final stat = const DayStat(n: 1, r: 1, c: 1, t: 1);
      final round = TypingRound(
        at: now.millisecondsSinceEpoch,
        mode: 'normal',
        items: 20,
        wpm: 42,
        accuracy: 0.96,
      );
      final progress = Progress(
        cards: {'library': card},
        bookmarks: const ['library', 'Thursday'],
        days: {service.dayKey(now): stat},
        typing: [round],
        session: session,
        mistakes: const ['library'],
      );

      // 生产持久化（saveProgress / exportBackup / importBackup）一律走
      // jsonEncode → jsonDecode → fromJson：jsonEncode 会递归调用各 freezed
      // 子类的 toJson()，解码后是纯净 Map<String, dynamic>，强转成立。
      final encoded = jsonEncode(progress.toJson());
      final decoded = jsonDecode(encoded) as Map<String, dynamic>;
      final restored = Progress.fromJson(decoded);

      // toJson() 输出中的嵌套字段仍是对象而非纯 JSON Map，所以不要在内存里
      // 直接做 Progress.fromJson(progress.toJson())；经 JSON 字符串往返即正确。
      expect(restored.cards['library'], card);
      expect(restored.bookmarks, progress.bookmarks);
      expect(restored.days, progress.days);
      expect(restored.typing, progress.typing);
      expect(restored.session?.steps, session.steps);
      expect(restored.session?.newIds, session.newIds);
      expect(restored.session?.reviewIds, session.reviewIds);
      expect(restored.mistakes, progress.mistakes);
      expect(restored, progress);

      const settings = AppSettings(
        accent: Accent.us,
        dailyNew: 7,
        spell: false,
        theme: 'dark',
      );
      final settingsDecoded =
          jsonDecode(jsonEncode(settings.toJson())) as Map<String, dynamic>;
      expect(AppSettings.fromJson(settingsDecoded), settings);
    });
  });

  group('完整词条解析', () {
    test('entries/0.json 首条可被 WordEntry 解析且 senses 非空', () {
      final raw = jsonDecode(_dataFile(_entryPath).readAsStringSync()) as List<dynamic>;
      expect(raw, isNotEmpty);
      final entry = WordEntry.fromJson(raw.first as Map<String, dynamic>);
      expect(entry.id, 'library');
      expect(entry.w, 'library');
      expect(entry.senses, isNotEmpty);
      expect(entry.ex, isNotEmpty);
      expect(entry.senses.first.en, isNotEmpty);
      expect(entry.senses.first.zh, isNotEmpty);
    });
  });
}
