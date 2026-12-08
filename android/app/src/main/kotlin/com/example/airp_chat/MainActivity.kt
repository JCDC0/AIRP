package com.example.airp_chat

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private val updaterChannel = "com.airp/updater"
    private val backgroundChannel = "com.airp/background"
    private val storageChannel = "com.airp/storage"
    private var requestedNotificationPermission = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        MethodChannel(messenger, updaterChannel).setMethodCallHandler { call, result ->
            if (call.method == "installApk") {
                val filePath = call.argument<String>("filePath")
                if (filePath == null) {
                    result.error("INVALID_PATH", "File path is null", null)
                    return@setMethodCallHandler
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                    !packageManager.canRequestPackageInstalls()
                ) {
                    try {
                        val settingsIntent = Intent(
                            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                            Uri.parse("package:$packageName")
                        ).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(settingsIntent)
                        result.success("permission_required")
                    } catch (e: Exception) {
                        result.error("PERMISSION_ERROR", e.message, null)
                    }
                    return@setMethodCallHandler
                }
                try {
                    val file = File(filePath)
                    val uri = FileProvider.getUriForFile(
                        this,
                        "${applicationInfo.packageName}.fileprovider",
                        file
                    )
                    val intent = Intent(Intent.ACTION_VIEW).apply {
                        setDataAndType(uri, "application/vnd.android.package-archive")
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                    startActivity(intent)
                    result.success("launched")
                } catch (e: Exception) {
                    result.error("INSTALL_ERROR", e.message, null)
                }
            } else {
                result.notImplemented()
            }
        }

        MethodChannel(messenger, backgroundChannel).setMethodCallHandler { call, result ->
            when (call.method) {
                "startBackgroundTask" -> {
                    val title = call.argument<String>("title") ?: "AIRP"
                    val text = call.argument<String>("text") ?: "Generating response..."
                    maybeRequestNotificationPermission()
                    try {
                        val intent = Intent(this, AirpGenerationService::class.java).apply {
                            action = AirpGenerationService.ACTION_START
                            putExtra(AirpGenerationService.EXTRA_TITLE, title)
                            putExtra(AirpGenerationService.EXTRA_TEXT, text)
                        }
                        ContextCompat.startForegroundService(this, intent)
                        result.success(true)
                    } catch (_: Exception) {
                        // Android 12+ may refuse foreground service starts if already backgrounded.
                        result.success(false)
                    }
                }
                "stopBackgroundTask" -> {
                    try {
                        val intent = Intent(this, AirpGenerationService::class.java).apply {
                            action = AirpGenerationService.ACTION_STOP
                        }
                        stopService(intent)
                    } catch (_: Exception) {
                    }
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(messenger, storageChannel).setMethodCallHandler { call, result ->
            if (call.method == "getAppStorageInfo") {
                try {
                    val apkBytes = File(applicationInfo.sourceDir).length()
                    val dataDir = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                        dataDir
                    } else {
                        filesDir.parentFile
                    }
                    val dataBytes = directorySize(dataDir)
                    result.success(
                        mapOf(
                            "apkBytes" to apkBytes,
                            "dataBytes" to dataBytes
                        )
                    )
                } catch (e: Exception) {
                    result.error("STORAGE_ERROR", e.message, null)
                }
            } else {
                result.notImplemented()
            }
        }
    }

    private fun maybeRequestNotificationPermission() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        if (requestedNotificationPermission) return
        val granted = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.POST_NOTIFICATIONS
        ) == PackageManager.PERMISSION_GRANTED
        if (!granted) {
            requestedNotificationPermission = true
            ActivityCompat.requestPermissions(
                this,
                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                NOTIFICATION_PERMISSION_REQUEST_CODE
            )
        }
    }

    private fun directorySize(dir: File?): Long {
        if (dir == null || !dir.exists()) return 0L
        if (dir.isFile) return dir.length()
        var total = 0L
        val children = dir.listFiles() ?: return 0L
        for (child in children) {
            total += if (child.isDirectory) directorySize(child) else child.length()
        }
        return total
    }

    companion object {
        private const val NOTIFICATION_PERMISSION_REQUEST_CODE = 4103
    }
}
