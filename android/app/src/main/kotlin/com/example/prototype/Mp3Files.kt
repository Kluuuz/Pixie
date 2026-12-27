package com.example.prototype

import android.content.ContentValues
import android.content.Context
import android.media.*
import android.os.Build
import android.os.Environment
import android.provider.MediaStore.Audio.Media
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.util.concurrent.Executors

// One decoder per job. Keep blocking codec and storage calls off the playback threads.
class Mp3Files(private val context: Context) {
    private val worker = Executors.newSingleThreadExecutor()
    private var extractor: MediaExtractor? = null
    private var decoder: MediaCodec? = null
    private var inputDone = false
    private var outputDone = false
    private var rate = 0
    private var channels = 0
    // Reuse storage between codec calls. Only the returned bytes cross the channel.
    private val pcm = ByteArray(65536)

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        worker.execute {
            android.os.Process.setThreadPriority(android.os.Process.THREAD_PRIORITY_BACKGROUND)
            try {
                val value: Any? = when (call.method) {
                    "availableBytes" -> context.cacheDir.usableSpace
                    "decode" -> {
                        val source = MediaExtractor().also { extractor = it }
                        source.setDataSource(call.arguments as String)
                        val index = (0 until source.trackCount).first {
                            source.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true
                        }
                        source.selectTrack(index)
                        val format = source.getTrackFormat(index)
                        val codec = MediaCodec.createDecoderByType(format.getString(MediaFormat.KEY_MIME)!!)
                        decoder = codec
                        codec.configure(format, null, null, 0)
                        codec.start()
                        inputDone = false
                        outputDone = false
                        rate = 0
                        if (format.containsKey(MediaFormat.KEY_DURATION)) {
                            format.getLong(MediaFormat.KEY_DURATION)
                        } else null
                    }
                    "pcm" -> readChunk()
                    "finish" -> {
                        release()
                        null
                    }
                    "publish" -> publish(File(call.argument<String>("path")!!), call.argument<String>("title")!!)
                    else -> error("Unknown method")
                }
                result.success(value)
            } catch (e: Exception) {
                release()
                result.error(if (e is IOException && call.method == "publish") "storage" else call.method, null, null)
            }
        }
    }

    private fun readChunk(): Map<String, Any> {
        val codec = decoder!!
        val source = extractor!!
        val info = MediaCodec.BufferInfo()
        var data = pcm
        var size = 0
        var stalls = 0
        while (!outputDone && size < pcm.size) {
            if (!inputDone) {
                val slot = codec.dequeueInputBuffer(5000)
                if (slot >= 0) {
                    val count = source.readSampleData(codec.getInputBuffer(slot)!!, 0)
                    inputDone = count < 0
                    codec.queueInputBuffer(slot, 0, count.coerceAtLeast(0), source.sampleTime.coerceAtLeast(0),
                        if (inputDone) MediaCodec.BUFFER_FLAG_END_OF_STREAM else 0)
                    if (!inputDone) source.advance()
                }
            }
            val slot = codec.dequeueOutputBuffer(info, 10000)
            if (slot < 0) {
                check(++stalls < 500)
                continue
            }
            stalls = 0
            if (info.size > 0) {
                val format = codec.getOutputFormat(slot)
                val sampleRate = format.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                val count = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                check(count in 1..2 && (rate == 0 || (rate == sampleRate && channels == count)))
                check(!format.containsKey(MediaFormat.KEY_PCM_ENCODING) ||
                    format.getInteger(MediaFormat.KEY_PCM_ENCODING) == AudioFormat.ENCODING_PCM_16BIT)
                rate = sampleRate
                channels = count
                check(info.size % (channels * 2) == 0)
                val output = codec.getOutputBuffer(slot)!!
                if (size + info.size > data.size) data = data.copyOf(size + info.size)
                output.get(data, size, info.size)
                size += info.size
            }
            codec.releaseOutputBuffer(slot, false)
            outputDone = info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0
        }
        return mapOf("data" to (if (size == data.size) data else data.copyOf(size)),
            "rate" to rate, "channels" to channels)
    }

    private fun release() {
        runCatching { decoder?.release() }
        runCatching { extractor?.release() }
        decoder = null
        extractor = null
    }

    fun close() {
        worker.execute { release() }
        worker.shutdown()
    }

    private fun publish(file: File, title: String): String {
        val name = title.replace(Regex("""[\p{Cntrl}\\/:*?"<>|]"""), "_").trim(' ', '.')
            .take(55).ifBlank { "Pixie" }
        if (Build.VERSION.SDK_INT < 29) {
            val folder = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MUSIC), "Pixie")
            folder.mkdirs()
            val destination = File(folder, "$name-${System.currentTimeMillis()}.mp3")
            val staging = File.createTempFile(".pixie-", ".tmp", folder)
            try {
                file.copyTo(staging, overwrite = true)
                check(!destination.exists() && staging.renameTo(destination))
            } finally {
                staging.delete()
            }
            MediaScannerConnection.scanFile(context, arrayOf(destination.path), arrayOf("audio/mpeg"), null)
            return destination.name
        }
        val resolver = context.contentResolver
        val values = ContentValues().apply {
            put(Media.DISPLAY_NAME, "$name.mp3")
            put(Media.MIME_TYPE, "audio/mpeg")
            put(Media.RELATIVE_PATH, "Music/Pixie")
            put(Media.IS_PENDING, 1)
        }
        val uri = resolver.insert(Media.EXTERNAL_CONTENT_URI, values) ?: error("Storage unavailable")
        try {
            resolver.openOutputStream(uri)!!.use { out -> file.inputStream().use { it.copyTo(out) } }
            values.clear()
            values.put(Media.IS_PENDING, 0)
            check(resolver.update(uri, values, null, null) == 1)
        } catch (e: Exception) {
            resolver.delete(uri, null, null)
            throw e
        }
        // MediaStore may append a suffix when a title already exists.
        return runCatching {
            resolver.query(uri, arrayOf(Media.DISPLAY_NAME), null, null, null)?.use {
                if (it.moveToFirst()) it.getString(0) else null
            }
        }.getOrNull() ?: "$name.mp3"
    }
}
