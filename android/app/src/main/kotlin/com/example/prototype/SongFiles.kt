package com.example.prototype

import android.Manifest
import android.app.Activity
import android.app.RecoverableSecurityException
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.provider.MediaStore.Audio.Media
import io.flutter.plugin.common.MethodChannel.Result
import java.util.concurrent.Executor

class SongFiles(private val activity: Activity, private val worker: Executor) {
    companion object {
        const val WRITE = 6041
        const val DELETE = 6042
    }

    private val resolver get() = activity.contentResolver
    private var pending: Pair<Uri, Result>? = null

    private fun audioUri(source: String): Uri? {
        val uri = Uri.parse(source)
        val parts = uri.pathSegments
        return uri.takeIf {
            uri.scheme == "content" && uri.authority == MediaStore.AUTHORITY &&
                parts.size == 4 && parts[1] == "audio" && parts[2] == "media" &&
                parts[3].toLongOrNull() != null && uri.query == null
        }
    }

    fun info(source: String, result: Result) {
        val uri = audioUri(source) ?: return result.error("invalid", null, null)
        worker.execute {
            val fields = arrayOf(Media.TITLE, Media.ARTIST, Media.ALBUM, Media.YEAR,
                Media.DURATION, Media.DISPLAY_NAME, Media.SIZE, Media.MIME_TYPE)
            val values = try {
                resolver.query(uri, fields, null, null, null)?.use { cursor ->
                    if (cursor.moveToFirst()) {
                        fields.indices.associate { fields[it] to cursor.getString(it) }
                    } else null
                }
            } catch (_: Exception) { null }
            activity.runOnUiThread { result.success(values) }
        }
    }

    fun delete(source: String, result: Result) {
        val uri = audioUri(source) ?: return result.error("invalid", null, null)
        if (pending != null) return result.error("busy", null, null)
        pending = uri to result
        try {
            when {
                Build.VERSION.SDK_INT >= 30 -> {
                    val request = MediaStore.createDeleteRequest(resolver, listOf(uri))
                    activity.startIntentSenderForResult(request.intentSender, DELETE, null, 0, 0, 0)
                }
                Build.VERSION.SDK_INT < 29 && activity.checkSelfPermission(
                    Manifest.permission.WRITE_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED ->
                    activity.requestPermissions(arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE), WRITE)
                else -> deleteLegacy(uri, true)
            }
        } catch (_: Exception) { finish(null) }
    }

    fun permissionResult(granted: Boolean) {
        val uri = pending?.first ?: return
        if (granted) deleteLegacy(uri, false) else finish(false)
    }

    fun confirmationResult(approved: Boolean) {
        val uri = pending?.first ?: return
        // Android 11+ performs the deletion. Android 10 grants permission to retry.
        when {
            !approved -> finish(false)
            Build.VERSION.SDK_INT == 29 -> deleteLegacy(uri, false)
            else -> finish(true)
        }
    }

    private fun deleteLegacy(uri: Uri, allowPrompt: Boolean) {
        worker.execute {
            try {
                val count = resolver.delete(uri, null, null)
                activity.runOnUiThread { finish(if (count == 1) true else null) }
            } catch (e: Exception) {
                activity.runOnUiThread {
                    if (allowPrompt && Build.VERSION.SDK_INT == 29 && e is RecoverableSecurityException) {
                        try {
                            activity.startIntentSenderForResult(
                                e.userAction.actionIntent.intentSender, DELETE, null, 0, 0, 0)
                        } catch (_: Exception) { finish(null) }
                    } else finish(null)
                }
            }
        }
    }

    private fun finish(deleted: Boolean?) {
        val (uri, result) = pending ?: return
        pending = null
        if (deleted == true) {
            activity.getSharedPreferences("collection", Activity.MODE_PRIVATE)
                .edit().remove(uri.toString()).apply()
        }
        if (deleted == null) result.error("delete", null, null)
        else result.success(deleted)
    }
}
