package app.critalarm.sound

import org.junit.Assert.assertArrayEquals
import android.media.AudioFormat
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class PcmMathTest {
    @Test
    fun opusDurationGivesBackTheExactFrameCount() {
        // classic_siren.ogg: 768000 valid frames at 48 kHz.
        assertEquals(768_000, PcmMath.framesForDurationUs(16_000_000L, 48_000))
        // 96648 frames is 2013500 µs exactly; 96647 frames is 2013479.1 µs, cut to 2013479.
        assertEquals(96_648, PcmMath.framesForDurationUs(2_013_500L, 48_000))
        assertEquals(96_647, PcmMath.framesForDurationUs(2_013_479L, 48_000))
        assertEquals(0, PcmMath.framesForDurationUs(0L, 48_000))
    }

    @Test
    fun theOpusTailPaddingIsCut() {
        // 768000 valid + 648 remainder, the shipped files' worst case.
        assertEquals(768_000, PcmMath.trimmedFrames(768_648, 768_000, PcmMath.maxTrimFrames(48_000)))
    }

    @Test
    fun aDurationFarShorterThanTheDecodeIsIgnored() {
        assertEquals(768_648, PcmMath.trimmedFrames(768_648, 700_000, PcmMath.maxTrimFrames(48_000)))
    }

    @Test
    fun aShortDecodeIsNeverPadded() {
        assertEquals(767_000, PcmMath.trimmedFrames(767_000, 768_000, 1920))
        assertEquals(767_000, PcmMath.trimmedFrames(767_000, 0, 1920))
    }

    @Test
    fun maxTrimIsFortyMilliseconds() {
        assertEquals(1920, PcmMath.maxTrimFrames(48_000))
    }

    @Test
    fun floatSamplesAreScaledAndClipped() {
        assertEquals(Short.MAX_VALUE, PcmMath.floatToPcm16(1f))
        assertEquals(Short.MAX_VALUE, PcmMath.floatToPcm16(2f))
        assertEquals((-Short.MAX_VALUE).toShort(), PcmMath.floatToPcm16(-1.5f))
        assertEquals(0.toShort(), PcmMath.floatToPcm16(0f))
    }

    @Test
    fun monoAndStereoPassThrough() {
        val stereo = shortArrayOf(1, 2, 3, 4)
        val out = ShortArray(4)
        assertEquals(4, PcmMath.mixInto(stereo, 2, 2, out, 0))
        assertArrayEquals(stereo, out)
        val mono = ShortArray(3)
        assertEquals(2, PcmMath.mixInto(shortArrayOf(7, 8), 2, 1, mono, 1))
        assertArrayEquals(shortArrayOf(0, 7, 8), mono)
    }

    @Test
    fun widerThanStereoIsFoldedToMono() {
        val sixChannels = shortArrayOf(6, 6, 6, 0, 0, 0, 12, 12, 12, 12, 12, 12)
        val out = ShortArray(2)
        assertEquals(2, PcmMath.mixInto(sixChannels, 2, 6, out, 0))
        assertArrayEquals(shortArrayOf(3, 12), out)
    }

    @Test
    fun onlySixteenBitAndFloatAreRead() {
        assertEquals(2, PcmMath.bytesPerSample(null))
        assertEquals(2, PcmMath.bytesPerSample(AudioFormat.ENCODING_PCM_16BIT))
        assertEquals(4, PcmMath.bytesPerSample(AudioFormat.ENCODING_PCM_FLOAT))
        assertNull(PcmMath.bytesPerSample(AudioFormat.ENCODING_PCM_8BIT))
        assertNull(PcmMath.bytesPerSample(AudioFormat.ENCODING_PCM_24BIT_PACKED))
        assertNull(PcmMath.bytesPerSample(AudioFormat.ENCODING_PCM_32BIT))
    }

    @Test
    fun theBufferNeverGrowsPastTheCap() {
        val max = 48_000 * 2 * 90
        // The old growth doubled 8.4M to 16.7M shorts, past the cap.
        assertEquals(max, PcmMath.grownCapacity(8_388_608, 8_388_609, max))
        assertNull(PcmMath.grownCapacity(max, max + 1, max))
        assertEquals(max, PcmMath.grownCapacity(5_000_000, max, max))
    }

    @Test
    fun theBufferStartsAt64kAndDoubles() {
        assertEquals(65_536, PcmMath.grownCapacity(0, 1_920, 1_000_000))
        assertEquals(131_072, PcmMath.grownCapacity(65_536, 66_000, 1_000_000))
        assertEquals(500_000, PcmMath.grownCapacity(131_072, 500_000, 1_000_000))
        assertEquals(100, PcmMath.grownCapacity(100, 50, 1_000_000))
    }

    @Test
    fun aDecodeThatKeepsProducingIsNotStalled() {
        // 4 s in, output 100 ms ago: over the old 2.5 s total, still fine.
        assertNull(PcmMath.decodeGiveUp(4_000, 0, 3_900, 2_500, 10_000))
    }

    @Test
    fun noOutputFor2500MsIsAStall() {
        assertEquals("stalled", PcmMath.decodeGiveUp(2_501, 0, 0, 2_500, 10_000))
        assertNull(PcmMath.decodeGiveUp(2_500, 0, 0, 2_500, 10_000))
    }

    @Test
    fun tenSecondsInAllIsTooSlow() {
        assertEquals("too_slow", PcmMath.decodeGiveUp(10_001, 0, 10_000, 2_500, 10_000))
    }

    /** [lead] silent frames, [loud] frames of a square wave, [tail] silent frames. */
    private fun padded(lead: Int, loud: Int, tail: Int): ShortArray =
        ShortArray(lead + loud + tail) { if (it in lead until lead + loud) (if (it % 2 == 0) 9_000 else -9_000) else 0 }

    @Test
    fun paddingAtBothEndsIsCutToAMillisecondEach() {
        // The emergency sounds: 60 ms of silence before and after, at 48 kHz.
        val pcm = padded(lead = 2_880, loud = 96_000, tail = 2_880)
        assertEquals(FrameSpan(2_880 - 48, 2_880 + 96_000 + 48), PcmMath.loopSpan(pcm, pcm.size, 1, 48_000))
    }

    @Test
    fun codecNoiseUnderTheSilenceLevelStillCountsAsPadding() {
        val pcm = padded(lead = 2_880, loud = 96_000, tail = 2_880)
        for (i in 0 until 2_880) pcm[i] = (if (i % 2 == 0) 100 else -100).toShort()
        assertEquals(2_880 - 48, PcmMath.loopSpan(pcm, pcm.size, 1, 48_000).start)
    }

    @Test
    fun aRestTheSoundEndsOnIsKept() {
        // The first six sounds: 100 ms in, then a 400 ms rest that is the
        // beat. Cut, two sirens would run into each other at every wrap.
        val pcm = padded(lead = 4_800, loud = 96_000, tail = 19_200)
        assertEquals(FrameSpan(0, pcm.size), PcmMath.loopSpan(pcm, pcm.size, 1, 48_000))
        // The shortest rest shipped: 100 ms and 99 ms.
        val marimba = padded(lead = 4_800, loud = 96_000, tail = 4_752)
        assertEquals(FrameSpan(0, marimba.size), PcmMath.loopSpan(marimba, marimba.size, 1, 48_000))
    }

    @Test
    fun aSoundWithNoPaddingOrNoSoundIsKeptWhole() {
        val clean = padded(lead = 0, loud = 48_000, tail = 0)
        assertEquals(FrameSpan(0, 48_000), PcmMath.loopSpan(clean, clean.size, 1, 48_000))
        assertEquals(FrameSpan(0, 48_000), PcmMath.loopSpan(ShortArray(48_000), 48_000, 1, 48_000))
        assertEquals(FrameSpan(0, 0), PcmMath.loopSpan(ShortArray(0), 0, 1, 48_000))
    }

    @Test
    fun onlyTheFramesTheDecoderFilledAreRead() {
        // The buffer is longer than the sound, and the slack is all zeros.
        val pcm = padded(lead = 480, loud = 4_800, tail = 480).copyOf(65_536)
        assertEquals(FrameSpan(480 - 48, 480 + 4_800 + 48), PcmMath.loopSpan(pcm, 5_760, 1, 48_000))
        // A frame count past the buffer is refused, not read.
        assertEquals(FrameSpan(0, 70_000), PcmMath.loopSpan(pcm, 70_000, 1, 48_000))
    }

    @Test
    fun aStereoFrameIsLoudWhenEitherSideIs() {
        // 4 silent frames, then the right side alone, then 4 silent frames.
        val pcm = ShortArray(2 * 1_008)
        for (frame in 4 until 1_004) pcm[frame * 2 + 1] = 9_000
        assertEquals(FrameSpan(3, 1_005), PcmMath.loopSpan(pcm, 1_008, 2, 1_000))
    }
}
