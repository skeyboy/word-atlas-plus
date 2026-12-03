import 'package:flutter/material.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

/// 设置页统一行组件：所有 section 共用，避免各处 ListTile 样式漂移。

/// 基础设置行：图标 + 标题 + 可选副文案。
class SettingTile extends StatelessWidget {
  const SettingTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.destructive = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// 危险操作（清除进度）：图标与标题用 danger 色。
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive ? AppPalette.of(context).danger : null;
    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(title, style: TextStyle(color: color)),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: trailing,
      onTap: onTap,
    );
  }
}

/// 开关设置行。
class SwitchTile extends StatelessWidget {
  const SwitchTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      secondary: Icon(icon),
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
      value: value,
      onChanged: onChanged,
    );
  }
}

/// 单选分段行：ChoiceChip Wrap 布局，窄屏自动换行不溢出。
/// [options] 为 (取值, 标签) 记录列表。
class ChoiceRow extends StatelessWidget {
  const ChoiceRow({
    super.key,
    required this.icon,
    required this.title,
    this.hint,
    required this.options,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String? hint;
  final List<(String, String)> options;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      isThreeLine: hint != null,
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hint != null)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 4),
              child: Text(hint!, style: Theme.of(context).textTheme.bodySmall),
            ),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final (v, label) in options)
                ChoiceChip(
                  label: Text(label),
                  selected: value == v,
                  onSelected: (_) => onChanged(v),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
