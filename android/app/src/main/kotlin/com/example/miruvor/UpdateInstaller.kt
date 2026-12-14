package com.example.miruvor

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import androidx.core.content.pm.PackageInfoCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.concurrent.thread

class UpdateFileProvider : FileProvider()

class UpdateInstaller(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val manager = activity.packageManager
    private val id = activity.packageName
    private val directory = File(activity.cacheDir, "updates")

    @Suppress("DEPRECATION")
    private val signatureFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
        PackageManager.GET_SIGNING_CERTIFICATES
    } else {
        PackageManager.GET_SIGNATURES
    }

    @Suppress("DEPRECATION")
    private val installed = manager.getPackageInfo(id, signatureFlags)
    private val installedCode = PackageInfoCompat.getLongVersionCode(installed)

    init {
        File(directory, "$installedCode.apk").delete()
    }

    @Suppress("DEPRECATION")
    private fun signer(info: PackageInfo) = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
        info.signingInfo?.apkContentsSigners?.singleOrNull()
    } else {
        info.signatures?.singleOrNull()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "installed" -> result.success(mapOf(
                "name" to installed.versionName,
                "code" to installedCode,
                "directory" to directory.path
            ))
            "install" -> {
                val code = call.argument<Int>("code")
                val name = call.argument<String>("name")
                if (code == null || name == null || code <= installedCode) {
                    result.error("invalid", null, null)
                    return
                }
                val apk = File(directory, "$code.apk")
                // Reading and verifying a large APK must not block the UI thread.
                thread(name = "verify-update") {
                    val valid = runCatching { matches(apk, code, name) }.getOrDefault(false)
                    activity.runOnUiThread {
                        if (!valid) {
                            apk.delete()
                            result.error("invalid", null, null)
                        } else if (activity.isFinishing || activity.isDestroyed) {
                            result.error("unavailable", null, null)
                        } else {
                            launchInstaller(apk, result)
                        }
                    }
                }
            }
            else -> result.notImplemented()
        }
    }

    @Suppress("DEPRECATION")
    private fun matches(apk: File, code: Int, name: String): Boolean {
        val candidate = manager.getPackageArchiveInfo(apk.path, signatureFlags) ?: return false
        val expectedSigner = signer(installed) ?: return false
        return candidate.packageName == id && candidate.versionName == name &&
            PackageInfoCompat.getLongVersionCode(candidate) == code.toLong() &&
            signer(candidate) == expectedSigner
    }

    private fun launchInstaller(apk: File, result: MethodChannel.Result) {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                !manager.canRequestPackageInstalls()) {
                activity.startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                    Uri.parse("package:$id")))
                result.success(false)
                return
            }
            val uri = FileProvider.getUriForFile(activity, "$id.updates", apk)
            activity.startActivity(Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            })
            result.success(true)
        } catch (_: RuntimeException) {
            result.error("unavailable", null, null)
        }
    }
}
