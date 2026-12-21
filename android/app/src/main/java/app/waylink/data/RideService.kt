package app.waylink.data

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import androidx.core.graphics.PathParser
import app.waylink.R
import app.waylink.ui.route.G

/**
 * Keeps a ride going with the phone locked in a pocket (Krishna, 12-19: turns froze on the bike until the phone was
 * opened). Without it Android slows the GPS to a few fixes an hour once the screen is off and may freeze the app, so
 * nothing new reached the bike. While a route guides or a ride records, this foreground service holds the app awake and
 * shows the live turn as an ongoing notification, on the lock screen too, like Google Maps.
 */
class RideService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val card = current
        val types = types(this)
        if (card == null || types == 0) { stopSelf(); return START_NOT_STICKY }
        try {
            ServiceCompat.startForeground(this, ID, build(this, card), types)
        } catch (e: Exception) {
            // Android said no (started from the background, or a permission went away): the ride still runs on screen.
            running = false
            stopSelf()
        }
        return START_NOT_STICKY
    }

    override fun onDestroy() { running = false; super.onDestroy() }

    /** What the notification shows: the turn (or the ride being recorded). */
    data class Card(
        val title: String, val text: String, val sub: String,
        val glyph: String?, val exit: Int = 0, val paused: Boolean = false,
    )

    companion object {
        private const val ID = 4207
        private const val CHANNEL = "ride"
        @Volatile private var current: Card? = null
        @Volatile private var running = false

        /** Shows [card], starting the service when a ride begins; null stops it. Call from the main thread. */
        fun show(ctx: Context, card: Card?) {
            val app = ctx.applicationContext
            current = card
            if (card == null) {
                if (running) { running = false; runCatching { app.stopService(Intent(app, RideService::class.java)) } }
                return
            }
            if (!running) {
                if (types(app) == 0) return
                channel(app)
                try { ContextCompat.startForegroundService(app, Intent(app, RideService::class.java)); running = true }
                catch (e: Exception) { /* not allowed from the background on Android 12+: try again with the next change */ }
                return
            }
            if (Build.VERSION.SDK_INT < 33 || ContextCompat.checkSelfPermission(app, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) {
                runCatching { NotificationManagerCompat.from(app).notify(ID, build(app, card)) }
            }
        }

        /** Location for the GPS, connected device for the bike: whichever the rider has allowed. */
        private fun types(ctx: Context): Int {
            if (Build.VERSION.SDK_INT < 29) return 1 // any non-zero: older Android has no types
            var t = 0
            if (ContextCompat.checkSelfPermission(ctx, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED ||
                ContextCompat.checkSelfPermission(ctx, Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED) {
                t = t or ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION
            }
            val bt = if (Build.VERSION.SDK_INT >= 31) ContextCompat.checkSelfPermission(ctx, Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED else true
            if (bt) t = t or ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE
            return t
        }

        private fun channel(ctx: Context) {
            if (Build.VERSION.SDK_INT < 26) return
            val nm = ctx.getSystemService(NotificationManager::class.java) ?: return
            if (nm.getNotificationChannel(CHANNEL) != null) return
            nm.createNotificationChannel(NotificationChannel(CHANNEL, "Ride and turns", NotificationManager.IMPORTANCE_DEFAULT).apply {
                description = "The next turn while Waylink guides, also on the lock screen"
                setSound(null, null); enableVibration(false); setShowBadge(false)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            })
        }

        /** A one-off nudge about the ride, such as the hour reminder (Krishna, 12-21). Skipped without permission. */
        fun remind(ctx: Context, title: String, text: String) {
            if (Build.VERSION.SDK_INT >= 33 && ContextCompat.checkSelfPermission(ctx, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return
            channel(ctx)
            val open = PendingIntent.getActivity(
                ctx, 8, ctx.packageManager.getLaunchIntentForPackage(ctx.packageName)?.addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP) ?: Intent(),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            val n = NotificationCompat.Builder(ctx, CHANNEL).setSmallIcon(small(null)).setContentTitle(title).setContentText(text)
                .setStyle(NotificationCompat.BigTextStyle().bigText(text)).setAutoCancel(true).setContentIntent(open).build()
            runCatching { ctx.getSystemService(NotificationManager::class.java)?.notify(ID + 1, n) }
        }

        private fun build(ctx: Context, c: Card): Notification {
            channel(ctx)
            val open = PendingIntent.getActivity(
                ctx, 7, ctx.packageManager.getLaunchIntentForPackage(ctx.packageName)?.addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP) ?: Intent(),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            val b = NotificationCompat.Builder(ctx, CHANNEL)
                .setSmallIcon(small(c.glyph))
                .setContentTitle(c.title)
                .setContentText(c.text)
                .setSubText(c.sub)
                .setOngoing(true).setOnlyAlertOnce(true).setSilent(true)
                .setShowWhen(false)
                .setCategory(NotificationCompat.CATEGORY_NAVIGATION)
                .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setColor(0xFF141416.toInt()).setColorized(true)
                .setContentIntent(open)
                .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            c.glyph?.let { g -> runCatching { b.setLargeIcon(arrow(g, c.exit, 160)) } }
            return b.build()
        }

        /** The status bar's tiny arrow: one of the app's line icons, closest to the turn. */
        private fun small(glyph: String?): Int = when {
            glyph == null -> R.drawable.ic_bike
            glyph.startsWith("uturn") -> R.drawable.ic_turn_u
            glyph.endsWith("left") -> R.drawable.ic_turn_left
            glyph.endsWith("right") -> R.drawable.ic_turn_right
            else -> R.drawable.ic_straight
        }

        /** The turn arrow on a near-black tile, drawn from the same shapes as the app's Arrow.kt. */
        fun arrow(glyph: String, exit: Int, px: Int): Bitmap {
            val (g, mirror) = when {
                glyph == "left" -> "right" to true
                glyph == "uturn-right" -> "uturn-left" to true
                glyph != "uturn-left" && glyph.endsWith("-left") -> glyph.removeSuffix("-left") + "-right" to true
                else -> glyph to false
            }
            val d = G[g] ?: G.getValue("straight")
            val bmp = Bitmap.createBitmap(px, px, Bitmap.Config.ARGB_8888)
            val cv = Canvas(bmp)
            val bg = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0xFF141416.toInt() }
            cv.drawRoundRect(RectF(0f, 0f, px.toFloat(), px.toFloat()), px * 0.22f, px * 0.22f, bg)
            val k = px * 0.72f / 124f
            cv.save()
            cv.translate((px - 100f * k) / 2f, (px - 124f * k) / 2f)
            cv.scale(k, k)
            if (mirror) cv.scale(-1f, 1f, 50f, 0f)
            val ink = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = 0xFFFFFFFF.toInt(); style = Paint.Style.STROKE; strokeWidth = 11f
                strokeCap = Paint.Cap.ROUND; strokeJoin = Paint.Join.ROUND
            }
            val faint = Paint(ink).apply { alpha = 90 }
            fun p(s: String) = PathParser.createPathFromPathData(s)
            when (d.kind) {
                "flag" -> {
                    cv.drawPath(p("M30 112V14"), ink)
                    cv.drawPath(p("M30 16H82L70 34L82 52H30Z"), Paint(ink).apply { style = Paint.Style.FILL })
                }
                "ferry", "train", "wrong" -> cv.drawPath(p("M50 112V18M27 41L50 18L73 41"), ink)
                else -> {
                    d.f?.let { cv.drawPath(p(it), faint) }
                    if (d.c) cv.drawOval(RectF(28f, 36f, 72f, 80f), Paint(faint).apply { strokeWidth = 6f })
                    cv.drawPath(p(d.b), ink)
                    cv.drawPath(p(d.h), ink)
                }
            }
            cv.restore()
            if (d.c && exit > 0) {
                val t = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    color = 0xFFFFFFFF.toInt(); textSize = px * 0.2f; textAlign = Paint.Align.CENTER
                    typeface = android.graphics.Typeface.DEFAULT_BOLD
                }
                cv.drawText("$exit", px / 2f, px / 2f + px * 0.07f, t)
            }
            return bmp
        }
    }
}
