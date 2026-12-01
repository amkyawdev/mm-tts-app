package dev.amkyaw.nara

import dev.amkyaw.nara.core.Mp3Encoder
import dev.amkyaw.nara.core.WavWriter
import java.io.File
import kotlin.math.PI
import kotlin.math.sin
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class Mp3EncoderTest {

    private fun tone(seconds: Double, hz: Double = 440.0, rate: Int = 24000): FloatArray =
        FloatArray((seconds * rate).toInt()) { (sin(2 * PI * hz * it / rate) * 0.3).toFloat() }

    @Test
    fun encodesMonoToneToMpegFrames() {
        val mp3 = Mp3Encoder.encode(tone(1.0), 24000, 128)
        assertTrue(mp3.size > 8_000, "suspiciously small mp3: ${mp3.size}")
        assertEquals(0xFF, mp3[0].toInt() and 0xFF, "mp3 must start with a frame sync")
        assertEquals(0xE0, mp3[1].toInt() and 0xE0, "invalid frame sync bits")
        println("mp3 bytes=${mp3.size}")
    }

    @Test
    fun roundTripsThroughWavReader() {
        val file = File("build/verify-output/mp3-source.wav")
        WavWriter.write(tone(0.5), 24000, file)
        val (samples, rate) = WavWriter.read(file)
        assertEquals(24000, rate)
        assertEquals(12000, samples.size)
        val mp3 = Mp3Encoder.encodeWav(file)
        assertTrue(mp3.size > 1_000)
        println("wav=${file.length()}B mp3=${mp3.size}B")
    }
}
