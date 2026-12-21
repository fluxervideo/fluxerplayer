// FluxerPlayer: actualizar bajando solo lo que cambia. Rehace el APK nuevo con
// el que está en uso (base.apk o el de la versión descargada) y el fichero de
// diferencias de fluxer/make_patch.py. La app comprueba después el SHA-256 del
// resultado; si algo falla, se baja el APK entero como siempre.

package org.fluxer

import android.content.Context
import java.io.BufferedInputStream
import java.io.DataInputStream
import java.io.File
import java.io.FileInputStream
import java.io.IOException
import java.io.RandomAccessFile
import java.security.MessageDigest

object FluxerApkPatch {
    private const val PREFS = "fluxer_update"
    private const val KEY_HASH = "base_sha256"
    private const val KEY_HASH_STAMP = "base_sha256_stamp"
    private val MAGIC = "FXPATCH1".toByteArray()

    /**
     * SHA-256 del APK en uso (el instalado o el de la versión descargada,
     * FluxerRuntime.kt); se guarda hasta que cambie la app.
     */
    fun baseSha256(context: Context): String {
        val info = context.packageManager.getPackageInfo(context.packageName, 0)
        val base = FluxerRuntime.baseApk(context)
        val stamp = "${info.lastUpdateTime}:${base.path}:${base.length()}:${base.lastModified()}"
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        prefs.getString(KEY_HASH, null)?.let { if (prefs.getString(KEY_HASH_STAMP, null) == stamp) return it }
        val digest = MessageDigest.getInstance("SHA-256")
        FileInputStream(base).use { input ->
            val buffer = ByteArray(1 shl 16)
            while (true) {
                val n = input.read(buffer)
                if (n < 0) break
                digest.update(buffer, 0, n)
            }
        }
        val hash = digest.digest().joinToString("") { "%02x".format(it) }
        prefs.edit().putString(KEY_HASH, hash).putString(KEY_HASH_STAMP, stamp).apply()
        return hash
    }

    /** Escribe en [out] el APK nuevo: el que está en uso más [patch]. */
    fun apply(context: Context, patch: File, out: File) {
        val base = FluxerRuntime.baseApk(context)
        DataInputStream(BufferedInputStream(FileInputStream(patch), 1 shl 16)).use { input ->
            val magic = ByteArray(MAGIC.size)
            input.readFully(magic)
            if (!magic.contentEquals(MAGIC)) throw IOException("No es un fichero de diferencias")
            val size = input.readLong()
            RandomAccessFile(base, "r").use { old ->
                out.outputStream().buffered(1 shl 16).use { output ->
                    val buffer = ByteArray(1 shl 16)
                    var written = 0L
                    while (true) {
                        val op = input.read()
                        if (op < 0) break
                        when (op.toChar()) {
                            'C' -> {
                                val offset = input.readLong()
                                var left = input.readLong()
                                if (offset < 0 || left < 0 || offset + left > old.length()) throw IOException("Copia fuera del APK")
                                old.seek(offset)
                                written += left
                                while (left > 0) {
                                    val n = minOf(left, buffer.size.toLong()).toInt()
                                    old.readFully(buffer, 0, n)
                                    output.write(buffer, 0, n)
                                    left -= n
                                }
                            }
                            'D' -> {
                                var left = input.readLong()
                                if (left < 0) throw IOException("Longitud no válida")
                                written += left
                                while (left > 0) {
                                    val n = minOf(left, buffer.size.toLong()).toInt()
                                    input.readFully(buffer, 0, n)
                                    output.write(buffer, 0, n)
                                    left -= n
                                }
                            }
                            else -> throw IOException("Orden desconocida")
                        }
                        if (written > size) throw IOException("Más grande de lo esperado")
                    }
                    if (written != size) throw IOException("Tamaño distinto del esperado")
                }
            }
        }
    }
}
