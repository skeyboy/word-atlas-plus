import 'package:flutter/widgets.dart';

/// 输入框（[EditableText]）持有焦点时，页面级快捷键不应响应。
///
/// 键盘事件会从 primaryFocus 沿祖先链冒泡，因此页面级 Focus 的 onKeyEvent
/// 会收到输入框里的按键（如 ESC / Space）。这里统一判断「用户是否正在
/// 输入」：primaryFocus 落在 [EditableText] 或其后代上即为输入中。
///
/// 桌面 shell 与 feature_practice / feature_learn 页面共用此判断，
/// 避免 ESC 关页、Space 播放等快捷键打断拼写或听写输入。
bool isEditableTextFocused() {
  final focused = FocusManager.instance.primaryFocus?.context;
  return focused != null &&
      (focused.widget is EditableText ||
          focused.findAncestorWidgetOfExactType<EditableText>() != null);
}
