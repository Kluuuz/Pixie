package com.example.prototype

import android.Manifest
import android.content.ContentUris
import android.content.Intent
import android.content.pm.PackageManager
import android.database.ContentObserver
import android.graphics.Bitmap
import android.media.MediaScannerConnection
import android.net.ConnectivityManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.storage.StorageManager
import android.provider.MediaStore.Audio.Media
import android.provider.Settings
import android.util.Size
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.Executors

class MainActivity : AudioServiceActivity() {
    private val mp3 = lazy { Mp3Files(applicationContext) }
    private var writeRequest: MethodChannel.Result? = null
    private val worker = Executors.newSingleThreadExecutor()
    private val files by lazy { SongFiles(this, worker) }
    private val covers = Executors.newSingleThreadExecutor()
    private lateinit var channel: MethodChannel
    private val prefs by lazy { getSharedPreferences("library", MODE_PRIVATE) }
    private val collection by lazy { getSharedPreferences("collection", MODE_PRIVATE) }
    private val session by lazy { getSharedPreferences("playback", MODE_PRIVATE) }
    // Keep periodic progress writes independent of the potentially large queue.
    private val progress by lazy { getSharedPreferences("playback_progress", MODE_PRIVATE) }
    private var picking: MethodChannel.Result? = null
    private val handler = Handler(Looper.getMainLooper())
    private var refreshScheduled = false
    private val refresh = Runnable {
        refreshScheduled = false
        channel.invokeMethod("changed", null)
    }
    private var activeScan: Runnable? = null
    private val observer = object : ContentObserver(handler) {
        override fun onChange(selfChange: Boolean, uri: Uri?) {
            // Android reports both individual volume and merged external URIs.
            val parts = uri?.pathSegments
            if (parts != null && parts.size >= 2 && parts[1] !in listOf("audio", "file")) return
            // Batch bursts without postponing refresh indefinitely during a copy.
            if (activeScan == null && !refreshScheduled) {
                refreshScheduled = true
                handler.postDelayed(refresh, 200)
            }
        }
    }
    private var pending: MethodChannel.Result? = null
    private val permission = if (Build.VERSION.SDK_INT >= 33)
        Manifest.permission.READ_MEDIA_AUDIO else Manifest.permission.READ_EXTERNAL_STORAGE

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pixie/mp3").setMethodCallHandler { call, result ->
            if (call.method == "youtube") {
                YoutubeTransfer.start(applicationContext, call.arguments as String, result)
            } else if (call.method == "youtubeProgress") {
                result.success(YoutubeTransfer.progress())
            } else if (call.method == "cancelYoutube") {
                YoutubeTransfer.cancel()
                result.success(null)
            } else if (call.method != "prepare") {
                mp3.value.handle(call, result)
            } else if (getSystemService(ConnectivityManager::class.java)?.activeNetwork == null) {
                // Only a submitted conversion checks connectivity. Avoid a slow
                // extractor fallback when there is no network to try.
                result.error("no_network", null, null)
            } else if (Build.VERSION.SDK_INT >= 29 ||
                checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) == PackageManager.PERMISSION_GRANTED) {
                result.success(true)
            } else {
                writeRequest = result
                requestPermissions(arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE), 6175)
            }
        }
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pixie/music")
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "session" -> result.success(session.all + progress.all)
                "saveSession" -> {
                    val values = call.arguments as Map<*, *>
                    val queue = session.edit()
                    val state = progress.edit()
                    var orderChanged = false
                    for ((key, value) in values) {
                        val editor = if (key == "order" || key == "normal" || key == "pending") {
                            orderChanged = true
                            queue
                        } else state
                        editor.putString(key as String, value as String?)
                    }
                    if (orderChanged) queue.apply()
                    state.apply()
                    result.success(null)
                }
                "pickCover" -> {
                    if (picking != null) return@setMethodCallHandler result.error("busy", null, null)
                    try {
                        picking = result
                        startActivityForResult(Intent(Intent.ACTION_GET_CONTENT).apply {
                            type = "image/*"
                            addCategory(Intent.CATEGORY_OPENABLE)
                        }, 6174)
                    } catch (_: Exception) {
                        picking = null
                        result.error("picker", null, null)
                    }
                }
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
                "tracks", "rescan" -> when {
                    checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED ->
                        if (call.method == "rescan") rescan(result) else queryMusic(result)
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
        if (requestCode == 6175) {
            writeRequest?.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
            writeRequest = null
            return
        }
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
        if (requestCode == 6174) {
            val result = picking ?: return
            picking = null
            val uri = data?.data
            if (resultCode != RESULT_OK || uri == null || uri.scheme != "content") {
                result.success(null)
                return
            }
            covers.execute {
                try {
                    result.success(PlaylistCover.read(contentResolver, uri))
                } catch (_: Exception) {
                    result.error("cover", null, null)
                }
            }
            return
        }
        if (requestCode == SongFiles.DELETE) files.confirmationResult(resultCode == RESULT_OK)
    }

    @Suppress("DEPRECATION")
    private fun rescan(result: MethodChannel.Result) {
        if (activeScan != null) return result.error("busy", null, null)
        handler.removeCallbacks(refresh)
        refreshScheduled = false
        val finish = Runnable {
            activeScan = null
            queryMusic(result)
        }
        activeScan = finish
        fun complete() {
            if (activeScan !== finish || isDestroyed) return
            handler.removeCallbacks(finish)
            finish.run()
        }
        // Older scanners may omit callbacks. Always return the available index.
        handler.postDelayed(finish, 8000)
        worker.execute {
            try {
                val roots = if (Build.VERSION.SDK_INT >= 30) {
                    getSystemService(StorageManager::class.java).storageVolumes.mapNotNull { it.directory }
                } else listOf(Environment.getExternalStorageDirectory())
                val folders = listOf(Environment.DIRECTORY_MUSIC, Environment.DIRECTORY_DOWNLOADS)
                val paths = roots.flatMap { root -> folders.map { File(root, it).absolutePath } }
                var remaining = paths.size
                if (remaining == 0) throw IllegalStateException("No mounted storage")
                MediaScannerConnection.scanFile(applicationContext, paths.toTypedArray(), null) { _, _ ->
                    handler.post {
                        if (--remaining == 0) complete()
                    }
                }
            } catch (_: Exception) {
                handler.post { complete() }
            }
        }
    }

    private fun queryMusic(result: MethodChannel.Result) {
        worker.execute {
            try {
                // The external collection merges attached shared volumes on Android 10+.
                val uri = Media.EXTERNAL_CONTENT_URI
                val columns = mutableListOf(Media._ID, Media.TITLE, Media.ARTIST,
                    Media.DURATION, Media.IS_MUSIC, Media.IS_RINGTONE, Media.IS_NOTIFICATION,
                    Media.IS_ALARM, Media.DISPLAY_NAME, Media.ALBUM, Media.DATE_ADDED, Media.ALBUM_ID)
                if (Build.VERSION.SDK_INT >= 29) {
                    columns.add(Media.VOLUME_NAME)
                    columns.add(Media.RELATIVE_PATH)
                } else columns.add(Media.DATA)
                if (Build.VERSION.SDK_INT >= 31) columns.add(Media.IS_RECORDING)
                val songs = mutableListOf<Map<String, Any>>()
                val cursor = contentResolver.query(uri, columns.toTypedArray(),
                    null, null, "${Media.TITLE} COLLATE NOCASE ASC, ${Media._ID} ASC")
                    ?: error("MediaStore unavailable")
                cursor.use {
                    val volume = it.getColumnIndex("volume_name")
                    val path = it.getColumnIndex("relative_path")
                    val legacyPath = it.getColumnIndex("_data")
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
                            "album" to it.getString(9).orEmpty(),
                            "added" to it.getLong(10),
                            "albumId" to it.getLong(11),
                            "folder" to if (legacyPath >= 0) {
                                it.getString(legacyPath)?.let { file -> File(file).parent }.orEmpty()
                            } else if (folder.isBlank()) "" else
                                (if (name == "external_primary") "" else "$name / ") + folder.trimEnd('/'),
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
        if (mp3.isInitialized()) mp3.value.close()
        // Finish the bounded outstanding requests for a retained audio engine.
        covers.shutdown()
        contentResolver.unregisterContentObserver(observer)
        handler.removeCallbacksAndMessages(null)
        worker.shutdown()
        super.onDestroy()
    }
}
