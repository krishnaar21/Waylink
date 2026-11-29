package app.waylink.data

import android.content.Context
import android.graphics.Bitmap
import app.waylink.core.Sticker
import com.google.android.gms.common.moduleinstall.ModuleInstall
import com.google.android.gms.common.moduleinstall.ModuleInstallRequest
import com.google.android.gms.tasks.Task
import com.google.mlkit.common.MlKitException
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.segmentation.subject.SubjectSegmentation
import com.google.mlkit.vision.segmentation.subject.SubjectSegmenterOptions
import kotlinx.coroutines.delay
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withTimeoutOrNull
import java.io.File
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

/**
 * Turns a bike photo into a sticker, on the phone: Google's subject cut-out (ML Kit, run by Play services, free
 * and offline once its small model is on the phone) finds the bike, then [Sticker] adds the white border and
 * shadow. Runs once when a photo is picked; the original is kept so the cut-out can be undone or made again.
 * iOS can do the same with Vision's VNGenerateForegroundInstanceMaskRequest and the same [Sticker] steps.
 */
object StickerMaker {
    /** A sticker file, by name, so the app knows to show it whole instead of cropping it like a photo. */
    fun isSticker(path: String?) = path != null && File(path).name.startsWith("sticker-")

    /** The sticker, or null when there's no clear bike, Play services is missing, or it takes too long. */
    suspend fun make(ctx: Context, src: Bitmap): Bitmap? = withTimeoutOrNull(30_000) {
        val seg = SubjectSegmentation.getClient(SubjectSegmenterOptions.Builder().enableForegroundConfidenceMask().build())
        try {
            // Normally the model came with the app (manifest); a sideloaded build fetches it now, the first time.
            runCatching { ModuleInstall.getClient(ctx).installModules(ModuleInstallRequest.newBuilder().addApi(seg).build()) }
            val bmp = if (src.config == Bitmap.Config.ARGB_8888 && src.isMutable) src else src.copy(Bitmap.Config.ARGB_8888, false)
            var tries = 0
            var result: com.google.mlkit.vision.segmentation.subject.SubjectSegmentationResult? = null
            while (result == null) {
                try { result = seg.process(InputImage.fromBitmap(bmp, 0)).await() }
                catch (e: MlKitException) { if (e.errorCode != MlKitException.UNAVAILABLE || ++tries > 20) throw e; delay(1200) }
            }
            val buf = result.foregroundConfidenceMask ?: return@withTimeoutOrNull null
            val w = bmp.width; val h = bmp.height
            val mask = FloatArray(w * h); buf.rewind(); buf.get(mask)
            val px = IntArray(w * h); bmp.getPixels(px, 0, w, 0, 0, w, h)
            val out = Sticker.make(Sticker.Img(w, h, px), mask) ?: return@withTimeoutOrNull null
            Bitmap.createBitmap(out.px, out.w, out.h, Bitmap.Config.ARGB_8888)
        } catch (e: Exception) {
            if (e is kotlinx.coroutines.CancellationException) throw e
            null
        } finally {
            seg.close()
        }
    }

    /** Saves a sticker next to the rider's other photos; WebP keeps the see-through edge and stays small. */
    fun save(ctx: Context, sticker: Bitmap): String {
        val webp = android.os.Build.VERSION.SDK_INT >= 30
        val f = File(ctx.filesDir, "sticker-${System.currentTimeMillis()}." + if (webp) "webp" else "png")
        f.outputStream().use {
            @Suppress("DEPRECATION")
            if (webp) sticker.compress(Bitmap.CompressFormat.WEBP_LOSSY, 90, it) else sticker.compress(Bitmap.CompressFormat.PNG, 100, it)
        }
        return f.absolutePath
    }

    private suspend fun <T> Task<T>.await(): T = suspendCancellableCoroutine { k ->
        addOnSuccessListener { k.resume(it) }
        addOnFailureListener { k.resumeWithException(it) }
        addOnCanceledListener { k.cancel() }
    }
}
