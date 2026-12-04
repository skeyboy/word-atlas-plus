package com.skeyboy.wordAtlasMobile

import android.content.Intent
import android.net.Uri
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
