// FluxerPlayer: actualizar sin reinstalar. Si la versión nueva solo cambia el
// código de la app (Dart) y sus archivos, y no lo de Android (Kotlin,
// librerías, permisos), no hace falta el instalador de Android: se guarda su
// libapp.so en files/fluxer_runtime/ y al arrancar Flutter carga ese en vez del
// del APK instalado; sus archivos (imágenes, fuentes, textos) salen del APK
// descargado, del que solo se guarda eso (FluxerSlimApk.kt). Lo de Android
// sigue siendo el del APK instalado.
//
// Cuándo vale: las dos versiones tienen la misma «base» (meta-data
// org.fluxer.runtime_base, la calcula fluxer/runtime_base.sh al compilar), la
// misma firma y la nueva es más alta. Si no, se instala el APK como siempre.
//
// Si la versión descargada no llega a arrancar (3 aperturas sin avisar desde
// Dart de que va bien), se descarta y se vuelve a la del APK instalado.

package org.fluxer

import android.app.Activity
import android.app.Application
import android.content.Context
import android.content.ContextWrapper
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.content.res.AssetManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.Process
import android.util.Log
import java.io.File
import java.util.Properties
import java.util.zip.ZipFile
import kotlin.system.exitProcess

object FluxerRuntime {
    private const val TAG = "FluxerRuntime"
    private const val META_BASE = "org.fluxer.runtime_base"
    private const val DIR = "fluxer_runtime"
    private const val MAX_TRIES = 3

    /** La versión descargada en uso en este proceso (null: la del APK instalado). */
    class Current(val dir: File, val versionCode: Long, val versionName: String) {
        /** Solo los archivos de la app, sin librerías ni clases. */
        val apk get() = File(dir, "app.apk")
        val lib get() = File(dir, "libapp.so")
    }

    private var loaded = false
    private var current: Current? = null
    private var assets: AssetManager? = null
    private var counted = false

    private fun root(context: Context) = File(context.applicationContext.filesDir, DIR)

    /** La que se usa en este proceso. Se decide una vez, antes de arrancar Flutter. */
    @Synchronized
    fun current(context: Context): Current? {
        if (!loaded) {
            loaded = true
            current = try {
                load(context.applicationContext)
            } catch (e: Exception) {
                Log.w(TAG, "No se puede usar la versión descargada", e)
                null
            }
            current?.let { Log.i(TAG, "Versión descargada ${it.versionName} (${it.versionCode})") }
        }
        return current
    }

    private fun load(context: Context): Current? {
        val root = root(context)
        val state = readProps(File(root, "state"))
        val installed = installedInfo(context)
        val base = baseOf(installed.applicationInfo)
        // Una nueva lista para usarse: pasa a ser la actual.
        val next = File(root, "next")
        if (File(next, "info").exists()) {
            val cur = File(root, "current")
            cur.deleteRecursively()
            if (next.renameTo(cur)) {
                state.remove("tries")
                state.remove("ok")
                writeProps(File(root, "state"), state)
            } else {
                next.deleteRecursively()
            }
        }
        val dir = File(root, "current")
        val info = readProps(File(dir, "info"))
        val code = info.getProperty("versionCode")?.toLongOrNull()
        val name = info.getProperty("versionName").orEmpty()
        fun drop(reason: String): Current? {
            Log.i(TAG, "Fuera la versión descargada: $reason")
            dir.deleteRecursively()
            return null
        }
        if (code == null) return if (dir.exists()) drop("incompleta") else null
        // Se ha instalado un APK igual o más nuevo, o con otra base.
        if (code <= versionCode(installed)) return drop("el APK instalado es más nuevo")
        if (base == null || info.getProperty("base") != base) return drop("otra base")
        if (badVersions(state).contains(code)) return drop("no arrancó")
        val tries = state.getProperty("tries")?.toIntOrNull() ?: 0
        if (state.getProperty("ok")?.toLongOrNull() != code && tries >= MAX_TRIES) {
            state.setProperty("bad", (badVersions(state) + code).joinToString(","))
            writeProps(File(root, "state"), state)
            return drop("no arranca")
        }
        val result = Current(dir, code, name)
        if (!result.lib.isFile || !result.apk.isFile) return drop("faltan archivos")
        return result
    }

    /** Argumentos para Flutter: el libapp.so descargado, si hay. */
    fun engineArgs(context: Context): Array<String> {
        val cur = current(context) ?: return emptyArray()
        return arrayOf("--aot-shared-library-name=${cur.lib.absolutePath}")
    }

