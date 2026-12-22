
package com.primenetvpn.primenet_vpn

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {

    private val updaterChannel = "primenet_vpn/updater"

    override fun configureFlutterEngine(
        flutterEngine: FlutterEngine
    ) {
        super.configureFlutterEngine(flutterEngine)

        PrimeNetProfileStorage(this).register(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            updaterChannel
        ).setMethodCallHandler { call, result ->

            when (call.method) {
                "installApk" -> {
                    val path = call.argument<String>("path")

                    if (path.isNullOrBlank()) {
                        result.error(
                            "INVALID_PATH",
                            "APK file path is missing.",
                            null
                        )
                        return@setMethodCallHandler
                    }

                    try {
                        val apkFile = File(path)

                        if (!apkFile.exists() ||
                            !apkFile.isFile ||
                            apkFile.length() <= 0
                        ) {
                            result.error(
                                "APK_NOT_FOUND",
                                "Downloaded APK could not be found.",
                                null
                            )
                            return@setMethodCallHandler
                        }

                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                            !packageManager.canRequestPackageInstalls()
                        ) {
                            val settingsIntent = Intent(
                                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                Uri.parse("package:$packageName")
                            )

                            startActivity(settingsIntent)
                            result.success("permission_required")
                            return@setMethodCallHandler
                        }

                        val apkUri = FileProvider.getUriForFile(
                            this,
                            "$packageName.fileprovider",
                            apkFile
                        )

                        val installIntent = Intent(
                            Intent.ACTION_VIEW
                        ).apply {
                            setDataAndType(
                                apkUri,
                                "application/vnd.android.package-archive"
                            )
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }

                        startActivity(installIntent)
                        result.success("installer_opened")

                    } catch (e: Exception) {
                        result.error(
                            "INSTALL_ERROR",
                            e.message ?: "Could not open Android installer.",
                            null
                        )
                    }
                }

                else -> result.notImplemented()
            }
        }
    }
}
