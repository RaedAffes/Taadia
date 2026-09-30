package com.example.ta3dia

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.pm.PackageManager
import android.content.pm.Signature
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.security.MessageDigest

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                "quran_download",
                "Quran Download",
                NotificationManager.IMPORTANCE_MIN
            ).apply {
                description = "Downloading Quran pages"
                setShowBadge(false)
                enableVibration(false)
                enableLights(false)
            }
            val manager = getSystemService(NotificationManager::class.java)
            manager.createNotificationChannel(channel)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method != "buildInfo") {
                    result.notImplemented()
                } else {
                    try {
                        result.success(buildInfo())
                    } catch (e: Exception) {
                        result.error("build_info_failed", e.message, null)
                    }
                }
            }
    }

    /// Identity of the *installed* build. Google Play re-signs an uploaded
    /// bundle with the Play App Signing key, so the certificate the app signs
    /// in with differs from the upload keystore. Surfacing it in the sign-in
    /// failure report is what tells an unregistered Play certificate apart from
    /// every other cause of DEVELOPER_ERROR.
    private fun buildInfo(): Map<String, Any?> {
        val pm = packageManager
        val pkg = packageName

        val versionName: String?
        val versionCode: Long
        val signatures: Array<Signature>?
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val info = pm.getPackageInfo(pkg, PackageManager.GET_SIGNING_CERTIFICATES)
            versionName = info.versionName
            versionCode = info.longVersionCode
            signatures = info.signingInfo?.apkContentsSigners
        } else {
            @Suppress("DEPRECATION")
            val info = pm.getPackageInfo(pkg, PackageManager.GET_SIGNATURES)
            versionName = info.versionName
            versionCode = info.versionCode.toLong()
            @Suppress("DEPRECATION")
            signatures = info.signatures
        }

        val cert = signatures?.firstOrNull()?.toByteArray()
        val installer = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            pm.getInstallSourceInfo(pkg).installingPackageName
        } else {
            @Suppress("DEPRECATION")
            pm.getInstallerPackageName(pkg)
        }

        return mapOf(
            "packageName" to pkg,
            "versionName" to versionName,
            "versionCode" to versionCode,
            "installer" to installer,
            "signerSha1" to cert?.let { digest("SHA-1", it) },
            "signerSha256" to cert?.let { digest("SHA-256", it) }
        )
    }

    private fun digest(algorithm: String, bytes: ByteArray): String =
        MessageDigest.getInstance(algorithm)
            .digest(bytes)
            .joinToString(":") { String.format("%02X", it) }

    companion object {
        private const val CHANNEL = "ta3dia/build_info"
    }
}
