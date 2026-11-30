package app.waylink.data

import android.content.Context
import android.content.Intent

/**
 * WhatsApp (com.whatsapp) and WhatsApp Business (com.whatsapp.w4b). When the phone has both, the rider picks once
 * which one Waylink opens; Settings → Phone → "WhatsApp opens" changes it later.
 */
object WhatsApps {
    const val PERSONAL = "com.whatsapp"
    const val BUSINESS = "com.whatsapp.w4b"

    private fun launch(ctx: Context, pkg: String): Intent? =
        runCatching { ctx.packageManager.getLaunchIntentForPackage(pkg) }.getOrNull()

    fun has(ctx: Context, pkg: String) = launch(ctx, pkg) != null

    /** Both apps are installed, so there is a choice to make. */
    fun both(ctx: Context) = has(ctx, PERSONAL) && has(ctx, BUSINESS)

    fun pkgOf(choice: String) = if (choice == "business") BUSINESS else PERSONAL

    /** True when the rider still has to choose (both installed, nothing saved). */
    fun mustAsk(ctx: Context, choice: String) = choice.isEmpty() && both(ctx)

    /**
     * The launch intent for the chosen app. With only one installed that one opens whatever was saved,
     * so uninstalling one app never leaves the button dead.
     */
    fun intent(ctx: Context, choice: String): Intent? {
        val first = pkgOf(choice)
        val other = if (first == PERSONAL) BUSINESS else PERSONAL
        return launch(ctx, first) ?: launch(ctx, other)
    }

    /** Opens the chosen WhatsApp; false when neither is on the phone. */
    fun open(ctx: Context, choice: String): Boolean {
        val i = intent(ctx, choice) ?: return false
        return runCatching { ctx.startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }.isSuccess
    }
}
