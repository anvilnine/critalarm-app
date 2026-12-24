package app.critalarm.sound

import android.media.AudioFormat
import android.media.MediaFormat
import kotlin.math.roundToInt

/** Frames [start] up to, not including, [end]. */
data class FrameSpan(val start: Int, val end: Int) {
    val count: Int get() = end - start
}

/**
 * The sums behind [PcmDecoder], kept apart so they run in plain JVM tests.
 */
object PcmMath {
    /** A sample quieter than this, -50 dB of full scale, counts as silence. */
    const val SILENCE_LEVEL = 104

    /**
     * The most silence, both ends of a sound added together, that is taken
     * for padding. The bundled sounds that carry padding have 110 to 150 ms
     * of it. The shortest rest a bundled sound ends on is 200 ms.
     */
    const val MAX_PAD_MS = 170

    /** Silence left at each end of a trimmed sound, so the wrap makes no click. */
    const val PAD_KEPT_MS = 1

    /**
     * The part of a bundled sound to loop: [frames] frames of interleaved
     * [samples] less the silent padding at its two ends.
     *
     * Some bundled files open and close with a little digital silence, which
     * an encoder needs and a loop does not: played end to end it is a hole in
     * the sound at every wrap. That padding is cut here, down to
     * [PAD_KEPT_MS] an end. The wrap then runs through the file's own
     * near-silent samples, so the cut adds no step and needs no crossfade.
     *
     * Silence longer than [MAX_PAD_MS] in all is a rest the sound was written
     * with, such as the half second between two sirens. Cutting it would
     * break the beat, so that sound is kept whole. So is a sound with no
     * padding, and one that is silent throughout.
     */
    fun loopSpan(samples: ShortArray, frames: Int, channels: Int, sampleRate: Int): FrameSpan {
        val whole = FrameSpan(0, maxOf(0, frames))
        if (frames <= 0 || channels <= 0 || sampleRate <= 0 || samples.size < frames * channels) return whole
        var first = 0
        while (first < frames && isSilent(samples, first, channels)) first += 1
        if (first == frames) return whole
        var last = frames - 1
        while (last > first && isSilent(samples, last, channels)) last -= 1
        val silent = first + (frames - 1 - last)
        if (silent.toLong() * 1000 > MAX_PAD_MS.toLong() * sampleRate) return whole
        val kept = maxOf(1, sampleRate * PAD_KEPT_MS / 1000)
        return FrameSpan(maxOf(0, first - kept), minOf(frames, last + 1 + kept))
    }

    private fun isSilent(samples: ShortArray, frame: Int, channels: Int): Boolean {
        for (c in 0 until channels) {
            val value = samples[frame * channels + c].toInt()
            if (value >= SILENCE_LEVEL || value <= -SILENCE_LEVEL) return false
        }
        return true
    }

    /**
     * Frames in [durationUs] at [sampleRate], rounded to the nearest frame.
     *
     * For Ogg Opus the extractor reports the duration from the last granule
     * position less the pre-skip, cut to whole microseconds. A frame at 48 kHz
     * is about 20.8 µs, so rounding gets the exact count back.
     */
    fun framesForDurationUs(durationUs: Long, sampleRate: Int): Int {
        if (durationUs <= 0 || sampleRate <= 0) return 0
        return ((durationUs * sampleRate + 500_000L) / 1_000_000L).toInt()
    }

    /**
     * How many of [decodedFrames] to keep when the container says the sound
     * is [expectedFrames] long.
     *
     * Android's Opus decoder drops the pre-skip at the start but never trims
     * the padded last packet, so a decode runs up to one Opus frame long. Only
     * a tail shorter than [maxTrimFrames] is cut, so a bad duration can never
     * eat real audio. A decode that came out short is kept as it is.
     */
    fun trimmedFrames(decodedFrames: Int, expectedFrames: Int, maxTrimFrames: Int): Int {
        if (expectedFrames <= 0 || expectedFrames >= decodedFrames) return decodedFrames
        if (decodedFrames - expectedFrames > maxTrimFrames) return decodedFrames
        return expectedFrames
    }

    /** The most of a tail [trimmedFrames] may cut: 40 ms, two Opus frames. */
    fun maxTrimFrames(sampleRate: Int): Int = sampleRate / 25

    /** Channels the alarm plays: mono and stereo stay, anything wider is folded to mono. */
    fun outputChannels(decodedChannels: Int): Int = if (decodedChannels == 2) 2 else 1

    /** One float sample, -1 to 1, as 16-bit PCM. Out-of-range input is clipped. */
    fun floatToPcm16(sample: Float): Short =
        (sample.coerceIn(-1f, 1f) * Short.MAX_VALUE).roundToInt().toShort()

    /**
     * Copies [frameCount] frames of interleaved [input] (with [inChannels]
     * channels) into [out] at [outOffset], as [outputChannels] of
     * [inChannels]. Returns the number of shorts written.
     */
    fun mixInto(
        input: ShortArray,
        frameCount: Int,
        inChannels: Int,
        out: ShortArray,
        outOffset: Int,
    ): Int {
        val outChannels = outputChannels(inChannels)
        if (outChannels == inChannels) {
            System.arraycopy(input, 0, out, outOffset, frameCount * inChannels)
            return frameCount * inChannels
        }
        for (frame in 0 until frameCount) {
            var sum = 0
            for (c in 0 until inChannels) sum += input[frame * inChannels + c]
            out[outOffset + frame] = (sum / inChannels).toShort()
        }
        return frameCount
    }

    /** The PCM encoding a format states, or null when it states none. */
    fun encodingOf(format: MediaFormat): Int? =
        if (format.containsKey(MediaFormat.KEY_PCM_ENCODING)) format.getInteger(MediaFormat.KEY_PCM_ENCODING) else null

    /**
     * Bytes per sample for a decoder's [encoding], or null for one the alarm
     * does not read. No stated encoding means 16-bit, the MediaCodec default.
     * 8-bit, 24-bit packed and 32-bit integer output are refused rather than
     * read as 16-bit, which would play noise at the wrong length.
     */
    fun bytesPerSample(encoding: Int?): Int? = when (encoding) {
        null, AudioFormat.ENCODING_PCM_16BIT -> 2
        AudioFormat.ENCODING_PCM_FLOAT -> 4
        else -> null
    }

    /**
     * The new size of a sample buffer of [current] shorts that must hold
     * [needed], never past [max]. Doubles to keep copies rare, starting at
     * 64 K. Null when [needed] is over [max]: the sound is too long to hold.
     */
    fun grownCapacity(current: Int, needed: Int, max: Int): Int? {
        if (needed > max) return null
        if (needed <= current) return current
        val doubled = if (current > max / 2) max else current * 2
        return minOf(max, maxOf(needed, doubled, 1 shl 16))
    }

    /**
     * Why a decode should be given up on at [nowMs], or null to go on:
     * `stalled` when no output has come for [noOutputMs] since
     * [lastOutputAtMs], `too_slow` when the whole decode has run [totalMs]
     * since [startedAtMs] even though output keeps coming.
     */
    fun decodeGiveUp(nowMs: Long, startedAtMs: Long, lastOutputAtMs: Long, noOutputMs: Long, totalMs: Long): String? =
        when {
            nowMs - lastOutputAtMs > noOutputMs -> "stalled"
            nowMs - startedAtMs > totalMs -> "too_slow"
            else -> null
        }
}
