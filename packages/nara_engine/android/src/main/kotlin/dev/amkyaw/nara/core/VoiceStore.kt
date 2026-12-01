package dev.amkyaw.nara.core

import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URI

/** Downloads and validates voice packs from a Hugging Face repository. */
class VoiceStore(
    private val root: File,
    private val repo: String = DEFAULT_REPO,
    private val token: String? = null,
) {

    fun dir(voice: String): File = File(root, voice)

    fun isReady(voice: String): Boolean = FILES.all { File(dir(voice), it).isFile && File(dir(voice), it).length() > 0 }

    fun installed(): List<String> = VOICES.filter { isReady(it) }

    fun ensure(voice: String, onProgress: (file: String, done: Long, total: Long) -> Unit = { _, _, _ -> }) {
        require(voice in VOICES) { "unknown voice '$voice'" }
        val folder = dir(voice)
        folder.mkdirs()
        for (name in FILES) {
            val target = File(folder, name)
            if (target.isFile && target.length() > 0) continue
            download("$base/onnx/$voice/$name", target, onProgress)
        }
    }

    fun delete(voice: String) {
        dir(voice).deleteRecursively()
    }

    private fun download(url: String, target: File, onProgress: (String, Long, Long) -> Unit) {
        val tmp = File(target.parentFile, target.name + ".part")
        var lastError: IOException? = null
        for (attempt in 0 until 3) {
            try {
                val connection = openFollowingRedirects(url)
                if (connection.responseCode !in 200..299) {
                    throw IOException("HTTP ${connection.responseCode} for ${target.name}")
                }
                val total = connection.contentLengthLong
                connection.inputStream.use { input ->
                    tmp.outputStream().buffered().use { output ->
                        val buffer = ByteArray(1 shl 16)
                        var done = 0L
                        while (true) {
                            val read = input.read(buffer)
                            if (read < 0) break
                            output.write(buffer, 0, read)
                            done += read
                            onProgress(target.name, done, total)
                        }
                    }
                }
                connection.disconnect()
                if (total > 0 && tmp.length() != total) throw IOException("incomplete ${target.name}")
                if (!tmp.renameTo(target)) throw IOException("cannot move ${target.name}")
                return
            } catch (e: IOException) {
                lastError = e
                tmp.delete()
            }
        }
        throw lastError ?: IOException("download failed")
    }

    /**
     * Hugging Face answers with 302 for large files and 307 (with a *relative*
     * Location) for small ones. HttpURLConnection only follows 301/302/303, so
     * redirects are resolved here instead of relying on the JDK.
     */
    private fun openFollowingRedirects(url: String): HttpURLConnection {
        val originHost = URI(url).host
        var current = URI(url)
        repeat(MAX_REDIRECTS) {
            val connection = (current.toURL().openConnection() as HttpURLConnection).apply {
                instanceFollowRedirects = false
                connectTimeout = 20_000
                readTimeout = 60_000
                setRequestProperty("User-Agent", "nara-android/1.0")
                if (!token.isNullOrBlank() && current.host == originHost) {
                    setRequestProperty("Authorization", "Bearer $token")
                }
            }
            val code = connection.responseCode
            if (code in 300..399) {
                val location = connection.getHeaderField("Location")
                connection.disconnect()
                if (location.isNullOrBlank()) throw IOException("HTTP $code without Location")
                current = current.resolve(location)
                return@repeat
            }
            return connection
        }
        throw IOException("too many redirects")
    }

    companion object {
        const val DEFAULT_REPO = "amkyawdev/nara-mini-v1-voices"
        private const val MAX_REDIRECTS = 6
        val VOICES = listOf("shoon", "thazin", "ko-banyar", "htet-myat")
        val LABELS = mapOf(
            "shoon" to "Shoon", "thazin" to "Thazin",
            "ko-banyar" to "Ko Banyar", "htet-myat" to "Htet Myat",
        )
        val FILES = listOf("encoder.onnx", "decoder.onnx", "voice.json")
    }

    private val base: String get() = "https://huggingface.co/$repo/resolve/main"
}