    /**
     * Para createPackageContext de la aplicación y de la actividad: Flutter lee
     * sus archivos de ahí. Con una versión descargada, los de su APK.
     */
    fun wrapPackageContext(context: Context, packageContext: Context, packageName: String): Context {
        if (packageName != context.packageName) return packageContext
        val manager = assets(context) ?: return packageContext
        return object : ContextWrapper(packageContext) {
            override fun getAssets(): AssetManager = manager
        }
    }

    @Synchronized
    private fun assets(context: Context): AssetManager? {
        assets?.let { return it }
        val cur = current(context) ?: return null
        return try {
            val app = context.applicationContext
            val info = ApplicationInfo(app.applicationInfo)
            info.sourceDir = cur.apk.absolutePath
            info.publicSourceDir = cur.apk.absolutePath
            info.splitSourceDirs = null
            info.splitPublicSourceDirs = null
            app.packageManager.getResourcesForApplication(info).assets.also { assets = it }
        } catch (e: Exception) {
            Log.w(TAG, "Sin los archivos de la versión descargada", e)
            null
        }
    }

    /** Desde Application.onCreate: cuenta las aperturas hasta que Dart diga que va bien. */
    fun onAppCreate(app: Application) {
        app.registerActivityLifecycleCallbacks(object : Application.ActivityLifecycleCallbacks {
            override fun onActivityCreated(activity: Activity, savedInstanceState: Bundle?) {
                if (counted) return
                counted = true
                val cur = current(app) ?: return
                val file = File(root(app), "state")
                val state = readProps(file)
                if (state.getProperty("ok")?.toLongOrNull() == cur.versionCode) return
                state.setProperty("tries", ((state.getProperty("tries")?.toIntOrNull() ?: 0) + 1).toString())
                writeProps(file, state)
            }
            override fun onActivityStarted(activity: Activity) {}
            override fun onActivityResumed(activity: Activity) {}
            override fun onActivityPaused(activity: Activity) {}
            override fun onActivityStopped(activity: Activity) {}
            override fun onActivitySaveInstanceState(activity: Activity, outState: Bundle) {}
            override fun onActivityDestroyed(activity: Activity) {}
        })
    }

    /**
     * Dart ya funciona con la versión [version]. Si no es la descargada es que
     * Flutter no pudo cargarla y ha usado la del APK: se descarta.
     */
    fun started(context: Context, version: String) {
        val cur = current(context) ?: return
        val file = File(root(context), "state")
        val state = readProps(file)
        if (version == cur.versionName) {
            state.setProperty("ok", cur.versionCode.toString())
            state.remove("tries")
        } else {
            Log.w(TAG, "Se esperaba ${cur.versionName} y arranca $version")
            state.setProperty("bad", (badVersions(state) + cur.versionCode).joinToString(","))
        }
        writeProps(file, state)
    }

    /** La base del APK instalado (null: esta compilación no se actualiza así). */
    fun installedBase(context: Context): String? = try {
        baseOf(installedInfo(context.applicationContext).applicationInfo)
    } catch (_: Exception) {
        null
    }

    /** La versión que funciona ahora: la descargada o la del APK. */
    fun effectiveVersionCode(context: Context): Long =
        current(context)?.versionCode ?: versionCode(installedInfo(context))

    /**
     * El APK instalado: la base para bajar solo las diferencias. También con una
     * versión descargada, que no guarda su APK entero.
     */
    fun baseApk(context: Context): File = File(context.applicationInfo.sourceDir)

    /**
     * ¿Se puede usar [apk] sin reinstalar? Misma firma y base que el instalado,
     * más nuevo que el que funciona ahora y con el libapp.so de este procesador.
     */
    fun canApply(context: Context, apk: File): Boolean = check(context, apk) != null

    private class Checked(val info: PackageInfo, val abi: String, val base: String)

    private fun check(context: Context, apk: File): Checked? {
        return try {
            val app = context.applicationContext
            val installed = installedInfo(app)
            val base = baseOf(installed.applicationInfo) ?: return null
            val pm = app.packageManager
            // También con GET_SIGNATURES: Android 9 y 10 solo leen la firma de
            // un APK si se pide así, y sin ella signingInfo llega vacío.
            @Suppress("DEPRECATION")
            val flags = signatureFlags() or PackageManager.GET_SIGNATURES or PackageManager.GET_META_DATA
            val archive = pm.getPackageArchiveInfo(apk.absolutePath, flags) ?: return null
            archive.applicationInfo?.let {
                it.sourceDir = apk.absolutePath
                it.publicSourceDir = apk.absolutePath
            }
            if (archive.packageName != app.packageName) return null
            if (baseOf(archive.applicationInfo) != base) return null
            val code = versionCode(archive)
            if (code <= effectiveVersionCode(app)) return null
            if (badVersions(readProps(File(root(app), "state"))).contains(code)) return null
            val mine = signatures(installed)
            if (mine.isEmpty() || mine != signatures(archive)) return null
            val abi = ZipFile(apk).use { zip -> abis().firstOrNull { zip.getEntry("lib/$it/libapp.so") != null } } ?: return null
            Checked(archive, abi, base)
        } catch (e: Exception) {
            Log.w(TAG, "No se ha podido comprobar ${apk.name}", e)
            null
        }
    }

