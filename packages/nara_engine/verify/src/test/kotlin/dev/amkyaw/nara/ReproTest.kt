package dev.amkyaw.nara

import dev.amkyaw.nara.core.NaraEngine
import dev.amkyaw.nara.core.NaraRules
import dev.amkyaw.nara.core.Phonemizer
import org.junit.jupiter.api.Assumptions.assumeTrue
import java.io.File
import kotlin.test.Test

class ReproTest {

    private val phonemizer: Phonemizer = NaraRules.load { name ->
        javaClass.getResourceAsStream("/nara/$name")!!.readBytes()
    }

    private val samples = listOf(
        "ဒီဇာတ်ကားကြီးက စာတန်းမဲ့ ပထမစာတန်းကြီး · အဖြစ်အပျက်များ ဖြစ်ပွားပြီး ၁၅ နှစ်ကျော်အကြား။",
        "ဒီဇာတ်ကားကြီးက စာတန်းမဲ့ ပထမစာတန်းကြီး",
        "·",
        "pg",
        "Pg",
        "၁၅ နှစ်ကျော်အကြား။",
        "လျှို့ဝှက်ချက် (၂) — ပြီးဆုံး…",
        "—",
        "…",
        "“quote”",
        "က",
        "ကျွန်တော် 100% သေချာတယ်!",
        "1234567890",
        "A",
        "-",
    )

    @Test
    fun phonemizeAdversarial() {
        for (text in samples) {
            try {
                val p = phonemizer.phonemes(text)
                println("OK   [${text.take(24)}] -> ${p.take(60)}")
            } catch (e: Throwable) {
                println("FAIL [${text.take(24)}] -> ${e.javaClass.name}: ${e.message}")
            }
        }
    }

    @Test
    fun synthesizeScreenshotCue() {
        val dir = File(System.getProperty("nara.voices") ?: "${System.getProperty("user.home")}/.nara/voices")
        assumeTrue(File(dir, "shoon/encoder.onnx").isFile, "voice not installed")
        val tts = NaraEngine(File(dir, "shoon"), "shoon", phonemizer, threads = 4)
        tts.use {
            for (text in samples) {
                try {
                    val audio = it.synthesize(text)
                    println("SYN OK   [${text.take(24)}] ${audio.size} samples")
                } catch (e: Throwable) {
                    println("SYN FAIL [${text.take(24)}] -> ${e.javaClass.name}: ${e.message}")
                }
            }
        }
    }
}
