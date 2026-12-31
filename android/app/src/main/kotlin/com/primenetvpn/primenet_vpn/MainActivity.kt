
package com.primenetvpn.primenet_vpn

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.BufferedInputStream
import java.io.BufferedOutputStream
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.RandomAccessFile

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

                "applyPatch" -> {
                    val patchPath = call.argument<String>("patchPath")
                    val outputPath = call.argument<String>("outputPath")

                    if (patchPath.isNullOrBlank() ||
                        outputPath.isNullOrBlank()
                    ) {
                        result.error(
                            "INVALID_PATH",
                            "Patch or output path is missing.",
                            null
                        )
                        return@setMethodCallHandler
                    }

                    try {
                        val patchFile = File(patchPath)
                        val outputFile = File(outputPath)

                        if (!patchFile.exists() ||
                            !patchFile.isFile ||
                            patchFile.length() <= 0
                        ) {
                            result.error(
                                "PATCH_NOT_FOUND",
                                "Update patch could not be found.",
                                null
                            )
                            return@setMethodCallHandler
                        }

                        val baseApk = File(
                            applicationInfo.sourceDir
                        )

                        if (!baseApk.exists() ||
                            !baseApk.isFile ||
                            baseApk.length() <= 0
                        ) {
                            result.error(
                                "BASE_APK_NOT_FOUND",
                                "Installed APK could not be found.",
                                null
                            )
                            return@setMethodCallHandler
                        }

                        outputFile.parentFile?.mkdirs()

                        reconstructApk(
                            baseApk,
                            patchFile,
                            outputFile
                        )

                        result.success(outputFile.absolutePath)

                    } catch (e: Exception) {
                        result.error(
                            "PATCH_ERROR",
                            e.message ?: "Could not reconstruct update APK.",
                            null
                        )
                    }
                }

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

    /*
     * Patch format:
     *
     * 4 bytes: PNP1
     * 8 bytes: target APK size
     *
     * Commands:
     * 0 = COPY
     *     8 bytes: source offset
     *     4 bytes: byte length
     *
     * 1 = DATA
     *     4 bytes: byte length
     *     followed by literal bytes
     *
     * 255 = END
     *
     * All numbers use big-endian byte order.
     */

    private fun reconstructApk(
        baseApk: File,
        patchFile: File,
        outputFile: File
    ) {
        val temporaryFile = File(
            outputFile.parentFile,
            outputFile.name + ".part"
        )

        if (temporaryFile.exists()) {
            temporaryFile.delete()
        }

        RandomAccessFile(baseApk, "r").use { base ->
            BufferedInputStream(
                FileInputStream(patchFile)
            ).use { patch ->

                BufferedOutputStream(
                    FileOutputStream(temporaryFile)
                ).use { output ->

                    val magic = ByteArray(4)

                    if (patch.read(magic) != 4 ||
                        String(magic, Charsets.US_ASCII) != "PNP1"
                    ) {
                        throw IllegalArgumentException(
                            "Unsupported or invalid patch format."
                        )
                    }

                    val targetSize = readLongBigEndian(patch)

                    if (targetSize <= 0 ||
                        targetSize > 512L * 1024L * 1024L
                    ) {
                        throw IllegalArgumentException(
                            "Invalid target APK size."
                        )
                    }

                    var written = 0L
                    val buffer = ByteArray(64 * 1024)

                    while (true) {
                        val command = patch.read()

                        if (command == -1) {
                            throw IllegalArgumentException(
                                "Patch ended unexpectedly."
                            )
                        }

                        if (command == 255) {
                            break
                        }

                        when (command) {

                            0 -> {
                                val offset = readLongBigEndian(patch)
                                val length = readIntBigEndian(patch)

                                if (offset < 0 ||
                                    length <= 0 ||
                                    offset > base.length() ||
                                    length.toLong() > base.length() - offset
                                ) {
                                    throw IllegalArgumentException(
                                        "Invalid COPY instruction."
                                    )
                                }

                                if (written + length > targetSize) {
                                    throw IllegalArgumentException(
                                        "Patch exceeds target APK size."
                                    )
                                }

                                base.seek(offset)

                                var remaining = length

                                while (remaining > 0) {
                                    val count = minOf(
                                        buffer.size,
                                        remaining
                                    )

                                    val read = base.read(
                                        buffer,
                                        0,
                                        count
                                    )

                                    if (read <= 0) {
                                        throw IllegalArgumentException(
                                            "Could not read base APK."
                                        )
                                    }

                                    output.write(buffer, 0, read)

                                    remaining -= read
                                    written += read
                                }
                            }

                            1 -> {
                                val length = readIntBigEndian(patch)

                                if (length <= 0 ||
                                    written + length > targetSize
                                ) {
                                    throw IllegalArgumentException(
                                        "Invalid DATA instruction."
                                    )
                                }

                                var remaining = length

                                while (remaining > 0) {
                                    val count = minOf(
                                        buffer.size,
                                        remaining
                                    )

                                    val read = patch.read(
                                        buffer,
                                        0,
                                        count
                                    )

                                    if (read <= 0) {
                                        throw IllegalArgumentException(
                                            "Patch data is incomplete."
                                        )
                                    }

                                    output.write(buffer, 0, read)

                                    remaining -= read
                                    written += read
                                }
                            }

                            else -> {
                                throw IllegalArgumentException(
                                    "Unknown patch instruction."
                                )
                            }
                        }
                    }

                    output.flush()

                    if (written != targetSize) {
                        throw IllegalArgumentException(
                            "Reconstructed APK size does not match."
                        )
                    }

                    if (patch.read() != -1) {
                        throw IllegalArgumentException(
                            "Unexpected data after patch end."
                        )
                    }
                }
            }
        }

        if (temporaryFile.length() <= 0 ||
            temporaryFile.length() != outputFileSizeFromPatch(temporaryFile)
        ) {
            temporaryFile.delete()
            throw IllegalArgumentException(
                "Reconstructed APK is invalid."
            )
        }

        if (outputFile.exists() && !outputFile.delete()) {
            temporaryFile.delete()
            throw IllegalStateException(
                "Could not replace previous update APK."
            )
        }

        if (!temporaryFile.renameTo(outputFile)) {
            temporaryFile.delete()
            throw IllegalStateException(
                "Could not save reconstructed APK."
            )
        }
    }

    private fun outputFileSizeFromPatch(file: File): Long {
        return file.length()
    }

    private fun readIntBigEndian(input: BufferedInputStream): Int {
        var value = 0

        repeat(4) {
            val byte = input.read()

            if (byte == -1) {
                throw IllegalArgumentException(
                    "Unexpected end of patch."
                )
            }

            value = (value shl 8) or byte
        }

        return value
    }

    private fun readLongBigEndian(input: BufferedInputStream): Long {
        var value = 0L

        repeat(8) {
            val byte = input.read()

            if (byte == -1) {
                throw IllegalArgumentException(
                    "Unexpected end of patch."
                )
            }

            value = (value shl 8) or byte.toLong()
        }

        return value
    }
}
