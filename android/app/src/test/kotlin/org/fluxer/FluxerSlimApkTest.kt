package org.fluxer

import java.io.File
import java.io.RandomAccessFile
import java.util.zip.CRC32
import java.util.zip.ZipEntry
import java.util.zip.ZipFile
import java.util.zip.ZipOutputStream
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class FluxerSlimApkTest {
    @get:Rule val dir = TemporaryFolder()

    private fun apk(files: Map<String, ByteArray>, stored: Set<String>): File {
        val file = dir.newFile()
        ZipOutputStream(file.outputStream()).use { zip ->
            for ((name, data) in files) {
                val entry = ZipEntry(name)
                if (name in stored) {
                    entry.method = ZipEntry.STORED
                    entry.size = data.size.toLong()
                    entry.crc = CRC32().apply { update(data) }.value
                }
                zip.putNextEntry(entry)
                zip.write(data)
                zip.closeEntry()
            }
        }
        return file
    }

    /** Dónde empiezan los datos de [name], leyendo el zip a mano. */
    private fun start(file: File, name: String): Long = RandomAccessFile(file, "r").use { raf ->
        val bytes = ByteArray(raf.length().toInt()).also(raf::readFully)
        fun u16(at: Int) = (bytes[at].toInt() and 255) or ((bytes[at + 1].toInt() and 255) shl 8)
        var at = 0
        while (at < bytes.size - 30) {
            if (bytes[at] == 'P'.code.toByte() && bytes[at + 1] == 'K'.code.toByte() && u16(at + 2) == 0x0403) {
                val length = u16(at + 26)
                if (String(bytes, at + 30, length) == name) return (at + 30 + length + u16(at + 28)).toLong()
            }
            at++
        }
        error("No está $name")
    }

    @Test fun keepsOnlyWhatIsRead() {
        val files = linkedMapOf(
            "AndroidManifest.xml" to ByteArray(301) { 1 },
            "classes.dex" to ByteArray(5000) { 2 },
            "lib/armeabi-v7a/libapp.so" to ByteArray(9000) { 3 },
            "assets/flutter_assets/uno.json" to ByteArray(777) { (it % 7).toByte() },
            "assets/flutter_assets/intro/ñ.mp3" to ByteArray(1001) { it.toByte() },
            "res/a.png" to ByteArray(33) { it.toByte() },
            "resources.arsc" to ByteArray(4003) { it.toByte() },
            "META-INF/MANIFEST.MF" to ByteArray(10),
        )
        val stored = setOf("assets/flutter_assets/intro/ñ.mp3", "res/a.png", "resources.arsc")
        val out = File(dir.root, "slim.apk")
        ZipFile(apk(files, stored)).use { FluxerSlimApk.write(it, out) }
        ZipFile(out).use { slim ->
            val expected = files.keys.filter { !it.startsWith("lib/") && !it.startsWith("META-INF/") && it != "classes.dex" }
            assertEquals(expected, slim.entries().asSequence().map { it.name }.toList())
            for (name in expected) {
                val entry = slim.getEntry(name)
                assertArrayEquals(files[name], slim.getInputStream(entry).readBytes())
                assertEquals(if (name in stored) ZipEntry.STORED else ZipEntry.DEFLATED, entry.method)
                if (name in stored) assertEquals(name, 0L, start(out, name) % 4)
            }
        }
    }

    @Test fun refusesAnApkWithoutResources() {
        val out = File(dir.root, "slim.apk")
        ZipFile(apk(mapOf("assets/a" to ByteArray(3)), emptySet())).use { apk ->
            assertThrows(IllegalArgumentException::class.java) { FluxerSlimApk.write(apk, out) }
        }
    }

    /** Con FLUXER_APK=<apk> y FLUXER_SLIM=<salida>, con uno de verdad. */
    @Test fun realApk() {
        val apk = System.getenv("FLUXER_APK") ?: return
        val out = File(System.getenv("FLUXER_SLIM")!!)
        ZipFile(apk).use { FluxerSlimApk.write(it, out) }
        println("${File(apk).length()} -> ${out.length()}")
    }
}
