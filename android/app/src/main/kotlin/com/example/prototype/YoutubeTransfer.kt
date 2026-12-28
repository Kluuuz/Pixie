package com.example.prototype

import android.content.Context
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLRequest
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.File
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicReference

// Only called after submission. No player or library executor is shared.
internal object YoutubeTransfer {
    private class Job(val key: String) {
        @Volatile var percent = -2
        @Volatile var cancelled = false
    }
    private val active = AtomicReference<Job?>()
    private val worker = Executors.newSingleThreadExecutor()

    fun progress() = active.get()?.percent

    fun cancel() {
        val job = active.get() ?: return
        job.cancelled = true
        // Process teardown can block, and the process may still be starting.
        Thread {
            while (active.get() === job) {
                if (runCatching { YoutubeDL.destroyProcessById(job.key) }.getOrDefault(false)) break
                Thread.sleep(100)
            }
        }.start()
    }

    fun start(context: Context, id: String, result: MethodChannel.Result) {
        val job = Job("pixie-" + System.nanoTime())
        if (!id.matches(Regex("[A-Za-z0-9_-]{11}")) || !active.compareAndSet(null, job)) {
            result.error("invalid", null, null)
            return
        }
        worker.execute {
            android.os.Process.setThreadPriority(android.os.Process.THREAD_PRIORITY_BACKGROUND)
            val folder = File(context.cacheDir, "pixie-conversion")
            try {
                if (context.cacheDir.usableSpace < 64L * 1024 * 1024) {
                    result.error("storage", null, null)
                    return@execute
                }
                YoutubeDL.init(context)
                job.percent = -1
                if (job.cancelled) return@execute result.error("cancelled", null, null)
                val limit = (context.cacheDir.usableSpace - 8L * 1024 * 1024) / 2
                if (limit <= 0) return@execute result.error("storage", null, null)
                val request = YoutubeDLRequest("https://www.youtube.com/watch?v=$id")
                    .addOption("--ignore-config")
                    .addOption("--no-playlist")
                    .addOption("--no-simulate")
                    .addOption("--no-keep-video")
                    .addOption("--fixup", "never")
                    .addOption("--socket-timeout", 20)
                    .addOption("--retries", 1)
                    .addOption("--fragment-retries", 1)
                    .addOption("--abort-on-unavailable-fragments")
                    .addOption("--max-filesize", limit.toString())
                    .addOption("--progress")
                    .addOption("--newline")
                    .addOption("--progress-delta", "0.25")
                    .addOption("--print", "before_dl:PIXIE:%(.{title,duration,filesize})j")
                    // LAME accepts mono or stereo. Prefer YouTube's stereo AAC
                    // even when a higher-bitrate surround track is available.
                    .addOption("-f", "140/bestaudio[ext=m4a][audio_channels<=?2]/bestaudio[ext=webm][audio_channels<=?2]")
                    .addOption("-o", File(folder, "audio.%(ext)s").absolutePath)
                val response = YoutubeDL.execute(request, job.key, false) { percent, _, _ ->
                    if (percent >= 0) job.percent = percent.toInt().coerceIn(0, 100)
                }
                val info = JSONObject(response.out.lineSequence().first { it.startsWith("PIXIE:") }.drop(6))
                val input = listOf("audio.m4a", "audio.webm").map { File(folder, it) }
                    .singleOrNull { it.isFile && it.length() > 0 }
                val expected = info.optLong("filesize", 0)
                if (expected > limit) {
                    result.error("storage", null, null)
                } else if (input == null || (expected > 0 && expected != input.length())) {
                    result.error("transfer", null, null)
                } else {
                    result.success(mapOf("path" to input.path, "title" to info.getString("title"),
                        "seconds" to info.optInt("duration", 0)))
                }
            } catch (e: LinkageError) {
                android.util.Log.e("YoutubeTransfer", "Downloader unavailable", e)
                result.error(if (job.cancelled) "cancelled" else "transfer", null, null)
            } catch (e: Exception) {
                val message = e.message.orEmpty()
                val code = when {
                    job.cancelled -> "cancelled"
                    "HTTP Error 429" in message -> "limited"
                    "HTTP Error 403" in message || "HTTP Error 401" in message -> "denied"
                    "No space" in message -> "storage"
                    "timed out" in message || "resolve" in message || "[SSL]" in message -> "offline"
                    else -> "transfer"
                }
                result.error(code, null, null)
            } finally {
                active.compareAndSet(job, null)
            }
        }
    }
}
