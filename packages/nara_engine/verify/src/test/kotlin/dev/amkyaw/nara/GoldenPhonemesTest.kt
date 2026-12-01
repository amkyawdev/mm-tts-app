package dev.amkyaw.nara

import dev.amkyaw.nara.core.Json
import dev.amkyaw.nara.core.JsonParser
import dev.amkyaw.nara.core.NaraRules
import dev.amkyaw.nara.core.Phonemizer
import kotlin.test.Test
import kotlin.test.assertEquals

/** The Kotlin frontend must reproduce the Python reference phonemes exactly. */
class GoldenPhonemesTest {

    private val phonemizer: Phonemizer = NaraRules.load { name ->
        javaClass.getResourceAsStream("/nara/$name")!!.readBytes()
    }

    private fun golden(): Map<String, String> {
        val text = javaClass.getResourceAsStream("/golden_phonemes.json")!!.readBytes().toString(Charsets.UTF_8)
        val root = JsonParser.parse(text) as Json.Obj
        return root.map.mapValues { it.value.asString }
    }

    @Test
    fun matchesReferenceFrontend() {
        val mismatches = ArrayList<String>()
        for ((input, expected) in golden()) {
            val actual = phonemizer.phonemes(input)
            if (actual != expected) {
                mismatches.add("input   : $input\n expected: $expected\n actual  : $actual")
            }
        }
        if (mismatches.isNotEmpty()) {
            println(mismatches.joinToString("\n\n"))
        }
        assertEquals(0, mismatches.size, "${mismatches.size} of ${golden().size} sentences differ")
    }

    @Test
    fun handlesNumbersAndEnglish() {
        assertEquals(true, phonemizer.phonemes("၁၂၃၄၅").isNotBlank())
        // the reference frontend spreads English phonemes into single-symbol tokens
        val english = phonemizer.phonemes("Hello world").split(" ")
        assertEquals(true, english.contains("ə"))
        assertEquals(true, english.contains("ˈ"))
        assertEquals("", phonemizer.phonemes("   "))
    }
}
