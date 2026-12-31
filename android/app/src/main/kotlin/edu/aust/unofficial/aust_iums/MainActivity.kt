package edu.aust.unofficial.aust_iums

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.FileProvider
import androidx.core.content.pm.PackageInfoCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest
import java.util.Locale

class MainActivity : FlutterFragmentActivity() {
    companion object {
        private const val UPDATE_CHANNEL = "edu.aust.unofficial.aust_iums/app_updater"
        private const val SECURITY_CHANNEL = "edu.aust.unofficial.aust_iums/security"
        private const val NOTIFICATIONS_CHANNEL = "edu.aust.unofficial.aust_iums/notifications"
        private const val UPDATES_SUBDIR = "apk_updates"
        private const val UPDATE_FILE_MAX_AGE_MS = 24L * 60 * 60 * 1000
    }

    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Repair a missed alarm from the saved timetable before Flutter starts.
        RoutineReceiver.restore(applicationContext)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "amraust/routine")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "sync" -> {
                        try {
                            RoutineReceiver.sync(applicationContext, call.arguments as String?)
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("routine_sync", e.message, null)
                        }
                    }
                    "showPreview" -> {
                        try {
                            result.success(RoutineReceiver.showPreview(applicationContext))
                        } catch (e: Exception) {
                            result.error("routine_preview", e.message, null)
                        }
                    }
                    "consumeTap" -> {
                        val tapped = intent.action == RoutineReceiver.OPEN
                        if (tapped) intent.action = Intent.ACTION_MAIN
                        result.success(tapped)
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "edu.aust.unofficial.aust_iums/notice_links")
            .setMethodCallHandler { call, result ->
                if (call.method != "open") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val uri = Uri.parse(call.arguments as? String ?: "")
                if (uri.scheme != "https" || uri.host.isNullOrBlank() || uri.userInfo != null) {
                    result.success(false)
                    return@setMethodCallHandler
                }
                try {
                    startActivity(Intent(Intent.ACTION_VIEW, uri).addCategory(Intent.CATEGORY_BROWSABLE))
                    result.success(true)
                } catch (_: ActivityNotFoundException) {
                    result.success(false)
                } catch (_: SecurityException) {
                    result.success(false)
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, UPDATE_CHANNEL)
            .setMethodCallHandler(::handleUpdateMethodCall)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SECURITY_CHANNEL)
            .setMethodCallHandler(::handleSecurityMethodCall)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, NOTIFICATIONS_CHANNEL)
            .setMethodCallHandler(::handleNotificationsMethodCall)
    }

    private fun handleNotificationsMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getPermissionStatus" -> {
                val enabled = NotificationManagerCompat.from(this).areNotificationsEnabled()
                val shouldShowRationale = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    ActivityCompat.shouldShowRequestPermissionRationale(
                        this,
                        Manifest.permission.POST_NOTIFICATIONS,
                    )
                } else {
                    false
                }
                result.success(
                    mapOf(
                        "sdkInt" to Build.VERSION.SDK_INT,
                        "enabled" to enabled,
                        "shouldShowRationale" to shouldShowRationale,
                    ),
                )
            }

            "openNotificationSettings" -> {
                result.success(openAppNotificationSettings())
            }

            else -> result.notImplemented()
        }
    }

    private fun openAppNotificationSettings(): Boolean {
        val notificationIntent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
            }
        } else {
            Intent("android.settings.APP_NOTIFICATION_SETTINGS").apply {
                putExtra("app_package", packageName)
                putExtra("app_uid", applicationInfo.uid)
            }
        }
        return try {
            startActivity(notificationIntent)
            true
        } catch (_: ActivityNotFoundException) {
            openAppDetailsSettings()
        } catch (_: SecurityException) {
            openAppDetailsSettings()
        }
    }

    private fun openAppDetailsSettings(): Boolean {
        val detailsIntent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
            data = Uri.fromParts("package", packageName, null)
        }
        return try {
            startActivity(detailsIntent)
            true
        } catch (_: ActivityNotFoundException) {
            false
        } catch (_: SecurityException) {
            false
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
    }

    private fun handleSecurityMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "hasFingerprintHardware" -> {
                val hasFingerprint = Build.VERSION.SDK_INT >= Build.VERSION_CODES.M &&
                    packageManager.hasSystemFeature(PackageManager.FEATURE_FINGERPRINT)
                result.success(hasFingerprint)
            }

            else -> result.notImplemented()
        }
    }

    private fun handleUpdateMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getAppUpdateEnvironment" -> {
                try {
                    val info = getInstalledPackageInfo(includeSigning = false)
                    val updatesDir = getUpdatesDirectory()
                    result.success(
                        mapOf(
                            "versionName" to (info.versionName ?: "1.0.0"),
                            "versionCode" to PackageInfoCompat.getLongVersionCode(info),
                            "supportedAbis" to Build.SUPPORTED_ABIS.toList(),
                            "updatesDir" to updatesDir.absolutePath,
                            "canRequestPackageInstalls" to canInstallUnknownApps(),
                            "sdkInt" to Build.VERSION.SDK_INT,
                        ),
                    )
                } catch (e: Exception) {
                    result.error(
                        "environment_error",
                        e.message ?: "Failed to read app update environment.",
                        null,
                    )
                }
            }

            "canRequestPackageInstalls" -> result.success(canInstallUnknownApps())

            "openUnknownAppSourcesSettings" -> {
                result.success(openInstallPermissionSettings())
            }

            "cleanupOldApks" -> {
                Thread {
                    try {
                        val updatesDir = getUpdatesDirectory()
                        val staleBefore = System.currentTimeMillis() - UPDATE_FILE_MAX_AGE_MS
                        updatesDir.listFiles()?.forEach { file ->
                            val lower = file.name.lowercase(Locale.US)
                            if (file.isFile && file.lastModified() in 1L until staleBefore &&
                                (lower.endsWith(".apk") || lower.endsWith(".part"))
                            ) {
                                file.delete()
                            }
                        }
                        mainHandler.post { result.success(true) }
                    } catch (_: Exception) {
                        mainHandler.post { result.success(false) }
                    }
                }.start()
            }

            "installApk" -> {
                val filePath = call.argument<String>("filePath")
                if (filePath.isNullOrBlank()) {
                    result.error("invalid_apk", "Missing APK file path.", null)
                    return
                }
                verifyAndInstallApk(filePath, result)
            }

            else -> result.notImplemented()
        }
    }

    private fun getUpdatesDirectory(): File {
        val dir = File(cacheDir, UPDATES_SUBDIR)
        if (!dir.exists()) {
            dir.mkdirs()
        }
        return dir
    }

    private fun canInstallUnknownApps(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            packageManager.canRequestPackageInstalls()
        } else {
            true
        }
    }

    private fun openInstallPermissionSettings(): Boolean {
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
        } catch (_: ActivityNotFoundException) {
            try {
                val fallback = Intent(Settings.ACTION_SECURITY_SETTINGS).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(fallback)
                true
            } catch (_: Exception) {
                false
            }
        } catch (_: Exception) {
            false
        }
    }

    private fun verifyAndInstallApk(filePath: String, result: MethodChannel.Result) {
        if (!canInstallUnknownApps()) {
            result.error(
                "permission_required",
                "Install unknown apps permission is required.",
                null,
            )
            return
        }

        Thread {
            try {
                val canonicalUpdatesDir = getUpdatesDirectory().canonicalFile
                val canonicalFile = File(filePath).canonicalFile

                if (
                    canonicalFile.parentFile != canonicalUpdatesDir ||
                    !canonicalFile.name.lowercase(Locale.US).endsWith(".apk") ||
                    !canonicalFile.isFile ||
                    canonicalFile.length() <= 0L
                ) {
                    postError(
                        result,
                        "invalid_apk",
                        "Downloaded update file is missing or invalid.",
                    )
                    return@Thread
                }

                val archiveInfo = getArchivePackageInfo(canonicalFile.absolutePath)
                if (archiveInfo == null) {
                    postError(
                        result,
                        "invalid_apk",
                        "Downloaded file is not a valid Android package.",
                    )
                    return@Thread
                }

                if (archiveInfo.packageName != packageName) {
                    postError(
                        result,
                        "package_mismatch",
                        "Downloaded APK does not belong to amraust.",
                    )
                    return@Thread
                }

                val installedInfo = getInstalledPackageInfo(includeSigning = true)
                val archiveVersionCode = PackageInfoCompat.getLongVersionCode(archiveInfo)
                val currentVersionCode = PackageInfoCompat.getLongVersionCode(installedInfo)
                if (archiveVersionCode < currentVersionCode) {
                    postError(
                        result,
                        "downgrade_not_allowed",
                        "Downloaded APK is older than the installed version.",
                    )
                    return@Thread
                }

                val installedSigners = extractSignerDigests(installedInfo)
                val archiveSigners = extractSignerDigests(archiveInfo)
                if (installedSigners.isEmpty() || archiveSigners.isEmpty()) {
                    postError(
                        result,
                        "signature_verification_failed",
                        "Could not verify the APK signing certificate.",
                    )
                    return@Thread
                }
                if (installedSigners.intersect(archiveSigners).isEmpty()) {
                    postError(
                        result,
                        "signature_mismatch",
                        "This update was signed with a different certificate. Uninstall the current app first to install this release.",
                    )
                    return@Thread
                }

                mainHandler.post {
                    if (isFinishing || isDestroyed) {
                        result.error(
                            "install_cancelled",
                            "App closed before the installer could open.",
                            null,
                        )
                        return@post
                    }
                    try {
                        val authority = "$packageName.update_fileprovider"
                        val apkUri =
                            FileProvider.getUriForFile(this@MainActivity, authority, canonicalFile)
                        val installIntent = Intent(Intent.ACTION_VIEW).apply {
                            setDataAndType(apkUri, "application/vnd.android.package-archive")
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(installIntent)
                        result.success("launched")
                    } catch (_: ActivityNotFoundException) {
                        result.error(
                            "installer_unavailable",
                            "No Android package installer was found on this device.",
                            null,
                        )
                    } catch (e: Exception) {
                        result.error(
                            "install_failed",
                            e.message ?: "Could not launch the Android installer.",
                            null,
                        )
                    }
                }
            } catch (e: Exception) {
                postError(
                    result,
                    "invalid_apk",
                    e.message ?: "Could not verify the downloaded APK.",
                )
            }
        }.start()
    }

    private fun postError(result: MethodChannel.Result, code: String, message: String) {
        mainHandler.post { result.error(code, message, null) }
    }

    private fun getInstalledPackageInfo(includeSigning: Boolean): PackageInfo {
        val flags = if (includeSigning) signingFlags() else 0
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.getPackageInfo(
                packageName,
                PackageManager.PackageInfoFlags.of(flags.toLong()),
            )
        } else {
            @Suppress("DEPRECATION")
            packageManager.getPackageInfo(packageName, flags)
        }
    }

    private fun getArchivePackageInfo(apkPath: String): PackageInfo? {
        val flags = signingFlags()
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.getPackageArchiveInfo(
                apkPath,
                PackageManager.PackageInfoFlags.of(flags.toLong()),
            )
        } else {
            @Suppress("DEPRECATION")
            val info = packageManager.getPackageArchiveInfo(apkPath, flags)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P && info?.signingInfo == null) {
                @Suppress("DEPRECATION")
                packageManager.getPackageArchiveInfo(apkPath, PackageManager.GET_SIGNATURES)
            } else {
                info
            }
        }
    }

    private fun signingFlags(): Int {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            PackageManager.GET_SIGNING_CERTIFICATES
        } else {
            @Suppress("DEPRECATION")
            PackageManager.GET_SIGNATURES
        }
    }

    private fun extractSignerDigests(info: PackageInfo): Set<String> {
        val digests = mutableSetOf<String>()
        val md = MessageDigest.getInstance("SHA-256")
        val rawSignatures = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val signingInfo = info.signingInfo
            val currentSigners = signingInfo?.apkContentsSigners
            if (!currentSigners.isNullOrEmpty()) {
                currentSigners
            } else if (signingInfo != null) {
                signingInfo.signingCertificateHistory
            } else if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
                @Suppress("DEPRECATION")
                info.signatures
            } else {
                null
            }
        } else {
            @Suppress("DEPRECATION")
            info.signatures
        } ?: return emptySet()

        for (sig in rawSignatures) {
            val bytes = md.digest(sig.toByteArray())
            val hex = bytes.joinToString(separator = "") { "%02x".format(Locale.US, it) }
            digests.add(hex)
            md.reset()
        }
        return digests
    }
}
