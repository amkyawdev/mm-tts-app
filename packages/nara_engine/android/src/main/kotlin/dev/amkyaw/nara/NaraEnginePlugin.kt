package dev.amkyaw.nara

import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.content.ContentValues
import android.content.Context
import android.media.MediaPlayer
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.util.Log
import android.os.Handler
import android.os.Looper
import dev.amkyaw.nara.core.Mp3Encoder
import dev.amkyaw.nara.core.NaraEngine
import dev.amkyaw.nara.core.NaraRules
import dev.amkyaw.nara.core.Phonemizer
import dev.amkyaw.nara.core.VoiceStore
import dev.amkyaw.nara.core.WavWriter
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/** Bridges the on-device Nara engine to Flutter. */
class NaraEnginePlugin : FlutterPlugin, MethodChannel.MethodCallHandler {

    private companion object {
        const val TAG = "NaraEngine"
        var crashHandlerInstalled = false
    }

    private lateinit var channel: MethodChannel
    private lateinit var context: Context
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    private var phonemizer: Phonemizer? = null
    private var store: VoiceStore? = null
    private var engine: NaraEngine? = null
    private var player: MediaPlayer? = null
    private var threads = 4
    private var normalizeNumbers = true
    private var maxTokens = NaraEngine.DEFAULT_MAX_TOKENS
    private var lastError: String? = null
    private var crashMarker: File? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        installCrashHandler()
        crashMarker = File(context.filesDir, "nara/synth.lock").apply { parentFile?.mkdirs() }
        crashLog()?.takeIf { it.isFile }?.let {
            lastError = "previous Java crash: " + it.readText().lineSequence()
                .firstOrNull { line -> line.contains("Exception") || line.contains("Error") }
                .orEmpty()
        }
        if (crashMarker?.isFile == true) {
            // written before each synthesis and removed on success: if it is still
            // here the previous run killed the process (typically a native OOM)
            lastError = "previous synthesis crashed the process (native OOM or engine fault)"
            Log.w(TAG, lastError!!)
            crashMarker?.delete()
        }
        channel = MethodChannel(binding.binaryMessenger, "dev.amkyaw.nara/tts")
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        engine?.close()
        engine = null
        player?.release()
        player = null
        worker.shutdown()
    }

    private fun store(): VoiceStore = store ?: VoiceStore(File(context.filesDir, "nara/voices")).also { store = it }

    private fun phonemizer(): Phonemizer = phonemizer ?: NaraRules.load { name ->
        context.assets.open("nara/$name").use { it.readBytes() }
    }.also { phonemizer = it }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        Log.i(TAG, "-> ${call.method} ${call.arguments?.let { summarize(it) } ?: ""}")
        try {
            when (call.method) {
                "voices" -> result.success(voiceList())
                "initialize" -> initialize(call, result)
                "download" -> download(call, result)
                "deleteVoice" -> {
                    val voice = call.argument<String>("voice") ?: return result.error("bad_args", "voice required", null)
                    store().delete(voice)
                    if (engine?.voiceId == voice) {
                        engine?.close()
                        engine = null
                    }
                    result.success(true)
                }
                "phonemes" -> {
                    val text = call.argument<String>("text").orEmpty()
                    result.success(phonemizer().phonemes(text))
                }
                "synthesize" -> synthesize(call, result)
                "play" -> {
                    val path = call.argument<String>("path") ?: return result.error("bad_args", "path required", null)
                    result.success(play(path))
                }
                "pause" -> { player?.takeIf { it.isPlaying }?.pause(); result.success(true) }
                "resume" -> { player?.start(); result.success(true) }
                "stop" -> { stopPlayback(); result.success(true) }
                "status" -> result.success(playbackStatus())
                "diagnostics" -> result.success(diagnostics())
                "exportMp3" -> exportMp3(call, result)
                "peaksOf" -> {
                    val path = call.argument<String>("path") ?: return result.error("bad_args", "path required", null)
                    worker.execute {
                        try {
                            val (samples, _) = dev.amkyaw.nara.core.WavWriter.read(File(path))
                            main.post { result.success(peaks(samples, 160)) }
                        } catch (e: Exception) {
                            main.post { result.error("nara_peaks", e.message ?: e.toString(), null) }
                        }
                    }
                }
                "concatWav" -> {
                    val paths = call.argument<List<String>>("paths").orEmpty()
                    val gapMs = call.argument<Int>("gapMs") ?: 200
                    val out = File(cacheDir(), "merged_${System.currentTimeMillis()}.wav").absolutePath
                    worker.execute {
                        try {
                            val merged = concatWav(paths, out, gapMs)
                            main.post { result.success(merged) }
                        } catch (e: Exception) {
                            main.post { result.error("nara_concat", e.message ?: e.toString(), null) }
                        }
                    }
                }
                "saveToDownloads" -> {
                    val path = call.argument<String>("path") ?: return result.error("bad_args", "path required", null)
                    val name = call.argument<String>("name") ?: File(path).name
                    worker.execute {
                        try {
                            val saved = saveToDownloads(File(path), name)
                            main.post { result.success(saved) }
                        } catch (e: Exception) {
                            main.post { result.error("nara_save", e.message ?: e.toString(), null) }
                        }
                    }
                }
                "prefGet" -> result.success(
                    prefs().getString(call.argument<String>("key") ?: "", null),
                )
                "prefSet" -> {
                    prefs().edit().putString(call.argument<String>("key") ?: "", call.argument<String>("value")).apply()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        } catch (e: Throwable) {
            lastError = "${call.method}: ${e.javaClass.simpleName}: ${e.message}"
            Log.e(TAG, "call ${call.method} failed", e)
            runCatching { result.error("nara_error", e.message ?: e.toString(), null) }
        }
    }

    private fun summarize(arguments: Any): String {
        val text = (arguments as? Map<*, *>)?.toString() ?: arguments.toString()
        return if (text.length > 120) text.take(120) + "…" else text
    }

    private fun crashLog() = File(context.filesDir, "nara/crash.log")

    /** Writes uncaught Java exceptions to a file before the process is torn down. */
    private fun installCrashHandler() {
        if (crashHandlerInstalled) return
        crashHandlerInstalled = true
        val previous = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler(Thread.UncaughtExceptionHandler { thread, error ->
            runCatching {
                val file = crashLog() ?: return@runCatching
                file.parentFile?.mkdirs()
                file.writeText(
                    buildString {
                        append(java.text.SimpleDateFormat("yyyy-MM-dd HH:mm:ss", java.util.Locale.US)
                            .format(java.util.Date()))
                        append("  thread=").append(thread.name).append('\n')
                        append(Log.getStackTraceString(error))
                    },
                )
                Log.e(TAG, "uncaught exception recorded", error)
            }
            previous?.uncaughtException(thread, error)
        })
    }

    private fun prefs() = context.getSharedPreferences("nara", Context.MODE_PRIVATE)

    private fun cacheDir(): File = File(context.cacheDir, "nara").apply { mkdirs() }

    private fun exportMp3(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path") ?: return result.error("bad_args", "path required", null)
        val bitRate = call.argument<Int>("bitRate") ?: 128
        worker.execute {
            try {
                val source = File(path)
                val samples = dev.amkyaw.nara.core.WavWriter.read(source).first
                val mp3 = Mp3Encoder.encode(samples, 24000, bitRate)
                val target = File(cacheDir(), source.nameWithoutExtension + ".mp3")
                target.writeBytes(mp3)
                Log.i(TAG, "encoded mp3 ${target.name} ${mp3.size} bytes")
                main.post { result.success(target.absolutePath) }
            } catch (e: Throwable) {
                lastError = "exportMp3: ${e.javaClass.simpleName}: ${e.message}"
                Log.e(TAG, "mp3 export failed", e)
                main.post { result.error("nara_mp3", e.message ?: e.toString(), null) }
            }
        }
    }

    private fun concatWav(paths: List<String>, outPath: String, gapMs: Int): String {
        var rate = 24000
        val parts = paths.map { p ->
            val (samples, r) = dev.amkyaw.nara.core.WavWriter.read(File(p))
            rate = r
            samples
        }
        val gap = rate * gapMs / 1000
        var total = 0
        parts.forEachIndexed { i, p -> total += p.size + if (i > 0) gap else 0 }
        val merged = FloatArray(total)
        var offset = 0
        parts.forEachIndexed { i, p ->
            if (i > 0) offset += gap
            System.arraycopy(p, 0, merged, offset, p.size)
            offset += p.size
        }
        dev.amkyaw.nara.core.WavWriter.write(merged, rate, File(outPath))
        return outPath
    }

    private fun saveToDownloads(source: File, name: String): String {
        val mime = when (name.substringAfterLast('.', "").lowercase()) {
            "mp3" -> "audio/mpeg"
            "wav" -> "audio/wav"
            "m4a" -> "audio/mp4"
            else -> "audio/*"
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, name)
                put(MediaStore.Downloads.MIME_TYPE, mime)
                put(MediaStore.Downloads.IS_PENDING, 1)
            }
            val resolver = context.contentResolver
            val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: throw java.io.IOException("cannot create a Downloads entry")
            resolver.openOutputStream(uri)?.use { out ->
                source.inputStream().use { it.copyTo(out) }
            } ?: throw java.io.IOException("cannot open $uri")
            values.clear()
            values.put(MediaStore.Downloads.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
            return uri.toString()
        }
        val dir = context.getExternalFilesDir(Environment.DIRECTORY_MUSIC) ?: context.filesDir
        dir.mkdirs()
        val target = File(dir, name)
        source.copyTo(target, overwrite = true)
        return target.absolutePath
    }

    /** Why the last process died: the only way to see a native crash without a PC. */
    private fun lastExit(): Map<String, Any> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
            return mapOf("lastExit" to "unsupported (Android < 11)")
        }
        val reasons = runCatching {
            val am = context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
            am.getHistoricalProcessExitReasons(context.packageName, 0, 6)
        }.getOrNull().orEmpty()
        // most recent exit overall, plus the most recent *abnormal* one
        val newest = reasons.firstOrNull() ?: return mapOf("lastExit" to "none")
        val exit = reasons.firstOrNull {
            it.reason != ApplicationExitInfo.REASON_USER_REQUESTED &&
                it.reason != ApplicationExitInfo.REASON_EXIT_SELF
        } ?: newest
        val code = exit.reason
        val name = when (code) {
            ApplicationExitInfo.REASON_SIGNALED -> "SIGNALED (signal ${exit.status})"
            ApplicationExitInfo.REASON_LOW_MEMORY -> "LOW_MEMORY (system killed for RAM)"
            ApplicationExitInfo.REASON_CRASH_NATIVE -> "CRASH_NATIVE (native fault)"
            ApplicationExitInfo.REASON_CRASH -> "CRASH (java exception)"
            ApplicationExitInfo.REASON_ANR -> "ANR (not responding)"
            ApplicationExitInfo.REASON_EXCESSIVE_RESOURCE_USAGE -> "EXCESSIVE_RESOURCE_USAGE"
            ApplicationExitInfo.REASON_INITIALIZATION_FAILURE -> "INITIALIZATION_FAILURE"
            ApplicationExitInfo.REASON_EXIT_SELF -> "EXIT_SELF"
            else -> "code $code"
        }
        val whenText = java.text.SimpleDateFormat("MM-dd HH:mm", java.util.Locale.US)
            .format(java.util.Date(exit.timestamp))
        val trace = runCatching {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                exit.traceInputStream?.bufferedReader()?.use { it.readText() }?.take(600)
            } else null
        }.getOrNull()
        return mapOf(
            "lastExit" to name,
            "lastExitWhen" to whenText,
            "lastRunExit" to describeExit(newest.reason, newest.status),
            "lastRunExitWhen" to java.text.SimpleDateFormat("MM-dd HH:mm", java.util.Locale.US)
                .format(java.util.Date(newest.timestamp)),
            "lastExitDetail" to (exit.description ?: "-"),
            "lastExitTrace" to (trace ?: "-"),
        ) + javaCrashInfo()
    }

    private fun describeExit(code: Int, status: Int): String = when (code) {
        ApplicationExitInfo.REASON_SIGNALED -> "SIGNALED (signal $status)"
        ApplicationExitInfo.REASON_LOW_MEMORY -> "LOW_MEMORY"
        ApplicationExitInfo.REASON_CRASH_NATIVE -> "CRASH_NATIVE"
        ApplicationExitInfo.REASON_CRASH -> "CRASH (java exception)"
        ApplicationExitInfo.REASON_ANR -> "ANR"
        ApplicationExitInfo.REASON_EXIT_SELF -> "normal exit"
        ApplicationExitInfo.REASON_USER_REQUESTED -> "user closed"
        else -> "code $code"
    }

    private fun javaCrashInfo(): Map<String, Any> {
        val file = crashLog() ?: return mapOf("javaCrash" to "none")
        if (!file.isFile) return mapOf("javaCrash" to "none")
        val text = runCatching { file.readText() }.getOrDefault("")
        if (text.isBlank()) return mapOf("javaCrash" to "none")
        val whenText = text.lineSequence().firstOrNull().orEmpty()
        val body = text.lineSequence().drop(1).take(14).joinToString("\n").take(900)
        return mapOf("javaCrash" to body, "javaCrashWhen" to whenText)
    }

    private fun diagnostics(): Map<String, Any> {
        val root = store().dir(VoiceStore.VOICES.first()).parentFile
        val voices = VoiceStore.VOICES.associateWith { id ->
            VoiceStore.FILES.map { name ->
                val f = File(store().dir(id), name)
                "$name=${if (f.isFile) f.length() else -1}"
            }.joinToString(", ")
        }
        val am = context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val info = ActivityManager.MemoryInfo().also { am.getMemoryInfo(it) }
        val runtime = Runtime.getRuntime()
        val assets = runCatching {
            context.assets.list("nara")?.sorted()?.joinToString(", ") ?: "none"
        }.getOrElse { "error: ${it.message}" }
        return mapOf(
            "voicesDir" to (root?.absolutePath ?: "?"),
            "engineVoice" to (engine?.voiceId ?: "none"),
            "threads" to threads,
            "lastError" to (lastError ?: "none"),
            "assets" to assets,
            "voices" to voices,
            "sampleRate" to (engine?.sampleRate ?: 0),
            "maxTokens" to maxTokens,
            "deviceRamMb" to (info.totalMem / (1024 * 1024)),
            "freeRamMb" to (info.availMem / (1024 * 1024)),
            "lowRam" to info.lowMemory,
            "heapUsedMb" to ((runtime.totalMemory() - runtime.freeMemory()) / (1024 * 1024)),
            "heapMaxMb" to (runtime.maxMemory() / (1024 * 1024)),
        ) + lastExit()
    }

    private fun voiceList(): List<Map<String, Any>> = VoiceStore.VOICES.map { id ->
        mapOf(
            "id" to id,
            "label" to (VoiceStore.LABELS[id] ?: id),
            "ready" to store().isReady(id),
        )
    }

    private fun initialize(call: MethodCall, result: MethodChannel.Result) {
        val voice = call.argument<String>("voice") ?: VoiceStore.VOICES.first()
        val threads = call.argument<Int>("threads") ?: 4
        val normalizeNumbers = call.argument<Boolean>("normalizeNumbers") ?: true
        val requested = call.argument<Int>("maxTokens") ?: NaraEngine.DEFAULT_MAX_TOKENS
        val am = context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val mem = ActivityManager.MemoryInfo().also { am.getMemoryInfo(it) }
        val lowRam = mem.totalMem / (1024 * 1024) < 4096
        val maxTokens = if (lowRam) minOf(requested, 48) else requested
        if (lowRam) Log.i(TAG, "low-RAM device (${mem.totalMem / (1024 * 1024)} MB): chunk capped at $maxTokens")
        worker.execute {
            try {
                if (!store().isReady(voice)) throw IllegalStateException("voice '$voice' is not downloaded")
                this@NaraEnginePlugin.threads = threads
                this@NaraEnginePlugin.normalizeNumbers = normalizeNumbers
                this@NaraEnginePlugin.maxTokens = maxTokens
                if (engine?.voiceId != voice) {
                    engine?.close()
                    engine = null
                    Log.i(TAG, "creating engine for '$voice' (threads=$threads)")
                    engine = NaraEngine(
                        store().dir(voice), voice, phonemizer(), threads,
                        normalizeNumbers = normalizeNumbers, maxTokensPerChunk = maxTokens,
                    )
                    Log.i(TAG, "engine ready for '$voice'")
                }
                main.post { result.success(true) }
            } catch (e: Throwable) {
                lastError = "initialize: ${e.javaClass.simpleName}: ${e.message}"
                Log.e(TAG, "initialize failed", e)
                main.post { result.error("nara_init", e.message ?: e.toString(), null) }
            }
        }
    }

    private fun download(call: MethodCall, result: MethodChannel.Result) {
        val voice = call.argument<String>("voice") ?: return result.error("bad_args", "voice required", null)
        worker.execute {
            try {
                store().ensure(voice) { file, done, total ->
                    main.post {
                        channel.invokeMethod(
                            "downloadProgress",
                            mapOf("voice" to voice, "file" to file, "done" to done, "total" to total),
                        )
                    }
                }
                main.post { result.success(true) }
            } catch (e: Throwable) {
                lastError = "download($voice): ${e.javaClass.simpleName}: ${e.message}"
                Log.e(TAG, "download failed for $voice", e)
                main.post { result.error("nara_download", e.message ?: e.toString(), null) }
            }
        }
    }

    private fun synthesize(call: MethodCall, result: MethodChannel.Result) {
        val text = call.argument<String>("text").orEmpty()
        val speed = (call.argument<Double>("speed") ?: 1.0).toFloat()
        val voice = call.argument<String>("voice")
        worker.execute {
            try {
                if (voice != null && engine?.voiceId != voice) {
                    engine?.close()
                    engine = null
                    engine = NaraEngine(
                        store().dir(voice), voice, phonemizer(), threads,
                        normalizeNumbers = normalizeNumbers, maxTokensPerChunk = maxTokens,
                    )
                }
                val active = engine ?: throw IllegalStateException("engine is not initialized")
                val started = System.currentTimeMillis()
                crashMarker?.writeText("voice=$voice speed=$speed chars=${text.length}")
                val audio = try {
                    active.synthesize(text, speed)
                } finally {
                    crashMarker?.delete()
                }
                val outDir = File(context.filesDir, "nara/audio").apply { mkdirs() }
                outDir.listFiles()?.sortedBy { it.lastModified() }?.take(maxOf(0, (outDir.listFiles()?.size ?: 0) - 40))?.forEach { it.delete() }
                val file = File(outDir, "speech_${System.currentTimeMillis()}.wav")
                WavWriter.write(audio, active.sampleRate, file)
                val payload = mapOf(
                    "path" to file.absolutePath,
                    "durationMs" to (audio.size * 1000L / active.sampleRate),
                    "elapsedMs" to (System.currentTimeMillis() - started),
                    "phonemes" to active.phonemes(text),
                    "peaks" to peaks(audio, 160),
                )
                main.post { result.success(payload) }
            } catch (e: OutOfMemoryError) {
                lastError = "synthesize: OutOfMemoryError - retrying with smaller chunks"
                Log.e(TAG, "out of memory during synthesis, retrying smaller", e)
                val retried = retrySmaller(text, speed, voice)
                if (retried != null) {
                    main.post { result.success(retried) }
                } else {
                    engine?.close()
                    engine = null
                    main.post { result.error("nara_oom", "not enough memory: try shorter text", null) }
                }
            } catch (e: Throwable) {
                lastError = "synthesize: ${e.javaClass.simpleName}: ${e.message}"
                Log.e(TAG, "synthesis failed", e)
                val where = e.stackTrace.take(4).joinToString(" | ") { "${it.className}.${it.methodName}:${it.lineNumber}" }
                main.post {
                    result.error("nara_synth", "${e.javaClass.name}: ${e.message}", where)
                }
            }
        }
    }

    /** Halves the chunk size and retries once; returns the payload or null. */
    private fun retrySmaller(text: String, speed: Float, voice: String?): Map<String, Any>? {
        val active = engine ?: return null
        val smaller = (active.maxTokensPerChunk / 2).coerceAtLeast(24)
        if (smaller == active.maxTokensPerChunk) return null
        Log.i(TAG, "retrying synthesis with maxTokens=$smaller")
        engine?.close()
        engine = null
        return try {
            val rebuilt = NaraEngine(
                store().dir(voice ?: active.voiceId), active.voiceId, phonemizer(), threads,
                normalizeNumbers = normalizeNumbers, maxTokensPerChunk = smaller,
            )
            engine = rebuilt
            maxTokens = smaller
            val started = System.currentTimeMillis()
            val audio = rebuilt.synthesize(text, speed)
            val outDir = File(context.filesDir, "nara/audio").apply { mkdirs() }
            val file = File(outDir, "speech_${System.currentTimeMillis()}.wav")
            dev.amkyaw.nara.core.WavWriter.write(audio, rebuilt.sampleRate, file)
            mapOf(
                "path" to file.absolutePath,
                "durationMs" to (audio.size * 1000L / rebuilt.sampleRate),
                "elapsedMs" to (System.currentTimeMillis() - started),
                "phonemes" to rebuilt.phonemes(text),
                "peaks" to peaks(audio, 160),
                "retriedWith" to smaller,
            )
        } catch (e: Throwable) {
            Log.e(TAG, "retry failed", e)
            null
        }
    }

    private fun peaks(samples: FloatArray, count: Int): List<Double> {
        if (samples.isEmpty()) return List(count) { 0.0 }
        val step = max(1, samples.size / count)
        return (0 until count).map { i ->
            val start = i * step
            val end = min(samples.size, start + step)
            var peak = 0f
            for (j in start until end) peak = max(peak, abs(samples[j]))
            peak.toDouble()
        }
    }

    private fun play(path: String): Boolean {
        stopPlayback()
        val media = MediaPlayer()
        media.setDataSource(path)
        media.setOnCompletionListener {
            channel.invokeMethod("playbackComplete", null)
        }
        media.prepare()
        media.start()
        player = media
        return true
    }

    private fun stopPlayback() {
        player?.let {
            try {
                if (it.isPlaying) it.stop()
            } catch (_: IllegalStateException) {
            }
            it.release()
        }
        player = null
    }

    private fun playbackStatus(): Map<String, Any> {
        val p = player ?: return mapOf("playing" to false, "positionMs" to 0, "durationMs" to 0)
        val playing = try { p.isPlaying } catch (_: IllegalStateException) { false }
        return mapOf(
            "playing" to playing,
            "positionMs" to (try { p.currentPosition } catch (_: IllegalStateException) { 0 }),
            "durationMs" to (try { p.duration } catch (_: IllegalStateException) { 0 }),
        )
    }
}
