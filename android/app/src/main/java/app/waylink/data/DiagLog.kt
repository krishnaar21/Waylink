package app.waylink.data

import android.app.DownloadManager
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.content.FileProvider
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * A troubleshooting log the rider records on purpose (Krishna, 12-21): Settings › Record a log asks first, then notes
 * what the app does while the problem is repeated. Stop saves it and opens the share sheet; after 20 minutes it stops
 * and saves by itself. App events only (the Bluetooth link, location, navigation, messages shown), never names,
 * numbers, places or coordinates. Files go to Downloads/Waylink (Android 10+), else the app's own files folder.
 */
object DiagLog {
    const val LIMIT_MS = 20 * 60 * 1000L
    var on by mutableStateOf(false)
        private set
    var count by mutableIntStateOf(0)
        private set
    var started by mutableLongStateOf(0L)
        private set
    private val lines = ArrayList<String>()
    private const val MAX = 5000
    private val clock = SimpleDateFormat("HH:mm:ss.SSS", Locale.US)
    private val main = Handler(Looper.getMainLooper())
    private var auto: Runnable? = null

    /** [onAuto] gets the saved file when the 20-minute limit stops the recording. */
    fun start(ctx: Context, version: String, onAuto: (Uri) -> Unit) {
        val app = ctx.applicationContext
        synchronized(this) { lines.clear(); count = 0; started = System.currentTimeMillis(); on = true }
        note("Waylink $version on ${Build.MANUFACTURER} ${Build.MODEL}, Android ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})")
        note("Recording started")
        auto?.let(main::removeCallbacks)
        auto = Runnable {
            if (!on) return@Runnable
            note("Stopped by itself after 20 minutes")
            save(app)?.let(onAuto)
        }.also { main.postDelayed(it, LIMIT_MS) }
    }

    /** Adds one line while recording; does nothing otherwise. */
    @Synchronized
    fun note(text: String) {
        if (!on) return
        if (lines.size >= MAX) lines.subList(0, lines.size - MAX + 1).clear()
        lines.add("${clock.format(Date())}  $text")
        count = lines.size
    }

    /** Ends the recording and writes the file. Null if it couldn't be written. */
    fun save(ctx: Context): Uri? = runCatching {
        note("Recording stopped after ${(System.currentTimeMillis() - started) / 1000} s")
        auto?.let(main::removeCallbacks); auto = null
        val text = synchronized(this) { on = false; lines.joinToString("\n") + "\n" }
        val name = "waylink-log-${SimpleDateFormat("yyyy-MM-dd-HHmm", Locale.US).format(Date(started))}.txt"
        if (Build.VERSION.SDK_INT >= 29) {
            val v = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, name)
                put(MediaStore.Downloads.MIME_TYPE, "text/plain")
                put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS + "/Waylink")
            }
            val uri = ctx.contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, v) ?: error("no uri")
            ctx.contentResolver.openOutputStream(uri)?.use { it.write(text.toByteArray()) } ?: error("no stream")
            uri
        } else {
            val dir = File(ctx.cacheDir, "share").apply { mkdirs() }
            val f = File(dir, name).apply { writeText(text) }
            FileProvider.getUriForFile(ctx, ctx.packageName + ".files", f)
        }
    }.getOrNull()

    /** Stop: saves the file, then opens the share sheet with it. False if either failed. */
    fun stopAndShare(ctx: Context): Boolean {
        val uri = save(ctx) ?: return false
        return runCatching {
            val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_STREAM, uri)
                .putExtra(Intent.EXTRA_SUBJECT, "Waylink log").addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            ctx.startActivity(Intent.createChooser(send, "Share the log").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            true
        }.getOrDefault(false)
    }

    /** Opens the saved log; the Downloads list if no app opens text files. */
    fun open(ctx: Context, uri: Uri) {
        runCatching {
            ctx.startActivity(Intent(Intent.ACTION_VIEW).setDataAndType(uri, "text/plain")
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK))
        }.onFailure {
            runCatching { ctx.startActivity(Intent(DownloadManager.ACTION_VIEW_DOWNLOADS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
        }
    }

    fun discard() {
        auto?.let(main::removeCallbacks); auto = null
        synchronized(this) { on = false; lines.clear(); count = 0 }
    }
}
