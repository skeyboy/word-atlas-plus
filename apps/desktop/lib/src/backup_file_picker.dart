import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:word_atlas_feature_me/feature_me.dart';

/// 桌面端备份文件选择器：用系统原生对话框导入/落盘 JSON。
///
/// 保持 [BackupFilePicker] 的既有契约：取消选择返回 `null` / 不抛异常，
/// 由调用方（feature_me 设置页）决定是否提示成功与失败。
class DesktopFilePicker implements BackupFilePicker {
  const DesktopFilePicker();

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
    // file_picker 11 的 saveFile 负责把 bytes 写入用户选定的路径；
    // 取消时返回 null，调用方据此避免误报「已保存」。
    final path = await FilePicker.saveFile(
      fileName: name,
      bytes: Uint8List.fromList(utf8.encode(content)),
      mimeType: 'application/json',
    );
    return path != null;
  }
}
