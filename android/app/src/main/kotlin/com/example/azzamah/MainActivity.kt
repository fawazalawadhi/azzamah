package com.example.azzamah

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/// قناة "azzamah/camera": تسأل عن إذن الكاميرا وقت التشغيل. صفحة الدعوة
/// داخل التطبيق (WebView) تطلب الكاميرا لفلتر الصورة، وWebView ما يقدر
/// يعطيها الكاميرا إلا إذا التطبيق نفسه أخذ الإذن من المستخدم.
class MainActivity : FlutterActivity() {
    private val cameraRequestCode = 7301
    private var pendingResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "azzamah/camera").setMethodCallHandler { call, result ->
            when (call.method) {
                "status" -> result.success(cameraStatus())
                "request" -> requestCamera(result)
                "settings" -> {
                    // صفحة إعدادات التطبيق (الأذونات) لو المستخدم رفض نهائياً.
                    val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null))
                    intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    startActivity(intent)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun hasCamera(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.M ||
            checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED

    /// granted، أو denied (ينفع نسأل)، أو blocked (رفض نهائي: الإعدادات بس).
    private fun cameraStatus(): String {
        if (hasCamera()) return "granted"
        val prefs = getSharedPreferences("azzamah_perms", MODE_PRIVATE)
        val askedBefore = prefs.getBoolean("camera_asked", false)
        return if (askedBefore && !shouldShowRequestPermissionRationale(Manifest.permission.CAMERA)) "blocked" else "denied"
    }

    private fun requestCamera(result: MethodChannel.Result) {
        if (hasCamera()) {
            result.success("granted")
            return
        }
        if (pendingResult != null) {
            result.success(cameraStatus())
            return
        }
        pendingResult = result
        getSharedPreferences("azzamah_perms", MODE_PRIVATE).edit().putBoolean("camera_asked", true).apply()
        requestPermissions(arrayOf(Manifest.permission.CAMERA), cameraRequestCode)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != cameraRequestCode) return
        val result = pendingResult ?: return
        pendingResult = null
        result.success(if (hasCamera()) "granted" else cameraStatus())
    }
}
