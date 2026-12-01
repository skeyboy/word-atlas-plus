import 'domain/atlas.dart';
import 'domain/progress.dart';

/// 词库数据源端口（网络实现位于 word_atlas_network）。
abstract interface class AtlasSource {
  Future<AtlasInfo> loadIndex();
  Future<List<WordRef>> loadWordRefs();
  Future<List<WordEntry>> loadChunk(int chunkIndex);
  String imageUrl(String id, {bool thumb = false});
  String? audioUrl(String id, String kind, int mediaFlags);
}

/// 学习进度端口（本地实现位于 word_atlas_storage）。
abstract interface class ProgressStore {
  Progress get progress;
  AppSettings get settings;
  Future<void> saveProgress(Progress progress);
  Future<void> saveSettings(AppSettings settings);
  Future<void> clear();
  String exportBackup();
  bool importBackup(String json);
}
