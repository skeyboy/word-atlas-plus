import 'dart:convert';

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'practice_sets.dart';

part 'practice_prefs.freezed.dart';
part 'practice_prefs.g.dart';

/// 线上 `word-atlas.dictation.v1` 的等价偏好（§1.3）。
@freezed
abstract class DictationPrefs with _$DictationPrefs {
  const factory DictationPrefs({
    @Default(DictationSet.daily) DictationSet set,
    @Default(true) bool blind,
    @Default(false) bool slow,
  }) = _DictationPrefs;

  factory DictationPrefs.fromJson(Map<String, dynamic> json) =>
      _$DictationPrefsFromJson(json);
}

const String kDictationPrefsKey = 'word-atlas.dictation.v1';

/// 听写偏好持久化：复线上 localStorage 键；持久化失败时退化为内存态。
@riverpod
class DictationPrefsController extends _$DictationPrefsController {
  @override
  Future<DictationPrefs> build() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(kDictationPrefsKey);
      if (raw != null) {
        return DictationPrefs.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      }
    } catch (_) {
      // 测试环境或未初始化插件：使用默认值。
    }
    return const DictationPrefs();
  }

  /// 更新单个偏好并落盘。
  Future<void> setPrefs({
    DictationSet? set,
    bool? blind,
    bool? slow,
  }) async {
    final current = state.value ?? const DictationPrefs();
    final next = DictationPrefs(
      set: set ?? current.set,
      blind: blind ?? current.blind,
      slow: slow ?? current.slow,
    );
    state = AsyncData(next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(kDictationPrefsKey, jsonEncode(next.toJson()));
    } catch (_) {
      // 持久化失败不影响本次会话。
    }
  }
}
