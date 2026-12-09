package com.pvkarthikk.galaxy_mutate

import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.security.MessageDigest

class MainActivity : FlutterActivity() {
    private val updaterChannelName = "com.pvkarthikk.galaxy_mutate/updater"
    private val sfxChannelName = "com.pvkarthikk.galaxy_mutate/sfx"
    private val mainHandler = Handler(Looper.getMainLooper())
    private val sfxPlayer = ProceduralSfxPlayer()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            updaterChannelName,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getInstalledVersion" -> result.success(readInstalledVersion())
                "canRequestPackageInstalls" -> result.success(canInstallUnknownPackages())
                "openUnknownSourcesSettings" -> result.success(openUnknownAppSourcesSettings())
                "computeFileSha256" -> {
                    val path = call.argument<String>("path")
                    computeSha256Async(path, result)
                }
                "installApk" -> {
                    val path = call.argument<String>("path")
                    installDownloadedApk(path, result)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            sfxChannelName,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "play" -> {
                    val id = call.argument<String>("id") ?: "uiClick"
                    val pitch = call.argument<Double>("pitch") ?: 1.0
                    val volume = call.argument<Double>("volume") ?: 1.0
                    sfxPlayer.play(id, pitch, volume)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        sfxPlayer.release()
        super.onDestroy()
    }

    private fun readInstalledVersion(): Map<String, Any> {
        val packageInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.getPackageInfo(
                packageName,
                PackageManager.PackageInfoFlags.of(0),
            )
        } else {
            @Suppress("DEPRECATION")
            packageManager.getPackageInfo(packageName, 0)
        }
        val versionCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            packageInfo.longVersionCode
        } else {
            @Suppress("DEPRECATION")
            packageInfo.versionCode.toLong()
        }
        return mapOf(
            "versionName" to (packageInfo.versionName ?: "0.0.0"),
            "versionCode" to versionCode,
        )
    }

    private fun canInstallUnknownPackages(): Boolean {
        return Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
            packageManager.canRequestPackageInstalls()
    }

    private fun openUnknownAppSourcesSettings(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return true
        }
        return try {
            val intent = Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:$packageName"),
            ).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun resolveValidatedUpdateFile(rawPath: String?): File? {
        if (rawPath.isNullOrBlank()) {
            return null
        }
        return try {
            val updatesDir = File(applicationContext.cacheDir, "updates").canonicalFile
            val candidate = File(rawPath).canonicalFile
            val updatesPrefix = updatesDir.canonicalPath + File.separator
            if (!candidate.exists() || !candidate.isFile) {
                null
            } else if (!candidate.canonicalPath.startsWith(updatesPrefix)) {
                null
            } else {
                candidate
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun computeSha256Async(
        rawPath: String?,
        result: MethodChannel.Result,
    ) {
        val file = resolveValidatedUpdateFile(rawPath)
        if (file == null) {
            result.error("INVALID_PATH", "Update file is missing or outside the cache updates directory.", null)
            return
        }
        Thread {
            try {
                val digest = MessageDigest.getInstance("SHA-256")
                val buffer = ByteArray(8192)
                FileInputStream(file).use { input ->
                    while (true) {
                        val read = input.read(buffer)
                        if (read <= 0) break
                        digest.update(buffer, 0, read)
                    }
                }
                val hex = digest.digest().joinToString(separator = "") { b ->
                    "%02x".format(b)
                }
                mainHandler.post { result.success(hex) }
            } catch (e: Exception) {
                mainHandler.post {
                    result.error("HASH_FAILED", e.message ?: "Failed to compute SHA-256 digest.", null)
                }
            }
        }.start()
    }

    private fun installDownloadedApk(
        rawPath: String?,
        result: MethodChannel.Result,
    ) {
        val apkFile = resolveValidatedUpdateFile(rawPath)
        if (apkFile == null || !apkFile.name.endsWith(".apk", ignoreCase = true)) {
            result.error("INVALID_APK", "APK file is missing, invalid, or outside cache updates.", null)
            return
        }
        if (!canInstallUnknownPackages()) {
            result.error(
                "PERMISSION_REQUIRED",
                "Allow installing unknown apps for Aegis Hive in Android settings.",
                null,
            )
            return
        }
        try {
            val uri = FileProvider.getUriForFile(
                this,
                "$packageName.fileprovider",
                apkFile,
            )
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            result.success(true)
        } catch (e: Exception) {
            result.error("INSTALL_FAILED", e.message ?: "Unable to launch package installer.", null)
        }
    }
}
