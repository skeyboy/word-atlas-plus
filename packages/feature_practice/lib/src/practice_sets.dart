import 'package:json_annotation/json_annotation.dart';
import 'package:word_atlas_core/core.dart';

/// 听写句集与偏好（practice-reading.md §1.3）的纯逻辑。

/// 日常例句 / 雅思例句 / 交替混合。
@JsonEnum()
enum DictationSet {
  @JsonValue('daily')
  daily,
  @JsonValue('ielts')
  ielts,
  @JsonValue('mix')
  mix,
}

/// 句子来源：决定例句文本、口音与音频位。
enum DictationSource { daily, ielts }

/// 每轮题数（线上为 10；daily/ielts 10 题，mix 5+5）。
const int kPracticeQuestionsPerRound = 10;
const int kDictationMixEach = kPracticeQuestionsPerRound ~/ 2;

/// 听写候选项：由词库词条组装，便于纯函数选择与单测。
class DictationCandidate {
  const DictationCandidate({
    required this.id,
    required this.word,
    required this.zh,
    required this.ipa,
    required this.media,
    required this.dailyText,
    required this.dailyZh,
    required this.ieltsText,
    required this.ieltsZh,
    required this.hasDailyAudio,
    required this.hasIeltsAudio,
  });

  final String id;
  final String word;
  final String zh;
  final String ipa;
  final int media;
  final String dailyText;
  final String dailyZh;
  final String ieltsText;
  final String ieltsZh;
  final bool hasDailyAudio;
  final bool hasIeltsAudio;
}

/// 抽中的句子规格：供 controller 组装 PracticeItem。
class DictationItemSpec {
  const DictationItemSpec({
    required this.candidate,
    required this.source,
    required this.text,
    required this.zh,
  });

  final DictationCandidate candidate;
  final DictationSource source;
  final String text;
  final String zh;

  /// daily 用例句音频（英音），ielts 用第二例句音频（美音）。
  String get audioKind => source == DictationSource.daily ? 'ex' : 'ex2';
  String get accent => source == DictationSource.daily ? 'uk' : 'us';

  bool get audioAvailable => source == DictationSource.daily
      ? candidate.hasDailyAudio
      : candidate.hasIeltsAudio;
}

/// 音频缺失提示档位（§1.3 三条文案）。
enum DictationAudioNotice { none, partialIelts, deviceFallback, dailyFallback }

/// 按句集挑题：ielts 优先有 ex2 录音的词；mix 奇偶交替（先雅思后日常）。
///
/// [count] 默认每轮 10 题；mix 固定各占一半。结果保持确定性（同 seed 同结果）。
List<DictationItemSpec> pickDictationItems({
  required Iterable<DictationCandidate> candidates,
  required DictationSet set,
  required int seed,
  int? count,
}) {
  final all = candidates.toList();
  final total = count ?? kPracticeQuestionsPerRound;
  if (total <= 0 || all.isEmpty) return const <DictationItemSpec>[];

  final dailyPool = <DictationItemSpec>[];
  final ieltsPool = <DictationItemSpec>[];
  for (final c in all) {
    if (c.dailyText.trim().isNotEmpty) {
      dailyPool.add(DictationItemSpec(
        candidate: c,
        source: DictationSource.daily,
        text: c.dailyText,
        zh: c.dailyZh,
      ));
    }
    if (c.ieltsText.trim().isNotEmpty) {
      ieltsPool.add(DictationItemSpec(
        candidate: c,
        source: DictationSource.ielts,
        text: c.ieltsText,
        zh: c.ieltsZh,
      ));
    }
  }
  shuffle(dailyPool, seed);
  shuffle(ieltsPool, seed + 1);
  // 有录音的雅思例句优先，保证「尽量使用已有雅思录音」。
  ieltsPool.sort((a, b) =>
      (b.audioAvailable ? 0 : 1) - (a.audioAvailable ? 0 : 1));

  DictationItemSpec? next(List<DictationItemSpec> pool) =>
      pool.isEmpty ? null : pool.removeAt(0);

  final items = <DictationItemSpec>[];
  switch (set) {
    case DictationSet.daily:
      for (var i = 0; i < total; i++) {
        final item = next(dailyPool);
        if (item == null) break;
        items.add(item);
      }
    case DictationSet.ielts:
      for (var i = 0; i < total; i++) {
        final item = next(ieltsPool);
        if (item == null) break;
        items.add(item);
      }
    case DictationSet.mix:
      final each = count == null ? kDictationMixEach : (total / 2).ceil();
      for (var i = 0; i < total; i++) {
        final wantIelts = i.isEven;
        final pool = wantIelts ? ieltsPool : dailyPool;
        final ieltsUsed = items.where((x) => x.source == DictationSource.ielts).length;
        final dailyUsed = items.length - ieltsUsed;
        if (wantIelts && ieltsUsed >= each) continue;
        if (!wantIelts && dailyUsed >= each) continue;
        final item = next(pool);
        if (item != null) items.add(item);
      }
      // 某一侧不足时用另一侧补齐，保持总题数。
      while (items.length < total) {
        final item = next(ieltsPool) ?? next(dailyPool);
        if (item == null) break;
        items.add(item);
      }
  }
  return items;
}

/// 依据 IELTS 录音覆盖情况给出提示档位，UI 负责中英文案映射。
DictationAudioNotice dictationAudioNotice({
  required DictationSet set,
  required int ieltsAudioCount,
  required int itemCount,
  required bool deviceFallback,
}) {
  if (set == DictationSet.daily || itemCount == 0) {
    return DictationAudioNotice.none;
  }
  if (ieltsAudioCount <= 0) {
    return deviceFallback
        ? DictationAudioNotice.deviceFallback
        : DictationAudioNotice.dailyFallback;
  }
  if (ieltsAudioCount < itemCount) return DictationAudioNotice.partialIelts;
  return DictationAudioNotice.none;
}
