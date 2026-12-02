import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_network/network.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'reading_quiz_logic.dart';

part 'reading_controller.g.dart';

/// 短文数据源由宿主 DI 容器提供。
@riverpod
ReadingSource readingSource(Ref ref) => appLocator<ReadingSource>();

/// Reading 离线包管理器由宿主 DI 提供；未注册时列表隐藏离线入口。
@riverpod
ReadingOfflineManager? readingOfflineManager(Ref ref) =>
    appLocator.isRegistered<ReadingOfflineManager>()
        ? appLocator<ReadingOfflineManager>()
        : null;

class ReadingState {
  const ReadingState({
    this.items = const <ReadingMeta>[],
    this.detail,
    this.detailError,
    this.bilingual = false,
    this.size = 1,
    this.answers = const <int, QuizAnswer>{},
    this.round = 1,
    this.result,
    this.offlineIds = const <String>{},
    this.offlineProgress,
    this.offlineResult,
  });

  final List<ReadingMeta> items;
  final ReadingDetail? detail;
  final String? detailError;
  final bool bilingual;
  final int size;

  /// 判断题作答：key 为有效题在 `validQuizzes` 中的下标，答后锁定。
  final Map<int, QuizAnswer> answers;

  /// 当前练习轮次，从 1 开始，每次「重新练习」+1。
  final int round;

  /// 本轮作答结果；全部有效题答完后写入。
  final ReadingResult? result;

  /// 已缓存（可离线阅读）的文章 id。
  final Set<String> offlineIds;

  /// 离线包批量下载进度 (done, total)；null 表示未在下载。
  final (int, int)? offlineProgress;

  /// 最近一次离线包批量下载结果。
  final ReadingOfflinePackResult? offlineResult;

  ReadingState copyWith({
    List<ReadingMeta>? items,
    ReadingDetail? detail,
    bool clearDetail = false,
    String? detailError,
    bool clearDetailError = false,
    bool? bilingual,
    int? size,
    Map<int, QuizAnswer>? answers,
    bool clearAnswers = false,
    int? round,
    ReadingResult? result,
    bool clearResult = false,
    Set<String>? offlineIds,
    (int, int)? offlineProgress,
    bool clearOfflineProgress = false,
    ReadingOfflinePackResult? offlineResult,
    bool clearOfflineResult = false,
  }) =>
      ReadingState(
        items: items ?? this.items,
        detail: clearDetail ? null : (detail ?? this.detail),
        detailError: clearDetailError ? null : (detailError ?? this.detailError),
        bilingual: bilingual ?? this.bilingual,
        size: size ?? this.size,
        answers: clearAnswers ? const <int, QuizAnswer>{} : (answers ?? this.answers),
        round: round ?? this.round,
        result: clearResult ? null : (result ?? this.result),
        offlineIds: offlineIds ?? this.offlineIds,
        offlineProgress: clearOfflineProgress
            ? null
            : (offlineProgress ?? this.offlineProgress),
        offlineResult:
            clearOfflineResult ? null : (offlineResult ?? this.offlineResult),
      );
}

@riverpod
class ReadingController extends _$ReadingController {
  @override
  Future<ReadingState> build() async {
    final store = ref.read(progressStoreProvider);
    final settings = store.settings;
    final items = await ref.watch(readingSourceProvider).loadReadingIndex();
    // 离线角标属于增强信息：磁盘扫描（在共享盘上可能很慢）不得阻塞列表首屏。
    // 先返回列表，再在后台补齐缓存 id；失败或卸载时静默忽略。
    return ReadingState(
      items: items,
      bilingual: settings.readingBilingual,
      size: settings.readingFontIndex.clamp(0, 4),
    );
  }

  /// 后台补齐离线角标；不进入 build 的等待链，避免共享盘磁盘扫描拖慢首屏。
  Future<void> loadOfflineIds() async {
    final manager = ref.read(readingOfflineManagerProvider);
    if (manager == null) return;
    try {
      final ids = (await manager.cachedIds()).toSet();
      if (ref.mounted) _patch((s) => s.copyWith(offlineIds: ids));
    } on Object {
      // 缓存目录不可读时保留空角标，不影响阅读。
    }
  }

