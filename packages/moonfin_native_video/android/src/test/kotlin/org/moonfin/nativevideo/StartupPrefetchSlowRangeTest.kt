package org.moonfin.nativevideo

import android.net.Uri
import androidx.annotation.OptIn
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.DefaultHttpDataSource
import java.net.ServerSocket
import java.net.Socket
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.concurrent.thread
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

/** A range that times out is left to the player, never fetched to the end of the file. */
@OptIn(UnstableApi::class)
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [28], manifest = Config.NONE)
class StartupPrefetchSlowRangeTest {
    private val mb = 1024L * 1024
    private val total = 400 * mb
    private val stalledRange = 256L * 1024
    private val prefetchLengths = CopyOnWriteArrayList<Long>()
    private val stalled = AtomicBoolean()

    @Test
    fun aRangeThatTimesOutDoesNotHoldThePlayer() {
        val server = ServerSocket(0)
        thread(isDaemon = true) {
            while (true) {
                val socket = runCatching { server.accept() }.getOrNull() ?: break
                thread(isDaemon = true) { runCatching { socket.use(::serve) } }
            }
        }
        try {
            val url = "http://127.0.0.1:${server.localPort}/Videos/slow/stream?Static=true&MediaSourceId=slow"
            StartupPrefetch.prefetch(RuntimeEnvironment.getApplication(), url, "prefetch", 8_000_000)
            Thread.sleep(1_000)

            val played = CountDownLatch(1)
            thread(isDaemon = true) {
                val upstream = DefaultHttpDataSource.Factory().setUserAgent("player")
                val player = StartupPrefetch.wrap(Uri.parse(url), upstream).createDataSource()
                player.open(DataSpec(Uri.parse(url)))
                val buffer = ByteArray(64 * 1024)
                var read = 0L
                while (read < 20 * mb) read += player.read(buffer, 0, buffer.size)
                player.close()
                played.countDown()
            }

            assertTrue("the player never got past the slow range", played.await(20, TimeUnit.SECONDS))
            assertTrue(stalled.get())
            assertEquals(emptyList<Long>(), prefetchLengths.filter { it > mb })
        } finally {
            server.close()
        }
    }

    private fun serve(socket: Socket) {
        val headers = generateSequence(socket.getInputStream().bufferedReader()::readLine)
            .takeWhile(String::isNotEmpty).toList()
        fun header(name: String) = headers.firstOrNull { it.startsWith("$name:", ignoreCase = true) }
            ?.substringAfter(':')?.trim()
        val (from, to) = (header("Range") ?: "bytes=0-").removePrefix("bytes=").split("-")
            .let { it[0].toLong() to (it[1].toLongOrNull() ?: (total - 1)) }
        val length = to - from + 1
        if (header("User-Agent") == "prefetch") {
            prefetchLengths += length
            // Past the prefetch's own timeout.
            if (from == stalledRange && stalled.compareAndSet(false, true)) Thread.sleep(6_000)
        }
        val out = socket.getOutputStream()
        out.write(
            (
                "HTTP/1.1 206 Partial Content\r\nContent-Range: bytes $from-$to/$total\r\n" +
                    "Content-Length: $length\r\nConnection: close\r\n\r\n"
                ).toByteArray(),
        )
        val block = ByteArray(256 * 1024)
        var left = length
        while (left > 0) {
            val count = minOf(left, block.size.toLong()).toInt()
            out.write(block, 0, count)
            left -= count
            // A fast line, not an instant one.
            if (length > mb) Thread.sleep(10)
        }
        out.flush()
    }
}
