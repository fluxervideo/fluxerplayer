package org.moonfin.nativevideo

import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Test

class Ac3SampleRatePolicyTest {

    private val auto = AudioPassthroughPolicy.fromWire("auto", emptySet())
    private val manual = AudioPassthroughPolicy.fromWire("manual", setOf("ac3", "eac3"))

    private fun format(mime: String, rate: Int, channels: Int = 2) = Format.Builder()
        .setSampleMimeType(mime)
        .setSampleRate(rate)
        .setChannelCount(channels)
        .build()

    @Test fun ac3At44100IsDecodedInEveryMode() {
        for (channels in listOf(2, 6)) {
            val track = format(MimeTypes.AUDIO_AC3, 44_100, channels)
            assertNull(auto.sinkFormatFor(track))
            assertNull(manual.sinkFormatFor(track))
        }
    }

    @Test fun theSettingSendsItWhereTheModeAllowsAc3() {
        val track = format(MimeTypes.AUDIO_AC3, 44_100)
        fun offered(mode: String, vararg codecs: String) =
            AudioPassthroughPolicy.fromWire(mode, codecs.toSet(), allowAc3At44100 = true)
                .sinkFormatFor(track)

        assertSame(track, offered("auto"))
        assertSame(track, offered("manual", "ac3"))
        assertNull(offered("manual", "eac3"))
        assertNull(offered("disabled"))
    }

    @Test fun everythingElseIsLeftToTheDeviceInAuto() {
        val tracks = listOf(
            format(MimeTypes.AUDIO_AC3, 48_000),
            format(MimeTypes.AUDIO_AC3, 48_000, 6),
            format(MimeTypes.AUDIO_AC3, Format.NO_VALUE, 6),
            format(MimeTypes.AUDIO_E_AC3, 48_000, 6),
            format(MimeTypes.AUDIO_E_AC3_JOC, 48_000, 6),
            format(MimeTypes.AUDIO_DTS_HD, 48_000, 8),
            format(MimeTypes.AUDIO_TRUEHD, 48_000, 8),
            format(MimeTypes.AUDIO_AAC, 44_100),
        )
        for (track in tracks) assertSame(track, auto.sinkFormatFor(track))
    }

    @Test fun ac3At48000StaysBitstreamedWhenAllowedByHand() {
        val track = format(MimeTypes.AUDIO_AC3, 48_000, 6)
        assertSame(track, manual.sinkFormatFor(track))
    }
}