  /// 批量预下载当前列表文章；进度与失败篇数写回 state 供列表展示。
  Future<void> downloadOfflinePack(List<String> ids) async {
    final manager = ref.read(readingOfflineManagerProvider);
    if (manager == null || ids.isEmpty) return;
    if (state.value?.offlineProgress != null) return;

    _patch(
      (s) => s.copyWith(
        offlineProgress: (0, ids.length),
        clearOfflineResult: true,
      ),
    );
    try {
      final result = await manager.ensureOfflinePack(
        ids,
        onProgress: (done, total) {
          if (ref.mounted) {
            _patch((s) => s.copyWith(offlineProgress: (done, total)));
          }
        },
      );
      final cached = await manager.cachedIds();
      if (!ref.mounted) return;
      _patch(
        (s) => s.copyWith(
          offlineIds: cached.toSet(),
          clearOfflineProgress: true,
          offlineResult: result,
        ),
      );
    } on Object catch (_) {
      if (!ref.mounted) return;
      _patch(
        (s) => s.copyWith(
          clearOfflineProgress: true,
          offlineResult: ReadingOfflinePackResult(
            failed: ids,
            errors: <String, String>{for (final id in ids) id: '下载失败'},
          ),
        ),
      );
    }
  }

  Future<void> loadDetail(String id) async {
    _patch(
      (s) => s.copyWith(
        clearDetail: true,
        clearDetailError: true,
        clearAnswers: true,
        clearResult: true,
        round: 1,
      ),
    );
    try {
      final detail = await ref.read(readingSourceProvider).loadReading(id);
      _patch((s) => s.copyWith(detail: detail));
    } catch (e) {
      _patch((s) => s.copyWith(detailError: '$e'));
    }
  }

  void retryIndex() => ref.invalidateSelf();

  Future<void> setBilingual(bool value) async {
    final store = ref.read(progressStoreProvider);
    await store.saveSettings(store.settings.copyWith(readingBilingual: value));
    _patch((s) => s.copyWith(bilingual: value));
    _refreshSettings();
  }

  Future<void> setSize(int value) async {
    final next = value.clamp(0, 4);
    final store = ref.read(progressStoreProvider);
    await store.saveSettings(store.settings.copyWith(readingFontIndex: next));
    _patch((s) => s.copyWith(size: next));
    _refreshSettings();
  }

  /// 单选锁定：同一题只能答一次；全部有效题答完时只写一次 drills。
  Future<void> answer(int index, QuizAnswer value) async {
    final current = state.value;
    if (current == null || current.result != null) return;
    final detail = current.detail;
    if (detail == null) return;
    final quizzes = quizQuestions(detail.quizzes);
    if (index < 0 || index >= quizzes.length) return;
    if (current.answers.containsKey(index)) return;

    final answers = <int, QuizAnswer>{...current.answers, index: value};
    final result = buildQuizResult(
      articleId: detail.id,
      quizzes: quizzes,
      answers: answers,
      at: DateTime.now().millisecondsSinceEpoch,
    );
    _patch((s) => s.copyWith(answers: answers, result: result));
    if (result != null) {
      // c 记「全对轮数」，与线上判断题语义一致（一轮计入 1 或 0）。
      await recordDrill(detail.id, correct: result.allCorrect ? 1 : 0);
    }
  }

  Future<void> retryQuiz() async {
    _patch(
      (s) => s.copyWith(
        clearAnswers: true,
        clearResult: true,
        round: s.round + 1,
      ),
    );
  }

  /// 阅读练习只写 `progress.drills`，不写 cards、不计入 FSRS 复习进度。
  Future<void> recordDrill(String id, {required int correct}) async {
    final store = ref.read(progressStoreProvider);
    final progress = store.progress;
    final now = DateTime.now().millisecondsSinceEpoch;
    await store.saveProgress(
      progress.copyWith(
        drills: applyReadingDrill(
          progress.drills,
          id,
          correct: correct,
          at: now,
        ),
      ),
    );
    // progressStream 是一次性 Stream，写入后必须手动 invalidate 才能反映最新数据。
    ref.invalidate(progressStreamProvider);
  }

  void _patch(ReadingState Function(ReadingState) updater) {
    final current = state.value;
    if (current == null) return;
    state = AsyncData(updater(current));
  }

  void _refreshSettings() {
    ref.invalidate(progressStreamProvider);
    ref.invalidate(appSettingsProvider);
  }
}
