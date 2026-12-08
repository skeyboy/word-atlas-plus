package com.skeyboy.wordAtlasMobile

import android.app.DownloadManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.database.Cursor
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.content.FileProvider
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import org.json.JSONObject

class MainActivity : AudioServiceActivity() {
  private companion object {
    const val CHANNEL = "word_atlas/update"
    const val PREFS = "word_atlas_update"
    const val KEY_PENDING_APK = "pending_apk"
    const val KEY_PENDING_AT = "pending_apk_at"
    const val KEY_DOWNLOADS = "active_downloads"

    // 授权返回后的待安装包只保留 30 分钟：更早的包可能已被系统清理，
    // 也不该在很久以后突然弹出安装界面。
    const val PENDING_TTL_MS = 30L * 60L * 1000L
    const val MAX_INSTALL_RETRIES = 2
  }

  private data class PendingInstall(val path: String, val savedAt: Long)

  private data class DownloadRecord(
    val id: Long,
    val url: String,
    val path: String,
    val fileName: String,
    val createdAt: Long,
  )

  private data class DownloadInfo(
    val status: String,
    val progress: Double,
    val path: String,
    val reason: String?,
  )

  private val mainHandler by lazy { Handler(Looper.getMainLooper()) }
  private var installRetry: Runnable? = null

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    MethodChannel(
      flutterEngine.dartExecutor.binaryMessenger,
      CHANNEL
    ).setMethodCallHandler { call, result ->
      try {
        when (call.method) {
          // REQUEST_INSTALL_PACKAGES 是特殊权限：不弹运行时对话框，
          // 只能查询状态并跳本应用的「安装未知应用」系统设置页。
          "canRequestInstall" -> result.success(canRequestInstall())
          "openInstallPermissionSettings" -> {
            try {
              openInstallPermissionSettings()
              result.success(null)
            } catch (e: Exception) {
              result.error(
                "SETTINGS_FAILED",
                e.message ?: "无法打开安装权限设置页",
                errorDetails("openSettings", e)
              )
            }
          }
          "installApk" -> {
            val path = call.arguments as? String
            if (path.isNullOrBlank()) {
              result.error(
                "INSTALL_FAILED",
                "APK path is empty",
                errorDetails("invalidPath", null, mapOf("path" to path))
              )
              return@setMethodCallHandler
            }
            installApk(path, result)
          }
          "startBackgroundDownload" -> {
            val args = call.arguments as? Map<*, *>
            try {
              startBackgroundDownload(args, result)
            } catch (e: Exception) {
              result.error(
                "DOWNLOAD_FAILED",
                e.message ?: "无法开始后台下载",
                errorDetails("startDownload", e)
              )
            }
          }
          "queryBackgroundDownload" -> {
            val args = call.arguments as? Map<*, *>
            try {
              queryBackgroundDownload(args, result)
            } catch (e: Exception) {
              result.error(
                "QUERY_FAILED",
                e.message ?: "查询后台下载失败",
                errorDetails("queryDownload", e)
              )
            }
          }
          "clearBackgroundDownload" -> {
            val args = call.arguments as? Map<*, *>
            try {
              clearBackgroundDownload(args, result)
            } catch (e: Exception) {
              result.error(
                "CLEAR_FAILED",
                e.message ?: "清除后台下载失败",
                errorDetails("clearDownload", e)
              )
            }
          }
          else -> result.notImplemented()
        }
      } catch (e: Exception) {
        // 所有 MethodChannel 调用都不允许把异常抛进 Flutter 引擎。
        result.error(
          "METHOD_FAILED",
          e.message ?: "调用失败",
          errorDetails("handler:${call.method}", e)
        )
      }
    }
  }

  override fun onResume() {
    super.onResume()
    // 从「安装未知应用」设置页返回（或进程被回收后重新进入）时补完安装。
    resumePendingInstall()
  }

  override fun onPause() {
    cancelInstallRetry()
    super.onPause()
  }

  override fun onDestroy() {
    cancelInstallRetry()
    super.onDestroy()
  }

  /**
   * 每次点击更新都覆盖待装记录，避免历史记录卡住新一轮安装。
   * 返回 needsPermission 时记录会保留；启动安装器前原子清空，避免取消安装后反复弹出。
   */
  private fun installApk(path: String, result: MethodChannel.Result) {
    val apk = File(path)
    if (!apk.isFile) {
      cancelInstallRetry()
      clearPending()
      result.error(
        "INSTALL_FAILED",
        "APK file not found",
        errorDetails("fileMissing", null, mapOf("path" to path))
      )
      return
    }

    cancelInstallRetry()
    rememberPending(path)
    // 若安装的就是刚下载完的 APK，后台下载任务记录不再需要；文件必须保留给安装器。
    clearDownloadRecordsForPath(path)

    val granted = try {
      canRequestInstall()
    } catch (e: Exception) {
      clearPending()
      result.error(
        "INSTALL_FAILED",
        e.message ?: "无法检查安装权限",
        errorDetails("checkInstallPermission", e)
      )
      return
    }

    if (!granted) {
      val opened = try {
        openInstallPermissionSettings()
        true
      } catch (e: Exception) {
        false
      }
      if (opened) {
        result.success("needsPermission")
      } else {
        clearPending()
        // 个别 ROM 没有该设置页：退回发布页让用户手动安装。
        result.success("store")
      }
      return
    }

    clearPending()
    val launchError = launchInstaller(path)
    if (launchError == null) {
      result.success("started")
    } else {
      result.error(
        "INSTALL_FAILED",
        launchError.message ?: "无法启动系统安装器",
        errorDetails("launchInstaller", launchError)
      )
    }
  }

  /**
   * 用户从设置页返回后：权限已放开就继续安装，否则保留待装包等下一次返回。
   * [attempt] 只用于「刚回前台、权限状态还没刷新」的短重试，避免无限轮询。
   */
  private fun resumePendingInstall(attempt: Int = 0) {
    try {
      if (isFinishing || isDestroyed) return
      val pending = readPending() ?: return
      val apk = File(pending.path)
      if (!apk.isFile) {
        clearPending()
        return
      }
      if (!canRequestInstall()) {
        if (attempt < MAX_INSTALL_RETRIES) scheduleInstallRetry(attempt + 1)
        return
      }
      // 原子认领：重复 onResume / 短重试同时命中时只有一个能启动安装器。
      if (!claimPending(pending)) return
      cancelInstallRetry()
      launchInstaller(pending.path)
    } catch (e: Exception) {
      // onResume 没有 MethodChannel result 可回传，但要保证不崩进程、不留下卡住的记录。
      clearPending()
    }
  }

  private fun scheduleInstallRetry(nextAttempt: Int) {
    cancelInstallRetry()
    val runnable = Runnable {
      installRetry = null
      try {
        resumePendingInstall(nextAttempt)
      } catch (e: Exception) {
        clearPending()
      }
    }
    try {
      installRetry = runnable
      mainHandler.postDelayed(runnable, 500L * nextAttempt)
    } catch (e: Exception) {
      installRetry = null
      clearPending()
    }
  }

  private fun cancelInstallRetry() {
    try {
      installRetry?.let { mainHandler.removeCallbacks(it) }
    } catch (e: Exception) {
      // 重试回调只是优化体验，清理失败也不能影响主流程。
    }
    installRetry = null
  }

  private fun canRequestInstall(): Boolean =
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      packageManager.canRequestPackageInstalls()
    } else {
      // API 24/25 的「未知来源」是全局开关，允许直接尝试安装。
      true
    }

  private fun openInstallPermissionSettings() {
    val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      Intent(
        Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
        Uri.parse("package:$packageName")
      )
    } else {
      Intent(Settings.ACTION_SECURITY_SETTINGS)
    }
    intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    startActivity(intent)
  }

  /** 通过 FileProvider 生成 content:// URI，避免 Android 7+ 的 FileUriExposedException。 */
  private fun launchInstaller(path: String): Exception? = try {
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
    null
  } catch (e: Exception) {
    e
  }

  @Synchronized
  private fun rememberPending(path: String) {
    prefs().edit()
      .putString(KEY_PENDING_APK, path)
      .putLong(KEY_PENDING_AT, System.currentTimeMillis())
      .apply()
  }

  @Synchronized
  private fun readPending(): PendingInstall? {
    val sharedPrefs = prefs()
    val path = sharedPrefs.getString(KEY_PENDING_APK, null) ?: return null
    val savedAt = sharedPrefs.getLong(KEY_PENDING_AT, 0L)
    val age = System.currentTimeMillis() - savedAt
    // 负 age（时钟回拨）和超 TTL 都视为过期，避免很久以后突然弹安装器。
    if (path.isBlank() || savedAt <= 0L || age < 0L || age > PENDING_TTL_MS) {
      clearPending()
      return null
    }
    return PendingInstall(path, savedAt)
  }

  @Synchronized
  private fun claimPending(pending: PendingInstall): Boolean {
    val sharedPrefs = prefs()
    if (sharedPrefs.getString(KEY_PENDING_APK, null) != pending.path ||
      sharedPrefs.getLong(KEY_PENDING_AT, 0L) != pending.savedAt
    ) {
      return false
    }
    clearPending()
    return true
  }

  @Synchronized
  private fun clearPending() {
    prefs().edit()
      .remove(KEY_PENDING_APK)
      .remove(KEY_PENDING_AT)
      .apply()
  }

  private fun prefs(): SharedPreferences =
    getSharedPreferences(PREFS, Context.MODE_PRIVATE)

  /**
   * DownloadManager 下载到 app 专属外部目录，切后台/进程被杀后仍由系统继续下载。
   * 参数：{ "url": String, "fileName": String }。
   */
  private fun startBackgroundDownload(
    args: Map<*, *>?,
    result: MethodChannel.Result,
  ) {
    val url = args?.get("url") as? String
    if (url.isNullOrBlank()) {
      result.error(
        "INVALID_ARGUMENT",
        "url is required",
        errorDetails("invalidUrl")
      )
      return
    }
    val uri = try {
      Uri.parse(url)
    } catch (e: Exception) {
      result.error("INVALID_ARGUMENT", "invalid url", errorDetails("invalidUrl", e))
      return
    }
    if (uri.scheme != "http" && uri.scheme != "https") {
      result.error(
        "INVALID_ARGUMENT",
        "url must be http(s)",
        errorDetails("invalidUrl")
      )
      return
    }
    val fileName = sanitizeFileName(args?.get("fileName") as? String)

    val records = loadDownloadRecords()
    val staleIds = mutableListOf<Long>()
    var reusable: DownloadRecord? = null
    records.values
      .filter { it.url == url }
      .sortedByDescending { it.createdAt }
      .forEach { record ->
        val info = try {
          queryDownloadInternal(record.id, record)
        } catch (e: Exception) {
          DownloadInfo("missing", 0.0, record.path, e.message)
        }
        // running/pending 的目标文件可能尚未创建，但 DownloadManager 仍持有任务；
        // success 必须确认文件真实存在，否则重新入队。
        val canReuse = when (info.status) {
          "pending", "running" -> true
          "success" -> info.path.isNotBlank() && File(info.path).isFile
          else -> false
        }
        if (reusable == null && canReuse) {
          reusable = record.copy(
            path = if (info.path.isNotBlank()) info.path else record.path,
          )
        } else {
          staleIds.add(record.id)
        }
      }
    staleIds.forEach { records.remove(it) }

    val existing = reusable
    if (existing != null) {
      records[existing.id] = existing
      saveDownloadRecords(records)
      result.success(
        mapOf(
          "id" to existing.id,
          "path" to existing.path,
          "reused" to true,
        )
      )
      return
    }

    val dir = getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS)
      ?: throw IllegalStateException("外部下载目录不可用")
    if (!dir.exists() && !dir.mkdirs()) {
      throw IllegalStateException("无法创建下载目录")
    }
    val target = File(dir, fileName)
    val request = DownloadManager.Request(uri).apply {
      setTitle("应用更新")
      setDescription(fileName)
      setMimeType("application/vnd.android.package-archive")
      // 通知权限被拒只影响通知展示，不影响 enqueue 与后台下载。
      setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
      setAllowedNetworkTypes(
        DownloadManager.Request.NETWORK_WIFI or DownloadManager.Request.NETWORK_MOBILE
      )
      setAllowedOverMetered(true)
      setAllowedOverRoaming(true)
      setDestinationInExternalFilesDir(
        this@MainActivity,
        Environment.DIRECTORY_DOWNLOADS,
        fileName
      )
    }
    val id = downloadManager().enqueue(request)
    val record = DownloadRecord(
      id = id,
      url = url,
      path = target.absolutePath,
      fileName = fileName,
      createdAt = System.currentTimeMillis(),
    )
    records[id] = record
    saveDownloadRecords(records)
    result.success(
      mapOf(
        "id" to id,
        "path" to record.path,
        "reused" to false,
      )
    )
  }

  /** 参数：{ "id": int }；返回 status/progress/path/reason。 */
  private fun queryBackgroundDownload(
    args: Map<*, *>?,
    result: MethodChannel.Result,
  ) {
    val id = (args?.get("id") as? Number)?.toLong()
    if (id == null) {
      result.error(
        "INVALID_ARGUMENT",
        "id is required",
        errorDetails("invalidId")
      )
      return
    }
    val records = loadDownloadRecords()
    val record = records[id]
    val info = queryDownloadInternal(id, record)
    if (info.status == "success" && record != null && info.path != record.path) {
      records[id] = record.copy(path = info.path)
      saveDownloadRecords(records)
    }
    result.success(
      mapOf(
        "status" to info.status,
        "progress" to info.progress,
        "path" to info.path,
        "reason" to info.reason,
      )
    )
  }

  /** 参数：{ "id": int, "deleteFile": bool }。 */
  private fun clearBackgroundDownload(
    args: Map<*, *>?,
    result: MethodChannel.Result,
  ) {
    val id = (args?.get("id") as? Number)?.toLong()
    if (id == null) {
      result.error(
        "INVALID_ARGUMENT",
        "id is required",
        errorDetails("invalidId")
      )
      return
    }
    val deleteFile = args?.get("deleteFile") as? Boolean ?: false
    val records = loadDownloadRecords()
    val record = records.remove(id)
    if (record != null) saveDownloadRecords(records)

    if (deleteFile) {
      val info = try {
        queryDownloadInternal(id, record)
      } catch (e: Exception) {
        null
      }
      try {
        downloadManager().remove(id)
      } catch (e: Exception) {
        // 任务已结束或已被系统清除时忽略。
      }
      listOfNotNull(record?.path, info?.path)
        .map { it.trim() }
        .filter { it.isNotEmpty() }
        .distinct()
        .forEach { path ->
          try {
            File(path).delete()
          } catch (e: Exception) {
            // 文件已被删除或不可访问时忽略。
          }
        }
    }
    result.success(null)
  }

  private fun queryDownloadInternal(id: Long, record: DownloadRecord?): DownloadInfo {
    val fallback = record?.path ?: ""
    val manager = try {
      downloadManager()
    } catch (e: Exception) {
      return DownloadInfo("missing", 0.0, absolutePath(fallback), e.message)
    }
    val cursor = try {
      manager.query(DownloadManager.Query().setFilterById(id))
    } catch (e: Exception) {
      return DownloadInfo("missing", 0.0, absolutePath(fallback), e.message)
    } ?: return DownloadInfo("missing", 0.0, absolutePath(fallback), null)
    cursor.use { c ->
      if (!c.moveToFirst()) {
        return DownloadInfo(
          "missing",
          0.0,
          absolutePath(fallback),
          "下载任务不存在或已被清除"
        )
      }
      val statusIndex = c.getColumnIndex(DownloadManager.COLUMN_STATUS)
      if (statusIndex < 0) {
        return DownloadInfo("missing", 0.0, absolutePath(fallback), "下载状态不可用")
      }
      val statusCode = c.getInt(statusIndex)
      val reasonIndex = c.getColumnIndex(DownloadManager.COLUMN_REASON)
      val reasonCode = if (reasonIndex >= 0 && !c.isNull(reasonIndex)) {
        c.getInt(reasonIndex)
      } else {
        0
      }
      val bytes = c.longOrZero(DownloadManager.COLUMN_BYTES_DOWNLOADED_SO_FAR)
      val total = c.longOrZero(DownloadManager.COLUMN_TOTAL_SIZE_BYTES)
      val path = absolutePath(chooseExistingPath(c.localPath(), fallback))
      val rawProgress = if (total > 0L) {
        bytes.toDouble() / total.toDouble()
      } else {
        0.0
      }
      val progress = rawProgress.coerceIn(0.0, 1.0)
      return when (statusCode) {
        DownloadManager.STATUS_PENDING, DownloadManager.STATUS_PAUSED ->
          DownloadInfo("pending", progress, path, null)
        DownloadManager.STATUS_RUNNING -> DownloadInfo("running", progress, path, null)
        DownloadManager.STATUS_SUCCESSFUL -> {
          if (path.isNotBlank() && File(path).isFile) {
            DownloadInfo("success", 1.0, path, null)
          } else {
            DownloadInfo("missing", 0.0, path, "下载文件已不存在")
          }
        }
        DownloadManager.STATUS_FAILED -> {
          DownloadInfo("failed", progress, path, reasonText(reasonCode))
        }
        else -> DownloadInfo("missing", progress, path, "未知下载状态")
      }
    }
  }

  private fun downloadManager(): DownloadManager =
    getSystemService(Context.DOWNLOAD_SERVICE) as? DownloadManager
      ?: throw IllegalStateException("DownloadManager unavailable")

  private fun Cursor.longOrZero(column: String): Long {
    val index = getColumnIndex(column)
    return if (index >= 0 && !isNull(index)) getLong(index) else 0L
  }

  @Suppress("DEPRECATION")
  private fun Cursor.localPath(): String? {
    val uriIndex = getColumnIndex(DownloadManager.COLUMN_LOCAL_URI)
    if (uriIndex >= 0 && !isNull(uriIndex)) {
      try {
        val parsed = Uri.parse(getString(uriIndex) ?: return null)
        if (parsed.scheme == "file" && !parsed.path.isNullOrBlank()) {
          return parsed.path
        }
      } catch (e: Exception) {
        // 继续尝试旧字段。
      }
    }
    val fileIndex = getColumnIndex(DownloadManager.COLUMN_LOCAL_FILENAME)
    if (fileIndex >= 0 && !isNull(fileIndex)) {
      try {
        return getString(fileIndex)
      } catch (e: Exception) {
        // API 29+ 可能拒绝读取该字段。
      }
    }
    return null
  }

  private fun chooseExistingPath(local: String?, fallback: String?): String {
    val candidates = listOfNotNull(local, fallback)
      .map { it.trim() }
      .filter { it.isNotEmpty() }
    candidates.firstOrNull { File(it).isFile }?.let { return it }
    return candidates.firstOrNull() ?: ""
  }

  private fun absolutePath(path: String): String = try {
    if (path.isBlank()) "" else File(path).absolutePath
  } catch (e: Exception) {
    path
  }

  private fun reasonText(code: Int): String = when {
    code in 400..599 -> "HTTP $code"
    else -> when (code) {
      DownloadManager.ERROR_UNKNOWN -> "未知下载错误"
      DownloadManager.ERROR_FILE_ERROR -> "本地文件写入失败"
      DownloadManager.ERROR_UNHANDLED_HTTP_CODE -> "HTTP 响应无法处理"
      DownloadManager.ERROR_HTTP_DATA_ERROR -> "HTTP 数据传输失败"
      DownloadManager.ERROR_TOO_MANY_REDIRECTS -> "重定向次数过多"
      DownloadManager.ERROR_INSUFFICIENT_SPACE -> "存储空间不足"
      DownloadManager.ERROR_FILE_ALREADY_EXISTS -> "下载文件已存在"
      DownloadManager.ERROR_CANNOT_RESUME -> "下载无法续传"
      DownloadManager.ERROR_DEVICE_NOT_FOUND -> "存储设备不可用"
      else -> "下载失败（错误码 $code）"
    }
  }

  @Synchronized
  private fun loadDownloadRecords(): MutableMap<Long, DownloadRecord> {
    val raw = prefs().getString(KEY_DOWNLOADS, null) ?: return mutableMapOf()
    val records = mutableMapOf<Long, DownloadRecord>()
    try {
      val json = JSONObject(raw)
      val keys = json.keys()
      while (keys.hasNext()) {
        val key = keys.next()
        val id = key.toLongOrNull() ?: continue
        val obj = json.optJSONObject(key) ?: continue
        val url = obj.optString("url", "")
        val path = obj.optString("path", "")
        if (url.isBlank() || path.isBlank()) continue
        records[id] = DownloadRecord(
          id = id,
          url = url,
          path = path,
          fileName = obj.optString("fileName", File(path).name),
          createdAt = obj.optLong("createdAt", 0L),
        )
      }
    } catch (e: Exception) {
      prefs().edit().remove(KEY_DOWNLOADS).apply()
    }
    return records
  }

  @Synchronized
  private fun saveDownloadRecords(records: Map<Long, DownloadRecord>) {
    val json = JSONObject()
    records.forEach { (id, record) ->
      json.put(
        id.toString(),
        JSONObject()
          .put("url", record.url)
          .put("path", record.path)
          .put("fileName", record.fileName)
          .put("createdAt", record.createdAt)
      )
    }
    prefs().edit().putString(KEY_DOWNLOADS, json.toString()).apply()
  }

  private fun clearDownloadRecordsForPath(path: String) {
    try {
      val target = canonicalPath(path)
      val records = loadDownloadRecords()
      val matched = records.filter { (_, record) -> canonicalPath(record.path) == target }
        .keys
        .toList()
      if (matched.isNotEmpty()) {
        matched.forEach { records.remove(it) }
        saveDownloadRecords(records)
      }
    } catch (e: Exception) {
      // 清理活动记录只是避免查询旧 id，失败不影响安装。
    }
  }

  private fun canonicalPath(path: String): String = try {
    File(path).canonicalPath
  } catch (e: Exception) {
    File(path).absolutePath
  }

  private fun sanitizeFileName(raw: String?): String {
    var name = (raw ?: "update.apk").trim()
    name = name.substringAfterLast('/').substringAfterLast('\\').trim()
    if (name.isBlank() || name == "." || name == "..") name = "update.apk"
    name = name.replace(Regex("[^A-Za-z0-9._-]"), "_")
    if (name.length > 120) name = name.take(120)
    if (!name.endsWith(".apk", ignoreCase = true)) {
      name = "${name.take(116)}.apk"
    }
    return name
  }

  private fun errorDetails(
    stage: String,
    error: Exception? = null,
    extra: Map<String, Any?> = emptyMap(),
  ): Map<String, Any?> {
    val details = mutableMapOf<String, Any?>("stage" to stage)
    error?.message?.let { details["message"] = it }
    error?.javaClass?.simpleName?.let { details["type"] = it }
    details.putAll(extra)
    return details
  }
}
