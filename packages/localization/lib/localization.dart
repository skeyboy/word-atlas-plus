export 'i18n/strings.g.dart';
export 'locale_scope.dart';

/// 返回当前语言对应的显示名（用于设置页）。
String localeDisplayName(String locale) => switch (locale) {
      'zh' => '中文',
      'en' => 'English',
      _ => locale,
    };
