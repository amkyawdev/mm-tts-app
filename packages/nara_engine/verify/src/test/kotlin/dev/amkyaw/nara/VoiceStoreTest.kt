package dev.amkyaw.nara

import dev.amkyaw.nara.core.NaraVoice
import dev.amkyaw.nara.core.VoiceStore
import org.junit.jupiter.api.Assumptions.assumeTrue
import java.io.File
import java.net.URI
import java.nio.file.Files
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/**
 * Downloads a real voice pack through [VoiceStore] (the code shipped in the APK).
 * Hugging Face answers 302 for the graphs and 307 + a relative Location for
 * voice.json, so this exercises the redirect handling end to end.
 */
class VoiceStoreTest {

    private fun online(): Boolean = try {
        URI("https://huggingface.co").toURL().openConnection().apply {
            connectTimeout = 5_000
            (this as java.net.HttpURLConnection).responseCode
        }
        true
    } catch (e: Exception) {
        false
    }

    @Test
    fun downloadsAndValidatesVoicePack() {
        assumeTrue(online(), "no network access")
        val dir = Files.createTempDirectory("nara-voices").toFile()
        try {
            val store = VoiceStore(dir)
            val files = ArrayList<String>()
            var lastTotal = -1L
            store.ensure("shoon") { file, done, total ->
                if (files.lastOrNull() != file) files.add(file)
                lastTotal = total
                assertTrue(done >= 0)
            }
            assertTrue(store.isReady("shoon"), "voice pack incomplete")
            assertEquals(listOf("encoder.onnx", "decoder.onnx", "voice.json"), files)
            assertEquals(78_268_090L, File(dir, "shoon/encoder.onnx").length())
            assertEquals(111_686_677L, File(dir, "shoon/decoder.onnx").length())
            val voice = NaraVoice.fromJson("shoon", File(dir, "shoon/voice.json").readText())
            assertEquals(178, voice.vocab.size)
            assertEquals(24_000, voice.sampleRate)
            println("voice pack downloaded and parsed, last content-length=$lastTotal")
        } finally {
            dir.deleteRecursively()
        }
    }
}
