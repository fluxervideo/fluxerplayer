// FluxerPlayer: Instala el APK descargado. Primero con PackageInstaller: desde
// Android 12, al actualizarse a sí misma, puede hacerlo sin preguntar. Si no
// se puede, abre el instalador de Android como siempre. Antes que nada, si
// la versión nueva se puede usar sin reinstalar (FluxerRuntime.kt), así.

package org.fluxer

import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.os.StatFs
import android.provider.OpenableColumns
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileNotFoundException
import java.util.concurrent.atomic.AtomicBoolean

object FluxerApkInstaller {
    private const val CHANNEL = "fluxer/apk_installer"
    const val DIR = "fluxer_update"
    private const val MIME = "application/vnd.android.package-archive"
    const val EXTRA_NAME = "org.fluxer.apk_name"
    private const val PREFS = "fluxer_update"
    private const val KEY_NOTICE = "notice_after_update"
    private const val KEY_SILENT_FAILED = "silent_failed"
    private const val KEY_SILENT_TRY = "silent_try"
    private const val KEY_SESSION_BROKEN = "session_broken"

    /**
     * Android ha rechazado una instalación desde la app sin que la cancelara
     * el usuario (Xiaomi: «INSTALL_FAILED_ABORTED: Permission denied"): en este
     * aparato, siempre el instalador de Android.
     */
    fun sessionBroken(context: Context): Boolean =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(KEY_SESSION_BROKEN, false)

