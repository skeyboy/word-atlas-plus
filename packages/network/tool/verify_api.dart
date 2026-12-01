import 'dart:convert';
import 'dart:io';

import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_network/network.dart';

/// 用本地词库快照验证 DTO 解析，避免依赖网络：
/// dart run tool/verify_api.dart [atlas目录]
void main(List<String> args) {
  final base = args.isEmpty ? '../../reference/word-atlas/public/atlas' : args.first;
  final index = AtlasIndexDto.fromJson(
    jsonDecode(File('$base/index.json').readAsStringSync()) as Map<String, dynamic>,
  );
  print('index: ${index.words.length} words / ${index.topics.length} topics / chunk=${index.chunk}');
  final entries = (jsonDecode(File('$base/entries/0.json').readAsStringSync()) as List<dynamic>)
      .map((e) => WordEntry.fromJson(e as Map<String, dynamic>))
      .toList();
  print('chunk0: ${entries.length} entries, first=${entries.first.w}, senses=${entries.first.senses.length}');
}
