import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:word_atlas_feature_me/feature_me.dart';

/// 移动端备份文件选择器：系统文件选择器导入 + 应用文档目录落盘后分享。
///
/// 保持 [BackupFilePicker] 的既有契约：取消选择返回 `null`，落盘成功即视为
/// 保存成功；分享面板不可用时不把已落盘的文件误报为失败。
class MobileFilePicker implements BackupFilePicker {
  const MobileFilePicker();

  @override
  Future<String?> pickJson() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const <String>['json'],
    );
    if (files.isEmpty) return null;
    return utf8.decode(await files.first.readAsBytes());
  }

  @override
  Future<bool> saveJson(String content, String name) async {
    final documents = await getApplicationDocumentsDirectory();
    final dir = Directory('${documents.path}${Platform.pathSeparator}backups');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final file = File('${dir.path}${Platform.pathSeparator}$name');
    await file.writeAsString(content);

    try {
      await SharePlus.instance.share(
        ShareParams(files: <XFile>[XFile(file.path)], subject: name),
      );
    } on Object catch (e) {
      // 文件已落盘，分享失败只记录，不影响「备份已保存」的既有语义。
      debugPrint('Backup share failed: $e');
    }
    return true;
  }
}
