// FluxerPlayer: de una versión que se usa sin reinstalar (FluxerRuntime.kt) no
// hace falta guardar el APK entero. Lo de Android (librerías, clases, firma)
// es lo del APK instalado; de este solo se leen los archivos de la app y la
// tabla de recursos que Android necesita para abrirlo.

package org.fluxer

import java.io.File
import java.io.FilterOutputStream
import java.io.OutputStream
import java.util.zip.ZipEntry
import java.util.zip.ZipFile
import java.util.zip.ZipOutputStream

object FluxerSlimApk {
    fun keeps(name: String): Boolean =
        name == "AndroidManifest.xml" || name == "resources.arsc" || name.startsWith("assets/") || name.startsWith("res/")

    /** Escribe en [out] lo que hace falta de [apk]. Falla si algo no cuadra. */
    fun write(apk: ZipFile, out: File) {
        val counter = Counter(out.outputStream().buffered(1 shl 16))
        ZipOutputStream(counter).use { zip ->
            val buffer = ByteArray(1 shl 16)
            for (entry in apk.entries()) {
                if (entry.isDirectory || !keeps(entry.name)) continue
                val copy = ZipEntry(entry.name)
                copy.time = 315532800000L
                copy.method = entry.method
                if (entry.method == ZipEntry.STORED) {
                    copy.size = entry.size
                    copy.compressedSize = entry.size
                    copy.crc = entry.crc
                    zip.flush()
                    copy.extra = padding(counter.count + 30 + entry.name.toByteArray().size)
                }
                zip.putNextEntry(copy)
                apk.getInputStream(entry).use { input ->
                    while (true) {
                        val n = input.read(buffer)
                        if (n < 0) break
                        zip.write(buffer, 0, n)
                    }
                }
                zip.closeEntry()
            }
        }
        check(apk, out)
    }

    /** Con todo lo suyo, y cada archivo con el mismo contenido que en [apk]. */
    private fun check(apk: ZipFile, out: File) {
        ZipFile(out).use { slim ->
            val names = apk.entries().asSequence().filter { !it.isDirectory && keeps(it.name) }.map { it.name }.toList()
            require(names.contains("AndroidManifest.xml") && names.contains("resources.arsc")) { "APK sin recursos" }
            for (name in names) {
                val copy = slim.getEntry(name)
                val entry = apk.getEntry(name)
                require(copy != null && copy.size == entry.size && copy.crc == entry.crc) { "No cuadra $name" }
            }
        }
    }

    /** Android lee mejor lo que va sin comprimir si empieza en un múltiplo de 4. */
    private fun padding(start: Long): ByteArray {
        val fill = ((4 - (start + 4) % 4) % 4).toInt()
        val extra = ByteArray(4 + fill)
        // Campo de alineación de Android (0xD935).
        extra[0] = 0x35
        extra[1] = 0xD9.toByte()
        extra[2] = fill.toByte()
        return extra
    }

    private class Counter(out: OutputStream) : FilterOutputStream(out) {
        var count = 0L
        override fun write(b: Int) {
            out.write(b)
            count++
        }
        override fun write(b: ByteArray, off: Int, len: Int) {
            out.write(b, off, len)
            count += len
        }
    }
}