    fun markSessionBroken(context: Context) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(KEY_SESSION_BROKEN, true).apply()
    }
    private const val SESSION_TIMEOUT_MS = 30_000L
    private const val BUSY_MS = 180_000L

    /** Desde cuándo hay una instalación en marcha (0 = ninguna): no se empieza otra. */
    private val installingSince = java.util.concurrent.atomic.AtomicLong(0)

    @Volatile private var committedSession = -1

    /** Instalada con el usuario fuera de la app: después ni se abre ni avisa. */
    @Volatile private var quiet = false

    /** Avisa a la app de cómo va la instalación (installStatus). */
    @Volatile private var statusSink: ((String, String?) -> Unit)? = null

    /** Lo que dice Android de la instalación: confirm, installer, success o failed. */
    fun notifyStatus(status: String, message: String? = null) {
        if (status != "success") installingSince.set(0)
        try { statusSink?.invoke(status, message) } catch (_: Exception) {}
    }

    /**
     * ¿Android dejará actualizarla sin preguntar? Desde Android 12, solo si la
     * propia app figura como su instaladora y apunta a una versión reciente de
     * Android. Si ya se intentó y Android preguntó igualmente, no.
     */
    fun canUpdateSilently(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return false
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        if (prefs.getBoolean(KEY_SILENT_FAILED, false) || prefs.getBoolean(KEY_SESSION_BROKEN, false)) return false
        return try {
            val pm = context.packageManager
            val source = pm.getInstallSourceInfo(context.packageName)
            if (source.installingPackageName != context.packageName) return false
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                val owner = source.updateOwnerPackageName
                if (owner != null && owner != context.packageName) return false
            }
            context.applicationInfo.targetSdkVersion >= Build.VERSION.SDK_INT - 2
        } catch (e: Exception) {
            false
        }
    }

    /** Se esperaba sin preguntar y no ha sido así: la próxima vez, como siempre. */
    fun silentFailed(context: Context) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        if (prefs.getBoolean(KEY_SILENT_TRY, false)) {
            prefs.edit().putBoolean(KEY_SILENT_FAILED, true).remove(KEY_SILENT_TRY).apply()
        }
    }

    private fun setSilentTry(context: Context, value: Boolean) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(KEY_SILENT_TRY, value).apply()
    }

    /** Marca que la próxima sustitución de la app viene de una actualización suya. */
    fun setUpdateNotice(context: Context, pending: Boolean) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(KEY_NOTICE, pending).apply()
    }

    fun takeUpdateNotice(context: Context): Boolean {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val pending = prefs.getBoolean(KEY_NOTICE, false)
        if (pending) prefs.edit().remove(KEY_NOTICE).apply()
        return pending
    }

    /** El instalador de Android de siempre, con el APK [name] de cache/fluxer_update/. */
    fun viewIntent(context: Context, name: String): Intent {
        val uri = Uri.parse("content://${context.packageName}.fluxerupdate/$name")
        return Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, MIME)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
    }

    private const val KEY_READY_ID = "ready_session"
    private const val KEY_READY_NAME = "ready_name"

    /**
     * Copia el APK [file] a una sesión del instalador sin confirmarla, ya en
     * segundo plano: al pulsar «Reiniciar» solo falta confirmarla, sin esperas.
     */
    fun prepareSession(context: Context, file: File) {
        val installer = context.packageManager.packageInstaller
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val oldId = prefs.getInt(KEY_READY_ID, -1)
        if (oldId != -1) {
            if (prefs.getString(KEY_READY_NAME, null) == file.name && installer.getSessionInfo(oldId) != null) return
            try { installer.abandonSession(oldId) } catch (_: Exception) {}
            prefs.edit().remove(KEY_READY_ID).remove(KEY_READY_NAME).apply()
        }
        val sessionId = createAndWrite(context, file) {}
        prefs.edit().putInt(KEY_READY_ID, sessionId).putString(KEY_READY_NAME, file.name).apply()
    }

    /** Borra la copia preparada: con el instalador de Android no se usa y ocupa lo que el APK. */
    private fun dropPrepared(context: Context) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val id = prefs.getInt(KEY_READY_ID, -1)
        if (id == -1) return
        prefs.edit().remove(KEY_READY_ID).remove(KEY_READY_NAME).apply()
        try { context.packageManager.packageInstaller.abandonSession(id) } catch (_: Exception) {}
    }

    /**
     * Bytes que faltan (aproximados) para actualizar con un APK de [size], o 0:
     * el APK si no está descargado, la copia del instalador y lo que Android
     * descomprime al instalar.
     */
    private fun missingSpace(context: Context, name: String, size: Long): Long {
        val downloaded = File(File(context.cacheDir, DIR), name).let { it.exists() && it.length() == size }
        val needed = size * (if (downloaded) 17 else 27) / 10
        val stat = StatFs(context.filesDir.path)
        // Lo que Android se reserva y no deja usar.
        val reserve = minOf(stat.totalBytes / 20, 500L * 1024 * 1024)
        return maxOf(0L, needed - (stat.availableBytes - reserve))
    }

    /** La sesión ya preparada con el APK [name], si sigue ahí. */
    private fun takePrepared(context: Context, name: String): Int? {
        val installer = context.packageManager.packageInstaller
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val id = prefs.getInt(KEY_READY_ID, -1)
        val readyName = prefs.getString(KEY_READY_NAME, null)
        prefs.edit().remove(KEY_READY_ID).remove(KEY_READY_NAME).apply()
        if (id == -1) return null
        if (readyName != name || installer.getSessionInfo(id) == null) {
            try { installer.abandonSession(id) } catch (_: Exception) {}
            return null
        }
        return id
    }

    private fun createAndWrite(context: Context, file: File, onSession: (PackageInstaller.Session) -> Unit): Int {
        val installer = context.packageManager.packageInstaller
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
        params.setAppPackageName(context.packageName)
        params.setSize(file.length())
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            params.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
        }
        val sessionId = installer.createSession(params)
        val session = installer.openSession(sessionId)
        onSession(session)
        try {
            file.inputStream().use { input ->
                session.openWrite("base.apk", 0, file.length()).use { out ->
                    input.copyTo(out)
                    session.fsync(out)
                }
            }
            session.close()
            return sessionId
        } catch (e: Exception) {
            try { session.abandon() } catch (_: Exception) {}
            throw e
        }
    }

    private fun commit(context: Context, sessionId: Int, name: String, claim: () -> Boolean) {
        setSilentTry(context, canUpdateSilently(context))
        val session = context.packageManager.packageInstaller.openSession(sessionId)
        try {
            val intent = Intent(context, FluxerInstallResultReceiver::class.java)
                .setPackage(context.packageName)
                .putExtra(EXTRA_NAME, name)
            var flags = PendingIntent.FLAG_UPDATE_CURRENT
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) flags = flags or PendingIntent.FLAG_MUTABLE
            val pending = PendingIntent.getBroadcast(context, sessionId, intent, flags)
            if (!claim()) throw IllegalStateException("timeout")
            setUpdateNotice(context, !quiet)
            session.commit(pending.intentSender)
            committedSession = sessionId
            session.close()
        } catch (e: Exception) {
            setUpdateNotice(context, false)
            try { session.abandon() } catch (_: Exception) {}
            throw e
        }
    }

    private fun installWithSession(context: Context, file: File, onSession: (PackageInstaller.Session) -> Unit, claim: () -> Boolean) {
        val prepared = try { takePrepared(context, file.name) } catch (_: Exception) { null }
        if (prepared != null) {
            try {
                commit(context, prepared, file.name, claim)
                return
            } catch (_: Exception) {
                // Si no se ha podido, se copia otra vez.
            }
        }
        commit(context, createAndWrite(context, file, onSession), file.name, claim)
    }

    fun register(activity: Activity, messenger: BinaryMessenger) {
        // Con la app ya abierta sobra el aviso de «toca para abrir».
        (activity.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager)?.cancel(FluxerUpdatedReceiver.NOTIFICATION_ID)
        val channel = MethodChannel(messenger, CHANNEL)
        val mainHandler = Handler(Looper.getMainLooper())
        statusSink = { status, message ->
            mainHandler.post {
                try { channel.invokeMethod("installStatus", mapOf("status" to status, "message" to message)) } catch (_: Exception) {}
            }
        }
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "openInstaller" -> {
                    // La instalación sin preguntar no avanza: el instalador de siempre.
                    val name = call.argument<String>("name")
                    if (name.isNullOrBlank() || name.contains('/') || !File(File(activity.cacheDir, DIR), name).exists()) {
                        result.error("missing", "No está el APK descargado", null)
                        return@setMethodCallHandler
                    }
                    val id = committedSession
                    if (id != -1) {
                        try { activity.packageManager.packageInstaller.abandonSession(id) } catch (_: Exception) {}
                    }
                    dropPrepared(activity)
                    setUpdateNotice(activity, false)
                    installingSince.set(0)
                    try {
                        activity.startActivity(viewIntent(activity, name))
                        result.success("installer")
                    } catch (e: Exception) {
                        result.error("no_installer", e.message, null)
                    }
                }
                "baseSha256" -> {
                    val context = activity.applicationContext
                    Thread {
                        val hash = try { FluxerApkPatch.baseSha256(context) } catch (_: Exception) { null }
                        mainHandler.post { result.success(hash) }
                    }.start()
                }
                "applyPatch" -> {
                    // Los dos en cache/fluxer_update/: patch, las diferencias; out, el APK nuevo.
                    val patch = call.argument<String>("patch")
                    val out = call.argument<String>("out")
                    if (patch.isNullOrBlank() || patch.contains('/') || out.isNullOrBlank() || out.contains('/')) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    val dir = File(activity.cacheDir, DIR)
                    val context = activity.applicationContext
                    Thread {
                        val ok = try {
                            FluxerApkPatch.apply(context, File(dir, patch), File(dir, out))
                            true
                        } catch (_: Exception) {
                            File(dir, out).delete()
                            false
                        }
                        mainHandler.post { result.success(ok) }
                    }.start()
                }
                "canUpdateSilently" -> result.success(canUpdateSilently(activity))
                "dropPrepared" -> {
                    dropPrepared(activity)
                    result.success(null)
                }
                "missingSpace" -> {
                    val name = call.argument<String>("name")
                    val size = call.argument<Number>("size")?.toLong() ?: 0L
                    result.success(
                        if (name.isNullOrBlank() || name.contains('/') || size <= 0) 0L
                        else try { missingSpace(activity, name, size) } catch (_: Exception) { 0L },
                    )
                }
                "prepare" -> {
                    val name = call.argument<String>("name")
                    val file = if (name.isNullOrBlank() || name.contains('/')) null else File(File(activity.cacheDir, DIR), name)
                    if (file == null || !file.exists()) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    val context = activity.applicationContext
                    val main = Handler(Looper.getMainLooper())
                    Thread {
                        val ok = try {
                            prepareSession(context, file)
                            true
                        } catch (e: Exception) {
                            false
                        }
                        main.post { result.success(ok) }
                    }.start()
                }
                "install" -> {
                    val name = call.argument<String>("name")
                    if (name.isNullOrBlank() || name.contains('/')) {
                        result.error("bad_name", "Nombre de archivo no válido", null)
                        return@setMethodCallHandler
                    }
                    val file = File(File(activity.cacheDir, DIR), name)
                    if (!file.exists()) {
                        result.error("missing", "No está el APK descargado", null)
                        return@setMethodCallHandler
                    }
                    val quietInstall = call.argument<Boolean>("quiet") == true
                    val visible = call.argument<Boolean>("visible") == true
                    // Primero sin reinstalar (FluxerRuntime.kt): si solo cambia el
                    // código de la app, se reinicia con él y Android no pregunta nada.
                    Thread {
                        val staged = FluxerRuntime.stage(activity.applicationContext, file)
                        mainHandler.post {
                            if (staged) {
                                dropPrepared(activity)
                                result.success("hot")
                                FluxerRuntime.restart(activity, reopen = !quietInstall)
                            } else {
                                installApk(activity, name, file, visible, quietInstall, result)
                            }
                        }
                    }.start()
                }
                "canApplyHot" -> {
                    val name = call.argument<String>("name")
                    val file = if (name.isNullOrBlank() || name.contains('/')) null else File(File(activity.cacheDir, DIR), name)
                    if (file == null || !file.exists()) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    val context = activity.applicationContext
                    Thread {
                        val ok = FluxerRuntime.canApply(context, file)
                        mainHandler.post { result.success(ok) }
                    }.start()
                }
                "runtimeBase" -> result.success(FluxerRuntime.installedBase(activity))
                "runtimeStarted" -> {
                    FluxerRuntime.started(activity.applicationContext, call.argument<String>("version").orEmpty())
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    /** Instala el APK [file] como siempre: sin preguntar si Android deja; si no, su instalador. */
    private fun installApk(activity: Activity, name: String, file: File, visible: Boolean, quietInstall: Boolean, result: MethodChannel.Result) {
        // «visible» (Ajustes) o un aparato donde la instalación desde la
        // app no funciona: el instalador de Android, que va en todos.
        if (visible || sessionBroken(activity)) {
            dropPrepared(activity)
            installingSince.set(0)
            try {
                activity.startActivity(viewIntent(activity, name))
                result.success("installer")
            } catch (e: Exception) {
                result.error("no_installer", e.message, null)
            }
            return
        }
        // Ya hay una en marcha (se ha pulsado otra vez): no se empieza otra.
        val now = System.currentTimeMillis()
        val since = installingSince.get()
        if (since != 0L && now - since < BUSY_MS) {
            result.success("busy")
            return
        }
        installingSince.set(now)
        quiet = quietInstall
        // Copiar el APK a la sesión tarda: fuera del hilo principal.
        // Si tarda demasiado, el instalador de Android de siempre.
        val done = AtomicBoolean(false)
        var session: PackageInstaller.Session? = null
        fun openInstaller() {
            installingSince.set(0)
            try {
                activity.startActivity(viewIntent(activity, name))
                result.success("installer")
            } catch (e: Exception) {
                result.error("no_installer", e.message, null)
            }
        }
        val main = Handler(Looper.getMainLooper())
        main.postDelayed({
            if (!done.compareAndSet(false, true)) return@postDelayed
            setUpdateNotice(activity, false)
            silentFailed(activity)
            try { session?.abandon() } catch (_: Exception) {}
            openInstaller()
        }, SESSION_TIMEOUT_MS)
        Thread {
            var claimed = false
            val sessionError = try {
                installWithSession(activity.applicationContext, file, { session = it }, { done.compareAndSet(false, true).also { claimed = it } })
                null
            } catch (e: Exception) {
                e
            }
            main.post {
                if (sessionError == null) {
                    result.success("committed")
                } else if (claimed || done.compareAndSet(false, true)) {
                    silentFailed(activity)
                    openInstaller()
                }
            }
        }.start()
    }
}

/** Resultado de la instalación con PackageInstaller. */
class FluxerInstallResultReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)) {
            PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                // Android pide confirmarlo: su ventana de «¿Actualizar?».
                FluxerApkInstaller.silentFailed(context)
                val confirm = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra(Intent.EXTRA_INTENT)
                }
                try {
                    if (confirm != null) {
                        context.startActivity(confirm.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        FluxerApkInstaller.notifyStatus("confirm")
                    } else {
                        fallback(context, intent)
                    }
                } catch (e: Exception) {
                    fallback(context, intent)
                }
            }
            PackageInstaller.STATUS_SUCCESS -> FluxerApkInstaller.notifyStatus("success")
            PackageInstaller.STATUS_FAILURE_ABORTED -> {
                FluxerApkInstaller.setUpdateNotice(context, false)
                val message = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE) ?: "sin motivo"
                // «User rejected»: ha pulsado Cancelar en la ventana de Android.
                // Si no, lo ha cancelado Android (Xiaomi: «Permission denied»):
                // su instalador, y en adelante directamente.
                if (message.contains("rejected", ignoreCase = true)) {
                    FluxerApkInstaller.notifyStatus("failed", message)
                } else {
                    FluxerApkInstaller.markSessionBroken(context)
                    fallback(context, intent)
                }
            }
            else -> {
                FluxerApkInstaller.setUpdateNotice(context, false)
                val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)
                FluxerApkInstaller.silentFailed(context)
                fallback(context, intent)
            }
        }
    }

    private fun fallback(context: Context, intent: Intent) {
        val name = intent.getStringExtra(FluxerApkInstaller.EXTRA_NAME)
        if (name == null) {
            FluxerApkInstaller.notifyStatus("failed", intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE))
            return
        }
        try {
            context.startActivity(FluxerApkInstaller.viewIntent(context, name))
            FluxerApkInstaller.notifyStatus("installer")
        } catch (e: Exception) {
            FluxerApkInstaller.notifyStatus("failed", "${intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE) ?: ""} $e".trim())
        }
    }
}

