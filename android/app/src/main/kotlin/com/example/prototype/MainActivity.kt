package com.example.prototype

import android.Manifest
import android.content.ContentUris
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.MediaStore.Audio.Media
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val worker = Executors.newSingleThreadExecutor()
    private var pending: MethodChannel.Result? = null
    private val permission = if (Build.VERSION.SDK_INT >= 33)
        Manifest.permission.READ_MEDIA_AUDIO else Manifest.permission.READ_EXTERNAL_STORAGE

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pixie/music")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "settings" -> {
                        startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.parse("package:$packageName")))
                        result.success(null)
                    }
                    "tracks" -> when {
                        checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED ->
                            queryMusic(result)
                        pending != null -> result.error("busy", null, null)
                        call.arguments != true -> result.error("permission", null, null)
                        else -> {
                            pending = result
                            requestPermissions(arrayOf(permission), 42)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int, permissions: Array<out String>, grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != 42) return
        val result = pending ?: return
        pending = null
        if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) {
            queryMusic(result)
        } else {
            result.error("denied", null, null)
        }
    }

    private fun queryMusic(result: MethodChannel.Result) {
        worker.execute {
            try {
                val uri = Media.EXTERNAL_CONTENT_URI
                val columns = arrayOf(Media._ID, Media.TITLE, Media.ARTIST)
                val songs = mutableListOf<Map<String, String>>()
                val cursor = contentResolver.query(uri, columns,
                    "${Media.IS_MUSIC} != 0", null, "${Media.TITLE} COLLATE NOCASE ASC")
                    ?: error("MediaStore unavailable")
                cursor.use {
                    while (songs.size < 50 && it.moveToNext()) {
                        songs.add(mapOf(
                            "uri" to ContentUris.withAppendedId(uri, it.getLong(0)).toString(),
                            "title" to (it.getString(1) ?: "Untitled"),
                            "artist" to (it.getString(2) ?: "Unknown artist")
                        ))
                    }
                }
                runOnUiThread { result.success(songs) }
            } catch (e: Exception) {
                val code = if (e is SecurityException) "denied" else "scan"
                runOnUiThread { result.error(code, null, null) }
            }
        }
    }

    override fun onDestroy() {
        worker.shutdown()
        super.onDestroy()
    }
}
