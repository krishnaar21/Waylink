package app.waylink

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import app.waylink.core.AppState
import app.waylink.core.Sample
import app.waylink.core.freshState
import app.waylink.data.Live
import app.waylink.ui.alerts.AlertsScreen
import app.waylink.ui.components.grain
import app.waylink.ui.fuel.FuelScreen
import app.waylink.ui.logbook.LogbookScreen
import app.waylink.ui.rides.RidesScreen
import app.waylink.ui.route.RouteScreen
import app.waylink.ui.shell.ProfileScreen
import app.waylink.ui.shell.SettingsScreen
import app.waylink.ui.shell.Tab
import app.waylink.ui.shell.TabBar
import app.waylink.ui.theme.W
import app.waylink.ui.theme.WaylinkTheme
import app.waylink.ui.today.TodayScreen
import com.github.takahirom.roborazzi.captureRoboImage
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.lang.reflect.Proxy

/**
 * Renders each screen with the sample data at the web app's 390 dp phone width (1 px per dp), so the
 * pictures can be laid next to web-v0 screenshots. Run: ./gradlew :app:recordRoborazziDebug
 */
@RunWith(AndroidJUnit4::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w390dp-h1900dp-mdpi")
class ScreenshotTest {
    init { app.waylink.ui.theme.Motion.still = true }

    private val sample: AppState = Sample.seed(freshState()).copy(onboarded = true)
    private val live = Live()

    /** Every action does nothing: these are pictures. */
    private inline fun <reified T> noop(): T =
        Proxy.newProxyInstance(T::class.java.classLoader, arrayOf(T::class.java)) { _, _, _ -> null } as T

    private fun shot(name: String, theme: String = "auto", tab: Tab? = null, content: @Composable () -> Unit) =
        captureRoboImage("build/shots/$name.png") {
            WaylinkTheme(theme, sample.settings.accent) {
                Box(Modifier.fillMaxSize().background(W.c.bg).grain()) {
                    content()
                    if (tab != null) TabBar(tab, sample, live, Modifier.align(Alignment.BottomCenter)) {}
                }
            }
        }

    /** The two tab bar styles on a phone-sized screen, with content running under the bar. */
    private fun navShot(name: String, theme: String, tab: Tab, classic: Boolean, content: @Composable () -> Unit) =
        captureRoboImage("build/shots/navbar-${if (classic) "classic" else "pill"}-$name.png") {
            WaylinkTheme(theme, sample.settings.accent) {
                Box(Modifier.fillMaxWidth().height(844.dp).background(W.c.bg).grain()) {
                    content()
                    TabBar(tab, sample, live, Modifier.align(Alignment.BottomCenter), classic = classic) {}
                }
            }
        }

    @Config(qualifiers = "w390dp-h844dp-mdpi") @Test fun navPillToday() = navShot("today", "auto", Tab.TODAY, false) { TodayScreen(sample, live, noop(), 80.dp) }
    @Config(qualifiers = "w390dp-h844dp-mdpi") @Test fun navClassicToday() = navShot("today", "auto", Tab.TODAY, true) { TodayScreen(sample, live, noop(), 80.dp) }
    @Config(qualifiers = "w390dp-h844dp-mdpi") @Test fun navPillTodayDark() = navShot("today-dark", "sketchdark", Tab.TODAY, false) { TodayScreen(sample, live, noop(), 80.dp) }
    @Config(qualifiers = "w390dp-h844dp-mdpi") @Test fun navClassicTodayDark() = navShot("today-dark", "sketchdark", Tab.TODAY, true) { TodayScreen(sample, live, noop(), 80.dp) }
    @Config(qualifiers = "w390dp-h844dp-mdpi") @Test fun navPillRides() = navShot("rides", "auto", Tab.RIDE, false) { RidesScreen(sample, live, noop(), 80.dp) }
    @Config(qualifiers = "w390dp-h844dp-mdpi") @Test fun navPillSettingsDark() = navShot("settings-dark", "sketchdark", Tab.SETTINGS, false) { SettingsScreen(sample, live, noop(), 80.dp) }


    /** The floating tab bar (icons only, the current tab in ink) over Today, light and dark, phone height. */
    private fun floatShot(name: String, theme: String, min: Boolean = false) = captureRoboImage("build/shots/navbar-float-$name.png") {
        WaylinkTheme(theme, sample.settings.accent) {
            Box(Modifier.fillMaxWidth().height(844.dp).background(W.c.bg).grain()) {
                TodayScreen(sample, live, noop(), 80.dp)
                TabBar(Tab.TODAY, sample, live, Modifier.align(Alignment.BottomCenter), floating = true, minimized = min) {}
            }
        }
    }
    @Config(qualifiers = "w390dp-h844dp-mdpi") @Test fun navFloatToday() = floatShot("today", "auto")
    @Config(qualifiers = "w390dp-h844dp-mdpi") @Test fun navFloatTodayDark() = floatShot("today-dark", "sketchdark")
    @Config(qualifiers = "w390dp-h844dp-mdpi") @Test fun navFloatMin() = floatShot("min", "auto", min = true)
    @Config(qualifiers = "w390dp-h844dp-mdpi") @Test fun navFloatMinDark() = floatShot("min-dark", "sketchdark", min = true)

    /** The Quick actions sheet body on the sheet colour. */
    @Test fun quickSheet() = shot("quick-sheet") {
        androidx.compose.foundation.layout.Column(Modifier.fillMaxWidth().background(W.c.sheet).padding(horizontal = 20.dp, vertical = 16.dp)) {
            app.waylink.ui.shell.QuickBody(sample, live, noop(), noop())
        }
    }

    @Test fun today() = shot("today", tab = Tab.TODAY) { TodayScreen(sample, live, noop(), 80.dp) }
    @Test fun todayDark() = shot("today-dark", "sketchdark", Tab.TODAY) { TodayScreen(sample, live, noop(), 80.dp) }
    @Test fun logbook() = shot("logbook", tab = Tab.TODAY) { LogbookScreen(sample, noop(), 80.dp) }
    @Test fun fuel() = shot("fuel", tab = Tab.TODAY) { FuelScreen(sample, noop(), 80.dp) }
    @Test fun trips() = shot("trips", tab = Tab.RIDE) { RidesScreen(sample, live, noop(), 80.dp) }
    @Test fun route() = shot("route", tab = Tab.RIDE) { RouteScreen(sample, live, noop(), {}, 80.dp) }
    @Test fun bike() = shot("bike", tab = Tab.BIKE) { app.waylink.ui.shell.BikeScreen(sample, live, 80.dp, {}, {}) }
    @Test fun alerts() = shot("alerts", tab = Tab.ALERTS) { AlertsScreen(sample, live, noop(), 80.dp) }
    @Test fun alertsRecent() = shot("alerts-recent", tab = Tab.ALERTS) { AlertsScreen(sample, live, noop(), 80.dp, startTab = "recent") }
    @Test fun settings() = shot("settings", tab = Tab.SETTINGS) { SettingsScreen(sample, live, noop(), 80.dp) }
    /** The Settings groups, each on its own page. */
    @Test fun settingsPages() = listOf("riding", "phone", "look", "data", "help").forEach { k ->
        shot("settings-$k", tab = Tab.SETTINGS) { app.waylink.ui.shell.SettingsPage("set:$k", sample, live, noop(), 80.dp, back = {}) }
    }
    @Test fun settingsDark() = shot("settings-dark", "sketchdark", Tab.SETTINGS) { SettingsScreen(sample, live, noop(), 80.dp) }
    // A phone-sized box: the shared 1900 dp canvas would push the slide text and buttons off the bottom.
    @Test fun onboarding() = shot("onboarding") { Box(Modifier.height(844.dp)) { app.waylink.ui.onboarding.Onboarding(freshState(), noop()) } }
    @Test fun splash() = shot("splash") { Box(Modifier.height(844.dp)) { app.waylink.ui.components.Splash(1) {} } }
    @Test fun loading() = shot("loading") { Box(Modifier.height(844.dp)) { app.waylink.ui.components.LoadingScreen("Loading your garage") } }
    /** Other looks: the road progress style, Glow icons, every theme listed, Bluetooth frames on Route. */
    @Test fun todayRoad() {
        val alt = sample.copy(settings = sample.settings.copy(progress = "road", icons = "duo"))
        captureRoboImage("build/shots/today-road.png") {
            WaylinkTheme("auto", alt.settings.accent, progress = "road", icons = "duo") {
                Box(Modifier.fillMaxSize().background(W.c.bg).grain()) { TodayScreen(alt, live, noop(), 80.dp) }
            }
        }
    }
    @Test fun settingsAll() {
        val alt = sample.copy(settings = sample.settings.copy(devUnlocked = true, theme = "obsidian", devFrames = true, font = "fraunces", bodyFont = "atkinson"))
        captureRoboImage("build/shots/settings-allthemes.png") {
            WaylinkTheme("obsidian", alt.settings.accent, "fraunces", "atkinson", icons = "fill") {
                Box(Modifier.fillMaxSize().background(W.c.bg).grain()) { SettingsScreen(alt, live.copy(scenario = "edge"), noop(), 80.dp) }
            }
        }
    }
    @Test fun routeFrames() {
        val alt = sample.copy(settings = sample.settings.copy(devFrames = true))
        val frame = app.waylink.core.Protocol.tbtFrame(2, 350.0, 12_400.0, 4, 35, false, 0, "MG Road")
        shot("route-frames", tab = Tab.RIDE) { RouteScreen(alt, live.copy(lastFrame = "Turn" to frame, frameCount = 42), noop(), {}, 80.dp) }
    }
    /** Every theme on the busiest screens, to check contrast and consistency side by side. */
    // Placeholder ad slots, to judge the placements (the theme matrix that sat here did its job and is gone).
    private val withAds get() = sample.copy(settings = sample.settings.copy(adRides = true, adLists = true, adTop = true))
    /** The plan pictures at full card width, Friend, Backer and Patron top to bottom. */
    @Test fun planPictures() = shot("plan-pictures") {
        androidx.compose.foundation.layout.Column(androidx.compose.ui.Modifier.fillMaxSize().background(W.c.bg).padding(16.dp), verticalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(12.dp)) {
            app.waylink.data.Support.TIERS.forEach { t ->
                app.waylink.ui.shell.PlanArt(t, androidx.compose.ui.Modifier.fillMaxWidth().height(132.dp))
            }
        }
    }
    @Test fun adsToday() = shot("ads-today") { TodayScreen(withAds, live, noop(), 80.dp) }
    @Test fun adsRides() = shot("ads-rides") { RidesScreen(withAds, live, noop(), 80.dp) }
    @Test fun adsFuel() = shot("ads-fuel") { FuelScreen(withAds, noop(), 80.dp) }
    @Test fun adsService() = shot("ads-service") { app.waylink.ui.logbook.LogbookScreen(withAds, noop(), 80.dp) }
    @Test fun profile() = shot("profile", tab = Tab.SETTINGS) { ProfileScreen(sample, {}, {}, {}, 80.dp) }

    /** Developer preview states: a brand-new rider and the edge cases, for every tab, plus ride mode. */
    private fun states(kind: String) {
        val st = app.waylink.core.scenarioState(kind, sample)
        val lv = live.copy(scenario = kind)
        fun one(n: String, tab: Tab, body: @Composable () -> Unit) = captureRoboImage("build/shots/$kind-$n.png") {
            WaylinkTheme("auto", st.settings.accent) {
                Box(Modifier.fillMaxSize().background(W.c.bg).grain()) {
                    body()
                    TabBar(tab, st, lv, Modifier.align(Alignment.BottomCenter)) {}
                }
            }
        }
        one("today", Tab.TODAY) { TodayScreen(st, lv, noop(), 80.dp) }
        one("route", Tab.RIDE) { RouteScreen(st, lv, noop(), {}, 80.dp) }
        one("rides", Tab.RIDE) { RidesScreen(st, lv, noop(), 80.dp) }
        one("alerts", Tab.ALERTS) { AlertsScreen(st, lv, noop(), 80.dp) }
        one("settings", Tab.SETTINGS) { SettingsScreen(st, lv, noop(), 80.dp) }
        one("fuel", Tab.TODAY) { FuelScreen(st, noop(), 80.dp) }
        one("logbook", Tab.TODAY) { LogbookScreen(st, noop(), 80.dp) }
        one("profile", Tab.SETTINGS) { ProfileScreen(st, {}, {}, {}, 80.dp) }
    }
    @Test fun emptyStates() = states("empty")
    @Test fun edgeStates() = states("edge")
    @Test fun rideMode() = shot("ride-mode") { Box(Modifier.height(844.dp)) { app.waylink.ui.shell.RideMode(sample, live.copy(speed = 62, battery = 100)) {} } }

    /** Ride with Waylink: En route with grouped next turns, ride mode near a roundabout, and the arrival card. */
    private val wayLive get() = live.copy(speed = 38, nav = app.waylink.data.Nav("way", 0, "ROUNDABOUT_RIGHT", 240.0, 6200.0, "Gowrelly Road",
        "At the roundabout, take the 3rd exit onto Gowrelly Pratap Singaram Road", 3, System.currentTimeMillis() + 14 * 60_000))
    private val wayUi = app.waylink.data.WayUi(via = "NH 65", steps = listOf(
        app.waylink.core.WayStep("ROUNDABOUT_RIGHT", 3, "At the roundabout, take the 3rd exit onto Gowrelly Pratap Singaram Road", "Gowrelly Road", 240.0),
        app.waylink.core.WayStep("TURN_LEFT", 0, "Turn left onto Kothapet Main Road", "Kothapet Main Road", 1100.0),
        app.waylink.core.WayStep("KEEP_RIGHT", 0, "Keep right onto Mehdipatnam Flyover", "Mehdipatnam Flyover", 2600.0),
        app.waylink.core.WayStep("TURN_SLIGHT_LEFT", 0, "Slight left onto Inner Ring Road", "Inner Ring Road", 4300.0),
        app.waylink.core.WayStep("DESTINATION_REACHED", 0, "Arrive at Charminar", "", 6200.0),
    ), options = listOf(app.waylink.data.RouteOption(0, "Inner Ring Road", 7.1, 18)),
        places = mapOf(0 to ("Hyderabad" to "LB Nagar"), 1 to ("Hyderabad" to "Kothapet"), 2 to ("Hyderabad" to "Mehdipatnam"), 3 to ("Hyderabad" to "Mehdipatnam"), 4 to ("Hyderabad" to "Charminar")))
    @Test fun routeWay() = shot("route-way", tab = Tab.RIDE) { RouteScreen(sample, wayLive, noop(), {}, 80.dp, wayUi) }
    @Test fun rideModeWay() = shot("ride-mode-way") { Box(Modifier.height(844.dp)) { app.waylink.ui.shell.RideMode(sample, wayLive, way = wayUi) {} } }
    @Test fun routeArrived() = shot("route-arrived", tab = Tab.RIDE) {
        RouteScreen(sample, live, noop(), {}, 80.dp, app.waylink.data.WayUi(arrival = app.waylink.data.Arrival("Charminar", 6240.0, 1260.0, System.currentTimeMillis(), false)))
    }
}