/**
 * Tras actualizarse desde la app, Android la cierra: se intenta abrir otra vez
 * y, como desde Android 10 no suele dejar, también un aviso discreto (sin
 * sonido) para abrirla. Solo si la actualización la empezó FluxerPlayer.
 */
class FluxerUpdatedReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_MY_PACKAGE_REPLACED) return
        if (!FluxerApkInstaller.takeUpdateNotice(context)) return
        notifyUpdated(context)
        try {
            context.packageManager.getLaunchIntentForPackage(context.packageName)
                ?.let { context.startActivity(it.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
        } catch (e: Exception) {
        }
    }

    private fun notifyUpdated(context: Context) {
        try {
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N && !manager.areNotificationsEnabled()) return
            val launch = context.packageManager.getLaunchIntentForPackage(context.packageName) ?: return
            launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            val open = PendingIntent.getActivity(context, 0, launch, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            val es = java.util.Locale.getDefault().language == "es"
            val title = if (es) "FluxerPlayer actualizado" else "FluxerPlayer updated"
            val text = if (es) "Toca para abrir" else "Tap to open"
            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val channel = NotificationChannel(
                    CHANNEL,
                    if (es) "Actualizaciones" else "Updates",
                    NotificationManager.IMPORTANCE_LOW,
                )
                channel.setSound(null, null)
                manager.createNotificationChannel(channel)
                Notification.Builder(context, CHANNEL)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(context).setPriority(Notification.PRIORITY_LOW)
            }
            val notification = builder
                .setSmallIcon(context.resources.getIdentifier("ic_notification", "drawable", context.packageName))
                .setContentTitle(title)
                .setContentText(text)
                .setContentIntent(open)
                .setAutoCancel(true)
                .setOnlyAlertOnce(true)
                .build()
            manager.notify(NOTIFICATION_ID, notification)
        } catch (e: Exception) {
        }
    }

    companion object {
        private const val CHANNEL = "fluxer_updates"
        const val NOTIFICATION_ID = 4711
    }
}

