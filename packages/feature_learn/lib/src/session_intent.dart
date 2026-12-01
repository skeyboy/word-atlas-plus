/// 会话意图：Today 在跳转 Learn 前写入，[LearnController] 构建会话时一次性取走。
///
/// 只影响本次会话：不会写入 [AppSettings]，也不会改动持久化的每日新词数。
/// 之所以用一次性静态通道而不是 Riverpod 状态，是为了避免在
/// `LearnController.build` 内改写 provider 状态，同时天然杜绝上一次意图泄漏到
/// 下一次普通会话。
class SessionIntent {
  const SessionIntent({
    this.reviewOnly = false,
    this.extraNew = 0,
    this.overrideDailyNew,
    this.progressExempt = false,
  });

  /// 只复习：不安排任何新词（ids 中的未学词也会被过滤掉）。
  final bool reviewOnly;

  /// 本次额外追加的新词数（「再学 5 个新词」传 5）。
  final int extraNew;

  /// 直接指定本次会话的每日新词额度；为空时按「今日已学 + [extraNew]」推导。
  final int? overrideDailyNew;

  /// practice 语义：会话照常进行但不计入 FSRS 复习进度
  /// （不写 cards，`DayStat.r/c/n` 不变，仅累计时长 t）。
  /// 透传到 [ActiveSession.progressExempt] 落盘，恢复会话时同样生效。
  final bool progressExempt;

  bool get isNone =>
      !reviewOnly && extraNew == 0 && overrideDailyNew == null && !progressExempt;
}

/// 进程内一次性意图槽：`set` 后由 Learn 取走并清空。
class PendingSessionIntent {
  PendingSessionIntent._();

  static SessionIntent? _pending;

  static void set(SessionIntent? intent) => _pending = intent;

  static void clear() => _pending = null;

  static SessionIntent? peek() => _pending;

  /// 取走意图并清空，保证同一次意图只影响一轮会话。
  static SessionIntent? take() {
    final intent = _pending;
    _pending = null;
    return intent;
  }
}

/// 会话级每日新词额度：优先显式覆盖，否则在额外追加时以「今日已学 + extra」重算。
///
/// 该值只用于 `AppSettings.copyWith` 的临时副本，不得回写持久化设置。
int? sessionDailyNew(SessionIntent? intent, {required int todayNew}) {
  if (intent == null) return null;
  if (intent.overrideDailyNew != null) return intent.overrideDailyNew;
  if (intent.extraNew > 0) return todayNew + intent.extraNew;
  return null;
}
