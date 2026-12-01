package dev.amkyaw.nara.core

import java.io.File
import java.io.OutputStream
import kotlin.math.roundToInt

/** 16-bit mono PCM WAV writer. */
object WavWriter {

    fun write(samples: FloatArray, sampleRate: Int, file: File) {
        file.parentFile?.mkdirs()
        file.outputStream().buffered().use { write(samples, sampleRate, it) }
    }

    /** Reads a 16-bit PCM WAV produced by [write]; returns samples and rate. */
    fun read(file: File): Pair<FloatArray, Int> {
        val bytes = file.readBytes()
        require(bytes.size > 44) { "not a wav file" }
        var offset = 12
        var rate = 24000
        var dataStart = -1
        var dataLength = 0
        while (offset + 8 <= bytes.size) {
            val id = String(bytes, offset, 4, Charsets.US_ASCII)
            val size = (bytes[offset + 4].toInt() and 0xFF) or
                ((bytes[offset + 5].toInt() and 0xFF) shl 8) or
                ((bytes[offset + 6].toInt() and 0xFF) shl 16) or
                ((bytes[offset + 7].toInt() and 0xFF) shl 24)
            if (id == "fmt ") {
                rate = (bytes[offset + 12].toInt() and 0xFF) or
                    ((bytes[offset + 13].toInt() and 0xFF) shl 8) or
                    ((bytes[offset + 14].toInt() and 0xFF) shl 16) or
                    ((bytes[offset + 15].toInt() and 0xFF) shl 24)
            } else if (id == "data") {
                dataStart = offset + 8
                dataLength = minOf(size, bytes.size - dataStart)
                break
            }
            offset += 8 + size + (size and 1)
        }
        require(dataStart > 0) { "no data chunk" }
        val count = dataLength / 2
        val out = FloatArray(count)
        for (i in 0 until count) {
            val lo = bytes[dataStart + i * 2].toInt() and 0xFF
            val hi = bytes[dataStart + i * 2 + 1].toInt()
            out[i] = ((hi shl 8) or lo).toShort() / 32768f
        }
        return out to rate
    }

    fun write(samples: FloatArray, sampleRate: Int, out: OutputStream) {
        val dataSize = samples.size * 2
        val header = ByteArray(44)
        fun putInt(offset: Int, value: Int) {
            header[offset] = (value and 0xFF).toByte()
            header[offset + 1] = ((value shr 8) and 0xFF).toByte()
            header[offset + 2] = ((value shr 16) and 0xFF).toByte()
            header[offset + 3] = ((value shr 24) and 0xFF).toByte()
        }
        fun putShort(offset: Int, value: Int) {
            header[offset] = (value and 0xFF).toByte()
            header[offset + 1] = ((value shr 8) and 0xFF).toByte()
        }
        "RIFF".forEachIndexed { i, c -> header[i] = c.code.toByte() }
        putInt(4, 36 + dataSize)
        "WAVE".forEachIndexed { i, c -> header[8 + i] = c.code.toByte() }
        "fmt ".forEachIndexed { i, c -> header[12 + i] = c.code.toByte() }
        putInt(16, 16)
        putShort(20, 1)
        putShort(22, 1)
        putInt(24, sampleRate)
        putInt(28, sampleRate * 2)
        putShort(32, 2)
        putShort(34, 16)
        "data".forEachIndexed { i, c -> header[36 + i] = c.code.toByte() }
        putInt(40, dataSize)
        out.write(header)

        val buffer = ByteArray(8192)
        var index = 0
        while (index < samples.size) {
            var b = 0
            while (b < buffer.size && index < samples.size) {
                val value = (samples[index].coerceIn(-1f, 1f) * 32767f).roundToInt()
                buffer[b++] = (value and 0xFF).toByte()
                buffer[b++] = ((value shr 8) and 0xFF).toByte()
                index++
            }
            out.write(buffer, 0, b)
        }
        out.flush()
    }
}