/** Sirve, solo para leer, los APK descargados en cache/fluxer_update/. */
class FluxerApkProvider : ContentProvider() {
    override fun onCreate(): Boolean = true

    private fun fileFor(uri: Uri): File {
        val context = context ?: throw FileNotFoundException()
        val dir = File(context.cacheDir, FluxerApkInstaller.DIR)
        val name = uri.lastPathSegment ?: throw FileNotFoundException()
        val file = File(dir, name)
        if (file.canonicalFile.parentFile != dir.canonicalFile || !file.exists()) throw FileNotFoundException()
        return file
    }

    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor =
        ParcelFileDescriptor.open(fileFor(uri), ParcelFileDescriptor.MODE_READ_ONLY)

    override fun getType(uri: Uri): String = "application/vnd.android.package-archive"

    override fun query(
        uri: Uri,
        projection: Array<out String>?,
        selection: String?,
        selectionArgs: Array<out String>?,
        sortOrder: String?,
    ): Cursor {
        val file = fileFor(uri)
        val columns = projection ?: arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE)
        val cursor = MatrixCursor(columns)
        cursor.addRow(columns.map<String, Any?> { if (it == OpenableColumns.SIZE) file.length() else file.name }.toTypedArray())
        return cursor
    }

    override fun insert(uri: Uri, values: ContentValues?): Uri? = null
    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?): Int = 0
    override fun update(uri: Uri, values: ContentValues?, selection: String?, selectionArgs: Array<out String>?): Int = 0
}