    /**
     * Deja [apk] lista para el próximo arranque (y borra el archivo). False:
     * no vale, hay que instalarlo como siempre.
     */
    @Synchronized
    fun stage(context: Context, apk: File): Boolean {
        val checked = check(context, apk) ?: return false
        val root = root(context)
        val tmp = File(root, "staging")
        return try {
            tmp.deleteRecursively()
            if (!tmp.mkdirs()) return false
            ZipFile(apk).use { zip ->
                val entry = zip.getEntry("lib/${checked.abi}/libapp.so") ?: return false
                val lib = File(tmp, "libapp.so")
                zip.getInputStream(entry).use { input -> lib.outputStream().use { input.copyTo(it) } }
                if (lib.length() != entry.size) return false
                lib.setWritable(false, false)
                val target = File(tmp, "app.apk")
                FluxerSlimApk.write(zip, target)
                target.setWritable(false, false)
            }
            val info = Properties()
            info.setProperty("versionCode", versionCode(checked.info).toString())
            info.setProperty("versionName", checked.info.versionName.orEmpty())
            info.setProperty("base", checked.base)
            writeProps(File(tmp, "info"), info)
            val next = File(root, "next")
            next.deleteRecursively()
            if (!tmp.renameTo(next)) return false
            apk.delete()
            Log.i(TAG, "Lista la versión ${checked.info.versionName} para el próximo arranque")
            true
        } catch (e: Exception) {
            Log.w(TAG, "No se ha podido preparar ${apk.name}", e)
            tmp.deleteRecursively()
            false
        }
    }

    /**
     * Reinicia la app para usar la versión preparada. Con [reopen], vuelve a
     * abrirla; si no (el usuario está fuera), solo la cierra, como Android al
     * instalar un APK.
     */
    fun restart(activity: Activity, reopen: Boolean) {
        Handler(Looper.getMainLooper()).postDelayed({
            if (reopen) {
                try {
                    activity.packageManager.getLaunchIntentForPackage(activity.packageName)?.let {
                        activity.startActivity(
                            Intent.makeRestartActivityTask(it.component).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                        )
                    }
                } catch (e: Exception) {
                    Log.w(TAG, "No se ha podido volver a abrir", e)
                }
            }
            Process.killProcess(Process.myPid())
            exitProcess(0)
        }, 300)
    }

    // --- Utilidades -----------------------------------------------------------

    private fun installedInfo(context: Context): PackageInfo =
        context.packageManager.getPackageInfo(context.packageName, signatureFlags() or PackageManager.GET_META_DATA)

    private fun baseOf(info: ApplicationInfo?): String? =
        info?.metaData?.get(META_BASE)?.toString()?.trim()?.takeIf { it.length >= 8 }

    @Suppress("DEPRECATION")
    private fun versionCode(info: PackageInfo): Long =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) info.longVersionCode else info.versionCode.toLong()

    @Suppress("DEPRECATION")
    private fun signatureFlags(): Int =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) PackageManager.GET_SIGNING_CERTIFICATES
        else PackageManager.GET_SIGNATURES

    @Suppress("DEPRECATION")
    private fun signatures(info: PackageInfo): Set<String> {
        val list = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.signingInfo?.apkContentsSigners
        } else {
            info.signatures
        }
        return list?.map { it.toCharsString() }?.toSet() ?: emptySet()
    }

    /** Los procesadores de este proceso, del preferido al último. */
    private fun abis(): List<String> =
        (if (Process.is64Bit()) Build.SUPPORTED_64_BIT_ABIS else Build.SUPPORTED_32_BIT_ABIS).toList()

    private fun badVersions(state: Properties): Set<Long> =
        state.getProperty("bad").orEmpty().split(',').mapNotNull { it.trim().toLongOrNull() }.toSet()

    private fun readProps(file: File): Properties {
        val props = Properties()
        try {
            if (file.isFile) file.inputStream().use { props.load(it) }
        } catch (_: Exception) {}
        return props
    }

    private fun writeProps(file: File, props: Properties) {
        file.parentFile?.mkdirs()
        val tmp = File(file.path + ".tmp")
        tmp.outputStream().use { props.store(it, null) }
        if (!tmp.renameTo(file)) {
            file.delete()
            tmp.renameTo(file)
        }
    }
}
