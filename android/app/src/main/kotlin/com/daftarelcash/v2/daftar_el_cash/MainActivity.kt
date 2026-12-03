package com.daftarelcash.v2.daftar_el_cash

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.OpenableColumns
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {

    companion object {
        private const val CHANNEL = "daftar_el_cash/backup"
        private const val REQ_SAVE_FILE = 9001
        private const val REQ_PICK_FILE = 9002
        private const val MAX_IMPORT_BYTES = 25L * 1024L * 1024L // 25 MB safety cap
    }

    private var pendingSaveResult: MethodChannel.Result? = null
    private var pendingSaveContent: String? = null
    private var pendingPickResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        cleanupStaleTempDatabases()
    }

    private fun cleanupStaleTempDatabases() {
        cacheDir.listFiles()?.forEach { file ->
            if (file.name.startsWith("import_legacy_")) {
                file.delete()
            }
        }
    }

    private fun isExtractorAccessibilityEnabled(): Boolean {
        val enabledServices = Settings.Secure.getString(
            contentResolver,
            Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES
        ) ?: return false
        val fullComponent = "$packageName/${LegacyExtractorService::class.java.name}"
        val shortComponent = "$packageName/.LegacyExtractorService"
        return enabledServices.contains(fullComponent, ignoreCase = true) ||
            enabledServices.contains(shortComponent, ignoreCase = true)
    }

    private fun findOldAppLaunchIntent(): Intent? {
        packageManager.getLaunchIntentForPackage(LegacyExtractorService.LEGACY_PACKAGE)?.let {
            return it
        }
        val mainIntent = Intent(Intent.ACTION_MAIN, null).addCategory(Intent.CATEGORY_LAUNCHER)
        val activities = packageManager.queryIntentActivities(mainIntent, 0)
        for (info in activities) {
            val pkg = info.activityInfo?.packageName ?: continue
            if (pkg == packageName) continue
            if (pkg == LegacyExtractorService.LEGACY_PACKAGE || pkg.contains("daftar_el_cash")) {
                return packageManager.getLaunchIntentForPackage(pkg)
            }
        }
        return null
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isExtractorEnabled" -> {
                        result.success(isExtractorAccessibilityEnabled())
                    }
                    "openAccessibilitySettings" -> {
                        val intent = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(true)
                    }
                    "openAppInfoSettings" -> {
                        val intent = Intent(
                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.fromParts("package", packageName, null)
                        ).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(true)
                    }
                    "launchOldAppAutoExtract" -> {
                        val days = call.argument<Int>("days") ?: 6
                        val launch = findOldAppLaunchIntent()
                        if (launch == null) {
                            result.success("NOT_FOUND")
                        } else {
                            LegacyExtractorService.startAutoSession(applicationContext, days)
                            launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(launch)
                            result.success("STARTED")
                        }
                    }
                    "readExtractedFrames" -> {
                        result.success(LegacyExtractorService.readStoredFrames(applicationContext))
                    }
                    "clearExtractedFrames" -> {
                        LegacyExtractorService.clearStoredFrames(applicationContext)
                        result.success(true)
                    }
                    "saveBackupFile" -> {
                        if (pendingSaveResult != null) {
                            result.error("BUSY", "عملية حفظ أخرى قيد التنفيذ", null)
                            return@setMethodCallHandler
                        }
                        val fileName = call.argument<String>("fileName") ?: "daftar_el_cash_backup.json"
                        val content = call.argument<String>("content") ?: "{}"
                        pendingSaveResult = result
                        pendingSaveContent = content
                        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "application/json"
                            putExtra(Intent.EXTRA_TITLE, fileName)
                        }
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, REQ_SAVE_FILE)
                    }
                    "pickBackupFile" -> {
                        if (pendingPickResult != null) {
                            result.error("BUSY", "عملية اختيار ملف أخرى قيد التنفيذ", null)
                            return@setMethodCallHandler
                        }
                        pendingPickResult = result
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "*/*"
                        }
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, REQ_PICK_FILE)
                    }
                    "deleteTempFile" -> {
                        val path = call.argument<String>("path")
                        if (!path.isNullOrBlank()) {
                            val file = File(path)
                            if (file.canonicalPath.startsWith(cacheDir.canonicalPath)) {
                                file.delete()
                            }
                        }
                        result.success(true)
                    }
                    "shareText" -> {
                        val text = call.argument<String>("text") ?: ""
                        val title = call.argument<String>("title") ?: "مشاركة"
                        val send = Intent(Intent.ACTION_SEND).apply {
                            type = "text/plain"
                            putExtra(Intent.EXTRA_TEXT, text)
                        }
                        startActivity(Intent.createChooser(send, title))
                        result.success(true)
                    }
                    "setSecureScreen" -> {
                        val secure = call.argument<Boolean>("secure") ?: false
                        if (secure) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        }
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)

        if (requestCode == REQ_SAVE_FILE) {
            val callback = pendingSaveResult ?: return
            val content = pendingSaveContent ?: "{}"
            pendingSaveResult = null
            pendingSaveContent = null

            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                callback.success(false)
                return
            }
            try {
                contentResolver.openOutputStream(data.data!!)?.use { out ->
                    out.write(content.toByteArray(Charsets.UTF_8))
                    out.flush()
                }
                callback.success(true)
            } catch (_: Exception) {
                callback.success("WRITE_ERR")
            }
        } else if (requestCode == REQ_PICK_FILE) {
            val callback = pendingPickResult ?: return
            pendingPickResult = null

            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                callback.success(null)
                return
            }
            val uri = data.data!!
            try {
                val declaredSize = queryUriSize(uri)
                if (declaredSize > MAX_IMPORT_BYTES) {
                    callback.success("FILE_TOO_LARGE")
                    return
                }

                // Read header first to detect SQLite binary vs JSON text without loading huge files into RAM
                contentResolver.openInputStream(uri)?.use { input ->
                    val header = ByteArray(16)
                    val headerRead = input.read(header)
                    val isSqlite = headerRead >= 15 &&
                        String(header, 0, 15, Charsets.US_ASCII) == "SQLite format 3"

                    if (isSqlite) {
                        val tmp = File(cacheDir, "import_legacy_${System.currentTimeMillis()}.db")
                        try {
                            FileOutputStream(tmp).use { fileOut ->
                                fileOut.write(header, 0, headerRead)
                                val buffer = ByteArray(16 * 1024)
                                var total = headerRead.toLong()
                                while (true) {
                                    val n = input.read(buffer)
                                    if (n <= 0) break
                                    total += n
                                    if (total > MAX_IMPORT_BYTES) {
                                        throw IllegalArgumentException("File exceeds 25MB limit")
                                    }
                                    fileOut.write(buffer, 0, n)
                                }
                            }
                            callback.success("__SQLITE_FILE__:${tmp.absolutePath}")
                        } catch (e: Exception) {
                            tmp.delete()
                            throw e
                        }
                    } else {
                        val baos = ByteArrayOutputStream()
                        if (headerRead > 0) baos.write(header, 0, headerRead)
                        val buffer = ByteArray(16 * 1024)
                        var total = headerRead.coerceAtLeast(0).toLong()
                        while (true) {
                            val n = input.read(buffer)
                            if (n <= 0) break
                            total += n
                            if (total > MAX_IMPORT_BYTES) {
                                callback.success("FILE_TOO_LARGE")
                                return
                            }
                            baos.write(buffer, 0, n)
                        }
                        callback.success(baos.toByteArray().toString(Charsets.UTF_8))
                    }
                } ?: callback.success("READ_ERR")
            } catch (_: Exception) {
                callback.success("READ_ERR")
            }
        }
    }

    private fun queryUriSize(uri: Uri): Long {
        return try {
            contentResolver.query(uri, arrayOf(OpenableColumns.SIZE), null, null, null)?.use { c ->
                if (c.moveToFirst() && !c.isNull(0)) c.getLong(0) else -1L
            } ?: -1L
        } catch (_: Exception) {
            -1L
        }
    }
}
