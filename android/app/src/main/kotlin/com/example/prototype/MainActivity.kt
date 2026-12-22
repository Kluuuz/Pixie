package com.example.prototype

import android.Manifest
import android.content.ContentUris
import android.content.Intent
import android.content.pm.PackageManager
import android.database.ContentObserver
import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore.Audio.Media
import android.provider.Settings
import android.util.Size
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

class MainActivity : AudioServiceActivity() {
    private val worker = Executors.newSingleThreadExecutor()
    private val files by lazy { SongFiles(this, worker) }
    private val covers = Executors.newSingleThreadExecutor()
    private lateinit var channel: MethodChannel
    private val prefs by lazy { getSharedPreferences("library", MODE_PRIVATE) }
    private val collection by lazy { getSharedPreferences("collection", MODE_PRIVATE) }
    private val handler = Handler(Looper.getMainLooper())
    private val refresh = Runnable { channel.invokeMethod("changed", null) }
    private val observer = object : ContentObserver(handler) {
        override fun onChange(selfChange: Boolean, uri: Uri?) {
            // Android reports both individual volume and merged external URIs.
            val parts = uri?.pathSegments
            if (parts != null && parts.size >= 2 && parts[1] !in listOf("audio", "file")) return
            handler.removeCallbacks(refresh)
            handler.postDelayed(refresh, 600)
        }
    }
    private var pending: MethodChannel.Result? = null
    private val permission = if (Build.VERSION.SDK_INT >= 33)
        Manifest.permission.READ_MEDIA_AUDIO else Manifest.permission.READ_EXTERNAL_STORAGE

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pixie/music")
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "songInfo" -> files.info(call.arguments as String, result)
                "deleteSong" -> files.delete(call.arguments as String, result)
                "playlists" -> result.success(prefs.getString("playlists", null))
                "savePlaylists" -> {
                    prefs.edit().putString("playlists", call.arguments as String).apply()
                    result.success(null)
                }
                "collection" -> result.success(collection.all)
                "saveEntry" -> {
                    val uri = call.argument<String>("uri")!!
                    collection.edit().putString(uri, call.argument<String>("entry")).apply()
                    result.success(null)
                }
                "artwork" -> thumbnail(call.arguments as String, result, 160)
                "playerArtwork" -> thumbnail(call.arguments as String, result, 768)
                "filters" -> result.success(prefs.getString("filters", null))
                "saveFilters" -> {
                    prefs.edit().putString("filters", call.arguments as String).apply()
                    result.success(null)
                }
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
        contentResolver.registerContentObserver(Uri.parse("content://media"), true, observer)
    }

    private fun thumbnail(source: String, result: MethodChannel.Result, size: Int) {
        val uri = Uri.parse(source)
        if (Build.VERSION.SDK_INT < 29 || uri.authority != "media") {
            result.success(null)
            return
        }
        covers.execute {
            val bytes = try {
                val bitmap = contentResolver.loadThumbnail(uri, Size(size, size), null)
                try {
                    val output = ByteArrayOutputStream()
                    bitmap.compress(Bitmap.CompressFormat.JPEG, 85, output)
                    output.toByteArray()
                } finally {
                    bitmap.recycle()
                }
            } catch (_: Exception) {
                // MediaStore has no thumbnail for many local tracks.
                null
            }
            result.success(bytes)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int, permissions: Array<out String>, grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == SongFiles.WRITE) {
            files.permissionResult(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
            return
        }
        if (requestCode != 42) return
        val result = pending ?: return
        pending = null
        if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) {
            queryMusic(result)
        } else {
            result.error("denied", null, null)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == SongFiles.DELETE) files.confirmationResult(resultCode == RESULT_OK)
    }

    private fun queryMusic(result: MethodChannel.Result) {
        worker.execute {
            try {
                // The external collection merges attached shared volumes on Android 10+.
                val uri = Media.EXTERNAL_CONTENT_URI
                val columns = mutableListOf(Media._ID, Media.TITLE, Media.ARTIST,
                    Media.DURATION, Media.IS_MUSIC, Media.IS_RINGTONE, Media.IS_NOTIFICATION,
                    Media.IS_ALARM, Media.DISPLAY_NAME)
                if (Build.VERSION.SDK_INT >= 29) {
                    columns.add(Media.VOLUME_NAME)
                    columns.add(Media.RELATIVE_PATH)
                }
                if (Build.VERSION.SDK_INT >= 31) columns.add(Media.IS_RECORDING)
                val songs = mutableListOf<Map<String, Any>>()
                val cursor = contentResolver.query(uri, columns.toTypedArray(),
                    null, null, "${Media.TITLE} COLLATE NOCASE ASC, ${Media._ID} ASC")
                    ?: error("MediaStore unavailable")
                cursor.use {
                    val volume = it.getColumnIndex("volume_name")
                    val path = it.getColumnIndex("relative_path")
                    val recording = it.getColumnIndex("is_recording")
                    val volumes = mutableMapOf<String, Uri>()
                    while (it.moveToNext()) {
                        val name = if (volume >= 0) it.getString(volume) else null
                        val base = if (name == null) uri else volumes.getOrPut(name) {
                            Media.getContentUri(name)
                        }
                        val folder = if (path >= 0) it.getString(path).orEmpty() else ""
                        val kind = when {
                            it.getInt(5) != 0 -> "ringtone"
                            it.getInt(6) != 0 || it.getInt(7) != 0 -> "alert"
                            (recording >= 0 && it.getInt(recording) != 0) ||
                                folder.startsWith("Recordings/", true) -> "recording"
                            it.getInt(4) != 0 -> "music"
                            else -> "other"
                        }
                        songs.add(mapOf(
                            "uri" to ContentUris.withAppendedId(base, it.getLong(0)).toString(),
                            "title" to (it.getString(1) ?: it.getString(8) ?: "Untitled"),
                            "artist" to (it.getString(2) ?: "Unknown artist"),
                            "duration" to it.getLong(3),
                            "kind" to kind
                        ))
                    }
                }
                // MethodChannel.Result supports replies from worker threads.
                // Encode large libraries here so Android's UI thread stays free.
                result.success(songs)
            } catch (e: Exception) {
                val code = if (e is SecurityException) "denied" else "scan"
                result.error(code, null, null)
            }
        }
    }

    override fun onDestroy() {
        // Finish the bounded outstanding requests for a retained audio engine.
        covers.shutdown()
        contentResolver.unregisterContentObserver(observer)
        handler.removeCallbacksAndMessages(null)
        worker.shutdown()
        super.onDestroy()
    }
}
