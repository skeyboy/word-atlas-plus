import 'package:injectable/injectable.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:word_atlas_core/core.dart';

/// 基于 shared_preferences 的本地私有词库存储（原始 JSON）。
/// 首次使用时惰性获取 [SharedPreferences]，与 LocalProgressStore 一致。
@LazySingleton(as: WordbookStore)
class LocalWordbookStore implements WordbookStore {
  LocalWordbookStore();

  static const String _key = 'word-atlas:wordbook:private';

  SharedPreferences? _prefs;

  Future<SharedPreferences> _instance() async =>
      _prefs ??= await SharedPreferences.getInstance();

  @override
  Future<String?> read() async => (await _instance()).getString(_key);

  @override
  Future<void> write(String json) async {
    final prefs = await _instance();
    await prefs.setString(_key, json);
  }

  @override
  Future<void> clear() async {
    final prefs = await _instance();
    await prefs.remove(_key);
  }
}
