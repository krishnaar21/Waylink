package app.waylink.data

import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.content.FileProvider
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * A troubleshooting log the rider records on purpose (Krishna, 12-21): Settings › Help › Record a log, reproduce the
 * problem, then Stop and share sends a plain text file through the share sheet. It holds app events only (the
 * Bluetooth link, location, navigation, messages shown), never names, numbers, places or coordinates.
 */
object DiagLog {
    var on by mutableStateOf(false)
        private set
    var count by mutableIntStateOf(0)
        private set
    private val lines = ArrayList<String>()
    private var started = 0L
    private const val MAX = 5000
    private val clock = SimpleDateFormat("HH:mm:ss.SSS", Locale.US)

    @Synchronized
    fun start(version: String) {
        lines.clear(); count = 0; started = System.currentTimeMillis(); on = true
        note("Waylink $version on ${Build.MANUFACTURER} ${Build.MODEL}, Android ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})")
        note("Recording started")
    }

    /** Adds one line while recording; does nothing otherwise. */
    @Synchronized
    fun note(text: String) {
        if (!on) return
        if (lines.size >= MAX) lines.subList(0, lines.size - MAX + 1).clear()
        lines.add("${clock.format(Date())}  $text")
        count = lines.size
    }

    /** Ends the recording and opens the share sheet with the file. False if it couldn't. */
    fun stopAndShare(ctx: Context): Boolean = runCatching {
        note("Recording stopped after ${(System.currentTimeMillis() - started) / 1000} s")
        val text = synchronized(this) { on = false; lines.joinToString("\n") + "\n" }
        val stamp = SimpleDateFormat("yyyy-MM-dd-HHmm", Locale.US).format(Date(started))
        val dir = File(ctx.cacheDir, "share").apply { mkdirs() }
        val file = File(dir, "waylink-log-$stamp.txt").apply { writeText(text) }
        val uri = FileProvider.getUriForFile(ctx, ctx.packageName + ".files", file)
        val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_STREAM, uri)
            .putExtra(Intent.EXTRA_SUBJECT, "Waylink log").addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        ctx.startActivity(Intent.createChooser(send, "Share the log").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        true
    }.getOrDefault(false)

    @Synchronized
    fun discard() { on = false; lines.clear(); count = 0 }
}
