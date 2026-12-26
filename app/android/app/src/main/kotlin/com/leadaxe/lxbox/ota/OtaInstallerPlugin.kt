package com.leadaxe.lxbox.ota

import android.app.Activity
import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.content.FileProvider
import com.leadaxe.lxbox.MainActivity
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import java.io.File
import java.util.concurrent.Executors

/** Private FileProvider class; the manifest exports no files without a URI grant. */
class OtaApkFileProvider : FileProvider()

/**
 * GitHub APK handoff. No background installer, services or privileged APIs.
 * Nothing is handed to Android until a newer same-package, same-signer APK
 * has passed native inspection and the user explicitly taps Install.
 */
class OtaInstallerPlugin : FlutterPlugin, ActivityAware, MethodChannel.MethodCallHandler,
    PluginRegistry.ActivityResultListener {
    private companion object {
        const val CHANNEL = "com.leadaxe.lxbox/ota"
        const val REQUEST_INSTALL = 7126
        val APK_NAME = Regex("LxBox-v[0-9]+\\.[0-9]+\\.[0-9]+(?:-hotfix[1-9][0-9]*)?-(?:arm64-v8a|armeabi-v7a|x86_64|universal)\\.apk")
        val RELEASE = Regex("[0-9]+\\.[0-9]+\\.[0-9]+(?:-hotfix[1-9][0-9]*)?")
        val STORE_INSTALLERS = setOf("com.android.vending", "org.fdroid.fdroid", "org.fdroid.basic", "com.looker.droidify")
    }

    private lateinit var context: Context
    private var channel: MethodChannel? = null
    private var binding: ActivityPluginBinding? = null
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var pendingInstall: MethodChannel.Result? = null
    private var inspectingInstall = false

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, CHANNEL).also { it.setMethodCallHandler(this) }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
        worker.shutdownNow()
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        this.binding = binding
        binding.addActivityResultListener(this)
    }

    override fun onDetachedFromActivityForConfigChanges() = detachActivity(cancel = false)
    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) =
        onAttachedToActivity(binding)
    override fun onDetachedFromActivity() = detachActivity(cancel = true)

    private fun detachActivity(cancel: Boolean) {
        binding?.removeActivityResultListener(this)
        binding = null
        if (cancel) {
            pendingInstall?.success("canceled")
            pendingInstall = null
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (MainActivity.installerPackageName(context) in STORE_INSTALLERS) {
            result.error("INSTALLER", null, null)
            return
        }
        when (call.method) {
            "supportedAbis" -> result.success(Build.SUPPORTED_ABIS.toList())
            "openInstallPermissionSettings" -> openPermissionSettings(result)
            "validateApk", "installApk" -> {
                val install = call.method == "installApk"
                if (install && (inspectingInstall || pendingInstall != null)) {
                    result.error("INSTALLER", null, null)
                    return
                }
                val expected = call.argument<String>("versionName")
                val path = call.argument<String>("path")
                if (path == null || expected == null || !RELEASE.matches(expected)) {
                    result.error("FILE", null, null)
                    return
                }
                if (install) inspectingInstall = true
                worker.execute {
                    val checked = runCatching { inspect(path, expected) }
                    main.post {
                        if (install) inspectingInstall = false
                        if (channel == null) return@post
                        checked.fold(
                            onSuccess = { file ->
                                if (install) launchInstaller(file, result) else result.success(null)
                            },
                            onFailure = { error -> result.error((error as? Rejected)?.code ?: "FILE", null, null) },
                        )
                    }
                }
            }
            else -> result.notImplemented()
        }
    }

    private class Rejected(val code: String) : Exception()

    @Suppress("DEPRECATION")
    private fun inspect(path: String, expected: String): File {
        val file = File(path).canonicalFile
        val otaRoot = File(context.cacheDir, "ota").canonicalFile
        val staging = file.parentFile ?: throw Rejected("FILE")
        if (!file.isFile || staging.parentFile != otaRoot ||
            !staging.name.startsWith("release-") || !APK_NAME.matches(file.name)
        ) throw Rejected("FILE")

        val pm = context.packageManager
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            PackageManager.GET_SIGNING_CERTIFICATES
        } else {
            PackageManager.GET_SIGNATURES
        }
        val archive = pm.getPackageArchiveInfo(file.path, flags) ?: throw Rejected("FILE")
        val installed = pm.getPackageInfo(context.packageName, flags)
        otaIdentityProblem(installed.identity(), archive.identity(), expected, Build.VERSION.SDK_INT)
            ?.let { throw Rejected(it) }
        return file
    }

    @Suppress("DEPRECATION")
    private fun PackageInfo.identity(): OtaApkIdentity {
        val signatures = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            signingInfo?.apkContentsSigners
        } else {
            this.signatures
        }
        val code = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) longVersionCode else versionCode.toLong()
        return OtaApkIdentity(packageName, versionName, code,
            signatures.orEmpty().map { it.toCharsString() }.toSet(), applicationInfo?.minSdkVersion ?: 0)
    }

    private fun declaredInstallPermission(): Boolean = try {
        @Suppress("DEPRECATION")
        context.packageManager.getPackageInfo(context.packageName, PackageManager.GET_PERMISSIONS)
            .requestedPermissions?.contains(android.Manifest.permission.REQUEST_INSTALL_PACKAGES) == true
    } catch (_: PackageManager.NameNotFoundException) {
        false
    }

    private fun openPermissionSettings(result: MethodChannel.Result) {
        val activity = binding?.activity
        if (activity == null || Build.VERSION.SDK_INT < Build.VERSION_CODES.O || !declaredInstallPermission()) {
            result.error("INSTALLER", null, null)
            return
        }
        try {
            activity.startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.fromParts("package", context.packageName, null)))
            result.success(null)
        } catch (_: Exception) {
            result.error("INSTALLER", null, null)
        }
    }

    @Suppress("DEPRECATION")
    private fun launchInstaller(file: File, result: MethodChannel.Result) {
        val activity = binding?.activity
        if (activity == null || activity.isFinishing || !declaredInstallPermission()) {
            result.error("INSTALLER", null, null)
            return
        }
        try {
            val pm = activity.packageManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !pm.canRequestPackageInstalls()) {
                result.success("permission")
                return
            }
            val uri = FileProvider.getUriForFile(context, "${context.packageName}.ota-files", file)
            val intent = Intent(Intent.ACTION_INSTALL_PACKAGE).apply {
                data = uri
                clipData = ClipData.newRawUri("APK", uri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                putExtra(Intent.EXTRA_RETURN_RESULT, true)
            }
            val installer = pm.queryIntentActivities(intent, PackageManager.MATCH_DEFAULT_ONLY or PackageManager.MATCH_SYSTEM_ONLY)
                .firstOrNull()?.activityInfo
            if (installer == null) {
                result.error("INSTALLER", null, null)
                return
            }
            intent.setClassName(installer.packageName, installer.name)
            pendingInstall = result
            activity.startActivityForResult(intent, REQUEST_INSTALL)
        } catch (_: Exception) {
            if (pendingInstall === result) pendingInstall = null
            result.error("INSTALLER", null, null)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_INSTALL) return false
        val result = pendingInstall ?: return false
        pendingInstall = null
        when (resultCode) {
            Activity.RESULT_OK -> result.success("installed")
            Activity.RESULT_CANCELED -> result.success("canceled")
            else -> result.error("INSTALLER", null, null)
        }
        return true
    }
}
