package dev.amkyaw.nara

import dev.amkyaw.nara.core.NaraEngine
import dev.amkyaw.nara.core.NaraRules
import dev.amkyaw.nara.core.WavWriter
import org.junit.jupiter.api.Assumptions.assumeTrue
import java.io.File
import kotlin.math.abs
import kotlin.math.sqrt
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/** Runs the real ONNX graphs; skipped when the voice pack is not installed locally. */
class EngineSmokeTest {

    private val voicesDir = File(System.getProperty("nara.voices") ?: "${System.getProperty("user.home")}/.nara/voices")

    private fun engine(voice: String = "shoon"): NaraEngine {
        assumeTrue(File(voicesDir, "$voice/encoder.onnx").isFile, "voice '$voice' not installed")
        val phonemizer = NaraRules.load { name ->
            javaClass.getResourceAsStream("/nara/$name")!!.readBytes()
        }
        return NaraEngine(File(voicesDir, voice), voice, phonemizer, threads = 4)
    }

    @Test
    fun synthesizesBurmeseSpeech() {
        engine().use { tts ->
            val text = "မင်္ဂလာပါ။ ဒီအသံက နားထောင်ကောင်းပါတယ်။"
            val audio = tts.synthesize(text)
            val seconds = audio.size.toDouble() / tts.sampleRate
            println("audio ${audio.size} samples = ${"%.2f".format(seconds)}s")
            assertTrue(seconds in 1.5..12.0, "unexpected duration $seconds")
            val rms = sqrt(audio.map { it * it }.average())
            assertTrue(rms > 0.02, "audio is silent (rms=$rms)")
            assertTrue(audio.all { abs(it) <= 1f })
            val out = File("build/verify-output/burmese.wav")
            WavWriter.write(audio, tts.sampleRate, out)
            assertEquals(44 + audio.size * 2L, out.length())
        }
    }

    @Test
    fun speedControlShortensAudio() {
        engine().use { tts ->
            val text = "မြန်မာစာသားကို အသံအဖြစ် ပြောင်းလဲပေးပါတယ်။"
            val normal = tts.synthesize(text, 1.0f).size
            val fast = tts.synthesize(text, 1.4f).size
            println("normal=$normal fast=$fast")
            assertTrue(fast < normal, "faster speech should be shorter")
        }
    }

    @Test
    fun splitsLongTextIntoPieces() {
        val pieces = NaraEngine.splitSpeech("ပထမစာကြောင်း။ ဒုတိယစာကြောင်း။ စာပိုဒ်တစ်ခုလုံး။")
        assertEquals(1, pieces.size)
        assertTrue(pieces.all { it.length <= NaraEngine.MAX_PIECES })
    }
}
