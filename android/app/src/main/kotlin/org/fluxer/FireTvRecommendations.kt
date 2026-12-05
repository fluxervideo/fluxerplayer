// FluxerPlayer: recomendaciones clásicas de Fire TV («Recomendado por tus
// apps»). Fire OS anterior a Android 14 las lee de notificaciones con la
// categoría de recomendación; desde Android 14 usa las filas del TV Provider,
// que ya publica WatchNextPublisher.

package org.fluxer

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.os.Bundle
import org.moonfin.androidtv.MainActivity
import org.moonfin.androidtv.WatchNextPublisher

class FireTvRecommendations(private val context: Context) {

    companion object {
        private const val CHANNEL_ID = "fluxer_recommendations"
        private const val TAG = "fluxer_recommendation"
        private const val MAX_ITEMS = 20
        private const val MAX_IMAGE_WIDTH = 640
    }

    private val manager =
        context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    private val isSupported: Boolean
        get() = Build.VERSION.SDK_INT < 34 &&
            context.packageManager.hasSystemFeature("amazon.hardware.fire_tv")

    /** Publica las tarjetas. Hace red y disco: llamar fuera del hilo principal. */
    fun publishNow(items: List<Map<String, Any?>>) {
        if (!isSupported) return
        runCatching {
            ensureChannel()
            val list = items.take(MAX_ITEMS)
            list.forEachIndexed { index, item ->
                runCatching {
                    build(item, index, list.size)?.let { manager.notify(TAG, index, it) }
                }
            }
            for (index in list.size until MAX_ITEMS) manager.cancel(TAG, index)
        }
    }

    fun clearNow() {
        if (!isSupported) return
        runCatching { for (index in 0 until MAX_ITEMS) manager.cancel(TAG, index) }
    }

    private fun ensureChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            "Recomendaciones",
            NotificationManager.IMPORTANCE_LOW,
        ).apply {
            setShowBadge(false)
            setSound(null, null)
        }
        manager.createNotificationChannel(channel)
    }

    private fun build(item: Map<String, Any?>, index: Int, total: Int): Notification? {
        val id = item["id"] as? String ?: return null
        val title = item["title"] as? String ?: return null
        val image = (item["posterUri"] as? String)?.let { loadImage(it) } ?: return null
        val appName = context.applicationInfo.loadLabel(context.packageManager).toString()

        val intent = Intent(context, MainActivity::class.java).apply {
            setPackage(context.packageName)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            putExtra(WatchNextPublisher.EXTRA_ITEM_ID, id)
            (item["serverId"] as? String)?.takeIf { it.isNotEmpty() }
                ?.let { putExtra(WatchNextPublisher.EXTRA_SERVER_ID, it) }
        }
        val pending = PendingIntent.getActivity(
            context,
            index,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val season = (item["seasonNumber"] as? Number)?.toInt()
        val episode = (item["episodeNumber"] as? Number)?.toInt()
        val episodeTitle = item["episodeTitle"] as? String
        val text = when {
            season != null && episode != null && episodeTitle != null ->
                "T$season · E$episode — $episodeTitle"
            episodeTitle != null -> episodeTitle
            else -> (item["description"] as? String)?.take(120) ?: ""
        }

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        builder
            .setCategory(Notification.CATEGORY_RECOMMENDATION)
            .setContentTitle(title)
            .setContentText(text)
            .setContentInfo(appName)
            .setLargeIcon(image)
            .setSmallIcon(
                context.resources.getIdentifier("ic_notification", "drawable", context.packageName),
            )
            .setContentIntent(pending)
            .setLocalOnly(true)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setGroup(TAG)
            .setSortKey((total - index).toString().padStart(3, '0'))

        val durationMs = (item["durationMs"] as? Number)?.toLong() ?: 0L
        val resumeMs = (item["resumePositionMs"] as? Number)?.toLong() ?: 0L
        if (durationMs > 0 && resumeMs > 0) {
            builder.setProgress(100, ((resumeMs * 100) / durationMs).toInt().coerceIn(0, 100), false)
        }

        val extras = Bundle()
        val kind = item["kind"] as? String
        extras.putBundle(
            "android.CONTENT_INFO_EXTENSIONS",
            Bundle().apply {
                putStringArray(
                    "android.contentType",
                    arrayOf(if (kind == "movie") "android.contentType.movie" else "android.contentType.serial"),
                )
                if (durationMs > 0) putLong("android.contentLength", durationMs / 1000)
            },
        )
        extras.putString("com.amazon.extra.DISPLAY_NAME", appName)
        (item["description"] as? String)?.let {
            extras.putString("com.amazon.extra.LONG_DESCRIPTION", it)
        }
        (item["lastEngagementMs"] as? Number)?.let {
            extras.putLong("com.amazon.extra.LAST_WATCHED_DATETIME", it.toLong())
        }
        builder.addExtras(extras)

        return builder.build()
    }

    private fun loadImage(uri: String): Bitmap? = runCatching {
        val parsed = Uri.parse(uri)
        val bitmap = if (parsed.scheme == "content") {
            context.contentResolver.openInputStream(parsed)?.use { BitmapFactory.decodeStream(it) }
        } else {
            java.net.URL(uri).openStream().use { BitmapFactory.decodeStream(it) }
        } ?: return null
        if (bitmap.width <= MAX_IMAGE_WIDTH) return bitmap
        val height = bitmap.height * MAX_IMAGE_WIDTH / bitmap.width
        Bitmap.createScaledBitmap(bitmap, MAX_IMAGE_WIDTH, height, true)
    }.getOrNull()
}
