package app.waylink.ui.shell

import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import app.waylink.core.AppState
import app.waylink.core.Fmt
import app.waylink.data.Live
import app.waylink.ui.components.Hairline
import app.waylink.ui.components.ListCard
import app.waylink.ui.components.ListRow
import app.waylink.ui.components.LocalBigRowIcons
import app.waylink.ui.components.Page
import app.waylink.ui.components.PageHead
import app.waylink.ui.components.SectionGap
import app.waylink.ui.components.SectionHead

/**
 * The Bike tab (Krishna, 2026-12-12): the bike card from Settings, then its care in one list: Logbook, Fuel and
 * Papers. Logbook and Fuel open as pages with a back button, so the bar keeps Bike lit.
 */
@Composable
internal fun BikeScreen(s: AppState, live: Live, bottom: Dp, page: (String) -> Unit, sheet: (String) -> Unit) {
    val f = remember(s.country.locale) { Fmt(s.country.locale) }
    val v = s.vehicle
    val due = remember(v) { app.waylink.core.needsYou(v) }
    val fs = remember(v) { app.waylink.core.fuelStats(v) }
    Page(bottom) {
        CompositionLocalProvider(LocalBigRowIcons provides true) {
            PageHead("Bike", "Care, fuel and papers")
            GarageCard(s, live, head = "This bike", sheet = sheet)

            SectionGap()
            SectionHead("Care")
            ListCard {
                ListRow("Logbook", "Service and checks", icon = "wrench", end = if (due == 0) "On time" else "$due due", onClick = { page("logbook") })
                Hairline(66.dp)
                ListRow(
                    "Fuel", if (fs.onReserve) "On reserve" else "Fill-ups and mileage", icon = "fuel",
                    end = fs.avg?.let { "${f.num(it, 1)} km/L" }, onClick = { page("fuel") },
                )
                Hairline(66.dp)
                ListRow("Papers", "RC, insurance, PUC", icon = "doc", onClick = { sheet("glovebox") })
            }
        }
    }
}
