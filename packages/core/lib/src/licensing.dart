/// 内容授权策略（纯 Dart，无 Flutter 依赖）。
///
/// 书房的正文/音频来自线上「本站新译」的演绎作品，属于受版权保护内容。
/// 技术验证阶段可加载，但**分发构建**必须在取得授权后才能开启：
///
/// ```bash
/// flutter build apk --dart-define=CONTENT_LICENSE=granted
/// ```
///
/// 未传 `CONTENT_LICENSE=granted` 的 release/AOT 构建默认关闭远程书籍内容，
/// 书房显示授权说明而不是正文。调试与测试构建不受影响，便于本地验证。
///
/// 授权链与分发矩阵见 `docs/licensing/`。
library;

/// 内容授权状态。
enum ContentLicense {
  /// 仅限内部技术验证，不得对外分发。
  internalOnly,

  /// 已完成授权链（翻译权 / 音频 / 插画），允许分发。
  granted,
}

class ContentPolicy {
  const ContentPolicy._();

  /// 构建期注入的授权状态，默认 internal。
  static const String licenseEnv =
      String.fromEnvironment('CONTENT_LICENSE', defaultValue: 'internal');

  /// AOT / release 构建为 true（`dart.vm.product`）。
  static const bool isProductBuild = bool.fromEnvironment('dart.vm.product');

  /// 是否 Web 编译产物。
  ///
  /// Web 构建没有 `dart.vm.product` 这条 AOT 标记（dart2js/wasm 恒为 false），
  /// 因此单靠 [isProductBuild] 无法拦截「联网即公开可达」的 Web 预览；
  /// 这里用 dart 的 library 常量单独识别，默认按最保守策略处理。
  static const bool isWebBuild = bool.fromEnvironment('dart.library.js_interop') ||
      bool.fromEnvironment('dart.library.html');

  static ContentLicense get license =>
      licenseEnv == 'granted' ? ContentLicense.granted : ContentLicense.internalOnly;

  /// 是否允许加载远程受版权保护内容（书籍正文、音频、插画）。
  ///
  /// - 调试 / profile / 测试（非 Web）：允许，便于内部验证；
  /// - release / AOT 与所有 Web 构建：仅在显式声明已取得授权时允许。
  static bool get remoteCopyrightedEnabled =>
      (!isProductBuild && !isWebBuild) || license == ContentLicense.granted;

  /// 当前构建的分发合规说明，供「我的 / 关于」与书房空态展示。
  static String get distributionNoteZh {
    if (remoteCopyrightedEnabled) {
      return '内容授权：已声明授权（CONTENT_LICENSE=granted），可用于分发。';
    }
    if (isWebBuild) {
      return '内容授权：Web 构建默认不开放书库正文，需显式声明授权后重建。';
    }
    return '内容授权：内部分发构建未取得译本授权，书库内容暂不开放。';
  }
}
