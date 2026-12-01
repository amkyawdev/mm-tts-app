package javax.sound.sampled

/**
 * Minimal stand-in for `javax.sound.sampled.AudioFormat`, which Android does not
 * ship. jump3r (the pure-Java LAME port used for MP3 export) only touches these
 * five accessors, so this is enough to run it on Android.
 */
class AudioFormat(
    private val sampleRate: Float,
    private val sampleSizeInBits: Int,
    private val channels: Int,
    private val signed: Boolean,
    private val bigEndian: Boolean,
) {
    class Encoding(val name: String) {
        override fun equals(other: Any?): Boolean = other is Encoding && other.name == name
        override fun hashCode(): Int = name.hashCode()
        override fun toString(): String = name

        companion object {
            @JvmField val PCM_SIGNED = Encoding("PCM_SIGNED")
            @JvmField val PCM_UNSIGNED = Encoding("PCM_UNSIGNED")
        }
    }

    fun getEncoding(): Encoding = if (signed) Encoding.PCM_SIGNED else Encoding.PCM_UNSIGNED

    fun getSampleRate(): Float = sampleRate

    fun getSampleSizeInBits(): Int = sampleSizeInBits

    fun getChannels(): Int = channels

    fun isBigEndian(): Boolean = bigEndian

    fun getFrameSize(): Int = channels * (sampleSizeInBits / 8)
}
