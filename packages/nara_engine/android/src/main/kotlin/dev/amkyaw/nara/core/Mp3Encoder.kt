package dev.amkyaw.nara.core

import de.sciss.jump3r.lowlevel.LameEncoder
import javax.sound.sampled.AudioFormat
import java.io.ByteArrayOutputStream

/** 16-bit mono MP3 encoding through jump3r (pure-Java LAME port). */
object Mp3Encoder {

    fun encode(samples: FloatArray, sampleRate: Int, bitRateKbps: Int = 128): ByteArray {
        val format = AudioFormat(sampleRate.toFloat(), 16, 1, true, false)
        val encoder = LameEncoder(format, bitRateKbps, LameEncoder.CHANNEL_MODE_MONO, LameEncoder.QUALITY_HIGH, false)
        try {
            val pcm = ByteArray(samples.size * 2)
            for (i in samples.indices) {
                val v = (samples[i].coerceIn(-1f, 1f) * 32767f).toInt()
                pcm[i * 2] = (v and 0xFF).toByte()
                pcm[i * 2 + 1] = ((v shr 8) and 0xFF).toByte()
            }
            val out = ByteArrayOutputStream(samples.size / 4 + 8192)
            val block = ByteArray(encoder.pcmBufferSize)
            var offset = 0
            while (offset < pcm.size) {
                val length = minOf(block.size, pcm.size - offset)
                val written = encoder.encodeBuffer(pcm, offset, length, block)
                if (written > 0) out.write(block, 0, written)
                offset += length
            }
            val tail = encoder.encodeBuffer(byteArrayOf(), 0, 0, block)
            if (tail > 0) out.write(block, 0, tail)
            return out.toByteArray()
        } finally {
            encoder.close()
        }
    }

    fun encodeWav(wav: java.io.File, sampleRate: Int = 24000, bitRateKbps: Int = 128): ByteArray =
        encode(WavWriter.read(wav).first, sampleRate, bitRateKbps)
}
