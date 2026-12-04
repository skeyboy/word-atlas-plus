package com.skeyboy.wordAtlasMobile

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : AudioServiceActivity() {
  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    MethodChannel(
      flutterEngine.dartExecutor.binaryMessenger,
      "word_atlas/update"
    ).setMethodCallHandler { call, result ->
      when (call.method) {
        // REQUEST_INSTALL_PACKAGES 是特殊权限：不弹运行时对话框，
        // 只能查询状态并跳转本应用的「安装未知应用」系统设置页。
        "canRequestInstall" -> {
          result.success(
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
              packageManager.canRequestPackageInstalls()
            } else {
              // API 24/25 的「未知来源」是全局开关，允许直接尝试安装。
              true
            }
          )
        }
        "openInstallPermissionSettings" -> {
          try {
            val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
              Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:$packageName")
              )
            } else {
              Intent(Settings.ACTION_SECURITY_SETTINGS)
            }
            startActivity(intent)
            result.success(null)
          } catch (e: Exception) {
            result.error("SETTINGS_FAILED", e.message, null)
          }
        }
        "installApk" -> {
          val path = call.arguments as? String
          if (path.isNullOrBlank()) {
            result.error("INVALID_PATH", "APK path is empty", null)
            return@setMethodCallHandler
          }
          try {
            val apk = File(path)
            val uri: Uri = FileProvider.getUriForFile(
              this,
              "$packageName.fileprovider",
              apk
            )
            val intent = Intent(Intent.ACTION_VIEW).apply {
              setDataAndType(uri, "application/vnd.android.package-archive")
              addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
              addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            result.success(null)
          } catch (e: Exception) {
            result.error("INSTALL_FAILED", e.message, null)
          }
        }
        else -> result.notImplemented()
      }
    }
  }
}
