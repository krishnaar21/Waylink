package app.waylink.ui.shell

import android.content.Intent
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.animation.core.animateFloat
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.foundation.clickable
import kotlinx.coroutines.launch
import android.net.Uri
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.DisposableEffect
import androidx.compose.ui.platform.LocalView
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.Crossfade
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.role
import dev.chrisbanes.haze.HazeProgressive
import dev.chrisbanes.haze.HazeState
import dev.chrisbanes.haze.hazeEffect
import dev.chrisbanes.haze.hazeSource
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.onLongClick
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.waylink.core.AppState
import app.waylink.data.AppViewModel
import app.waylink.data.LinkState
import app.waylink.data.Live
import app.waylink.ui.components.CircleBtn
import app.waylink.ui.components.Txt
import app.waylink.ui.components.Btn
import app.waylink.ui.components.BtnKind
import app.waylink.ui.components.Ic
import androidx.compose.ui.text.font.FontWeight
import app.waylink.ui.components.ListRow
import app.waylink.ui.components.ListCard
import app.waylink.ui.components.Hairline
import app.waylink.ui.components.rowPress
import app.waylink.ui.components.swipeSides
import app.waylink.ui.components.Sheet
import app.waylink.ui.components.Txt
import app.waylink.ui.components.card
import app.waylink.ui.components.grain
import app.waylink.ui.components.pressable
import app.waylink.ui.fuel.FuelActions
import app.waylink.ui.fuel.FuelScreen
import app.waylink.ui.fuel.fuelSheet
import app.waylink.ui.alerts.AlertsActions
import app.waylink.ui.alerts.AlertsScreen
import app.waylink.ui.garage.GarageList
import app.waylink.ui.rides.RidesActions
import app.waylink.ui.rides.RidesScreen
import app.waylink.ui.rides.rideSheet
import app.waylink.ui.rides.RidesBody
import app.waylink.ui.logbook.LogbookActions
import app.waylink.ui.logbook.LogbookScreen
import app.waylink.ui.logbook.SheetNav
import app.waylink.ui.logbook.SheetSpec
import app.waylink.ui.logbook.logbookSheet
import app.waylink.ui.onboarding.Onboarding
import app.waylink.ui.onboarding.OnboardingActions
import app.waylink.ui.components.AutoClose
import app.waylink.ui.components.LoadingScreen
import app.waylink.ui.components.Splash
import app.waylink.ui.theme.T
import app.waylink.ui.theme.W
import app.waylink.ui.theme.WaylinkTheme
import app.waylink.ui.today.TodayActions
import app.waylink.ui.today.TodayScreen
import kotlinx.coroutines.delay

/**
 * Three tabs in the bar (Krishna, 2026-12-12): Today, Ride (Route and Rides on one page) and Bike (Logbook, Fuel,
 * Garage). Alerts opens from the bell on Today; Settings from the round button at the bar's end.
 */
enum class Tab(val key: String, val label: String, val icon: String, val bar: Boolean = true) {
    TODAY("today", "Today", "today"), RIDE("ride", "Ride", "route"), BIKE("bike", "Bike", "bike"),
    ALERTS("alerts", "Alerts", "alerts", false), SETTINGS("settings", "Settings", "settings", false),
}

/** The tabs in the bar, in order. Pill and Classic add Settings at the end, as they have no round button. */
internal val BAR_TABS = Tab.entries.filter { it.bar }

/** A tab by key; the old Route and Rides keys both open Ride. */
internal fun tabOf(key: String): Tab? = when (key) {
    "route", "trips", "rides" -> Tab.RIDE
    "logbook", "fuel", "garage" -> Tab.BIKE
    else -> Tab.entries.firstOrNull { it.key == key }
}

@Composable
fun AppRoot(vm: AppViewModel) {
    val s by vm.state.collectAsStateWithLifecycle()
    val live by vm.live.collectAsStateWithLifecycle()
    // Linked computers: check for changes made there while the app is on screen.
    androidx.lifecycle.compose.LifecycleResumeEffect(vm) { vm.onForeground(true); onPauseOrDispose { vm.onForeground(false) } }
    WaylinkTheme(s.settings.theme, s.settings.accent, s.settings.font, s.settings.bodyFont, s.settings.progress, s.settings.icons, s.settings.supporter) {
        val c = W.c
        Box(Modifier.fillMaxSize().background(c.bg).grain()) {
            Crossfade(s.onboarded, animationSpec = tween(260), label = "root") { onboarded ->
                if (!onboarded) Onboarding(s, object : OnboardingActions {
                    override fun sample() = vm.onboardSample()
                    override fun saveBike(model: String, plate: String, odo: Double, country: String) = vm.saveBike(model, plate, odo, country)
                    override fun saveAboutYou(avatar: String, name: String, city: String, blood: String, iceName: String, icePhone: String) =
                        vm.saveAboutYou(avatar, name, city, blood, iceName, icePhone)
                    override fun finish(simulated: Boolean) = vm.finishOnboarding(simulated)
                    override fun finishAndPair() = vm.finishOnboarding(false, pair = true)
                })
                else {
                    Main(s, live, vm)
                }
            }
            // Developer: onboarding as a preview over the app. Nothing it asks is saved.
            androidx.compose.animation.AnimatedVisibility(live.onbTest && s.onboarded, enter = fadeIn(tween(260)), exit = fadeOut(tween(260))) {
                BackHandler { vm.showOnboarding(false) }
                Box(Modifier.fillMaxSize().background(c.bg).grain()) {
                    Onboarding(app.waylink.core.freshState(), object : OnboardingActions {
                        override fun sample() = vm.showOnboarding(false)
                        override fun saveBike(model: String, plate: String, odo: Double, country: String) {}
                        override fun saveAboutYou(avatar: String, name: String, city: String, blood: String, iceName: String, icePhone: String) {}
                        override fun finish(simulated: Boolean) = vm.showOnboarding(false)
                    })
                }
            }
            androidx.compose.animation.AnimatedVisibility(live.loading != null, enter = fadeIn(tween(250)), exit = fadeOut(tween(250))) {
                LoadingScreen(live.loading ?: "Loading")
                AutoClose(live.loading ?: "", 3200) { vm.hideLoading() }
            }
            // The splash: 2 s at launch, 6 s (or a tap) from Developer; fades out over .35 s.
            androidx.compose.animation.AnimatedVisibility(live.splash > 0, enter = fadeIn(tween(1)), exit = fadeOut(tween(350))) {
                var shown by remember { mutableStateOf(live.splash) }
                if (live.splash > 0) shown = live.splash
                Splash(shown) { vm.hideSplash() }
                AutoClose(shown, if (shown == 1) 2050 else 6000) { vm.hideSplash() }
            }
            ToastHost(live, vm::clearToast)
        }
    }
}

@Composable
private fun Main(s: AppState, live: Live, vm: AppViewModel) {
    val way by vm.wayUi.collectAsStateWithLifecycle()
    val c = W.c
    val hostActivity = androidx.compose.ui.platform.LocalContext.current as? android.app.Activity
    var tab by rememberSaveable { mutableStateOf(Tab.TODAY) }
    // The last bar tab, so closing Settings or Alerts goes back to it.
    var backTab by rememberSaveable { mutableStateOf(Tab.TODAY) }
    LaunchedEffect(tab) { if (tab.bar) backTab = tab }
    // An inner page over the tabs (logbook, fuel, profile), like the web's pushed screens.
    var page by rememberSaveable { mutableStateOf<String?>(null) }
    // Open sheets, newest last, joined by newlines so the stack survives rotation.
    var stack by rememberSaveable { mutableStateOf("") }
    val sheets = stack.split('\n').filter { it.isNotEmpty() }
    val nav = object : SheetNav {
        override fun open(key: String) { stack = (sheets + key).joinToString("\n") }
        override fun back() { stack = sheets.dropLast(1).joinToString("\n") }
        override fun close() { stack = "" }
        override fun backTo(key: String) {
            val i = sheets.indexOf(key)
            stack = if (i < 0) "" else sheets.take(i + 1).joinToString("\n")
        }
    }
    val openSheet = { key: String -> stack = key }
    val soon = { what: String -> vm.toast("$what comes in the next Android build.") }
    val tabBarHeight = 88.dp
    // Predictive back (Krishna, 12-13: back should follow the system): while the edge swipe runs the page shrinks a
    // little and moves with the finger, like Android's own back preview; letting go plays the pop slide.
    var backP by remember { mutableStateOf(0f) }
    var backEdge by remember { mutableStateOf(0) }
    androidx.activity.compose.PredictiveBackHandler(page != null || (tab == Tab.ALERTS && page == null)) { progress ->
        try {
            progress.collect { e -> backEdge = e.swipeEdge; backP = e.progress }
            backP = 0f
            if (page != null) page = null else tab = backTab
        } catch (e: kotlin.coroutines.cancellation.CancellationException) {
            backP = 0f
            throw e
        }
    }
    // Recording asks for location the first time; the simulated bike needs none.
    // What to do once location is allowed: record a ride, or save where you parked.
    var pendingLoc by remember { mutableStateOf<(() -> Unit)?>(null) }
    val askLocation = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { granted ->
        if (granted.values.any { it }) pendingLoc?.invoke()
        else vm.toast("Location is off. Allow it in Android settings, or use the simulated bike.")
        pendingLoc = null
    }
    val needLocation = { then: () -> Unit ->
        if (live.simulated || vm.hasLocation()) then()
        else { pendingLoc = then; askLocation.launch(arrayOf(android.Manifest.permission.ACCESS_FINE_LOCATION, android.Manifest.permission.ACCESS_COARSE_LOCATION)) }
    }
    val beginRec = { needLocation { vm.startRecording() } }
    var searching by rememberSaveable { mutableStateOf(false) }
    /** Quick Actions and search targets: "tab:<key>", "page:<key>", "record", "ride", "weather", "search", else a sheet key. */
    val openKey: (String) -> Unit = { key ->
        when {
            key.startsWith("tab:") -> tabOf(key.drop(4))?.let { page = null; tab = it }
            key.startsWith("page:") -> page = key.drop(5)
            key == "record" -> beginRec()
            key == "ride" -> vm.openRideMode(true)
            key == "weather" -> { if (vm.live.value.weather !is app.waylink.data.Weather.State.Ready) vm.refreshWeather(); openSheet("weather") }
            key == "search" -> searching = true
            key == "fuel-go" -> needLocation { vm.goNearestPump() }
            key.startsWith("layout:") -> vm.setTileLayout(key.drop(7))
            else -> openSheet(key)
        }
    }
    val host = object : app.waylink.ui.shell.ExtraHost {
        override fun withLocation(then: () -> Unit) = needLocation(then)
        override fun startRec() = beginRec()
        override fun startRide() = needLocation { vm.startRecording(); vm.openRideMode(true) }
        override fun rideMode() = vm.openRideMode(true)
        override fun page(key: String) { stack = ""; page = key }
        override fun open(key: String) { stack = ""; openKey(key) }
    }
    // Ride mode opens by itself when you pass 15 km/h, if that's switched on.
    var wasSlow by remember { mutableStateOf(true) }
    LaunchedEffect(live.speed) {
        val fast = live.speed > 15
        if (fast && wasSlow && s.settings.autoRide && !live.rideMode) vm.openRideMode(true)
        wasSlow = !fast
    }
    // After the first link, ask once whether rides should start by themselves (web auto-ask).
    LaunchedEffect(live.link) {
        if (live.link == app.waylink.data.LinkState.CONNECTED && !s.settings.autoAsked && vm.takeAutoAsk()) {
            kotlinx.coroutines.delay(900)
            if (stack.isEmpty()) openSheet("auto-ask")
        }
    }
    // Once a day, with no bike linked or paired, Today offers to pair (web pair-intro nudge).
    val prefCtx = androidx.compose.ui.platform.LocalContext.current
    LaunchedEffect(tab, s.onboarded) {
        if (tab != Tab.TODAY || !s.onboarded || live.scenario != null) return@LaunchedEffect
        if (s.vehicle.bike.id != null || live.link != app.waylink.data.LinkState.IDLE) return@LaunchedEffect
        val prefs = prefCtx.getSharedPreferences("waylink-ui", android.content.Context.MODE_PRIVATE)
        val day = java.time.LocalDate.now().toString()
        if (prefs.getString("pair-nudge", null) == day) return@LaunchedEffect
        kotlinx.coroutines.delay(2600) // after the launch splash
        if (stack.isEmpty() && page == null) { prefs.edit().putString("pair-nudge", day).apply(); openSheet("pair-intro") }
    }
    // A sheet asked for from outside the tabs, e.g. "Pair your bike" at the end of onboarding.
    LaunchedEffect(live.ask) { live.ask?.let { kotlinx.coroutines.delay(350); openSheet(it); vm.clearAsk() } }
    // The screen stays on while a ride records, so GPS keeps flowing.
    val view = LocalView.current
    val awake = live.rec != null || (live.rideMode && s.settings.wakeLock)
    DisposableEffect(awake) { view.keepScreenOn = awake; onDispose { view.keepScreenOn = false } }
    // Settings and its sub-pages ("set:riding"…) share one set of actions.
    val computers = vm.computers.collectAsStateWithLifecycle().value.size
    val settingsAct = object : SettingsActions {
        override fun sheet(key: String) = openSheet(key)
        override fun page(key: String) { page = key }
        override fun help(key: String) = openSheet("help:$key")
        override fun toggle(key: String) = vm.toggleSetting(key)
        override fun setDisplay(on: Boolean) = vm.setDisplay(on)
        override fun setTabBar(key: String) = vm.setTabBar(key)
        override fun theme(key: String) = vm.setTheme(key)
        override fun accent(key: String) = vm.setAccent(key)
        override fun sim(on: Boolean) = if (on) vm.simOn() else vm.simOff()
        override fun soon(what: String) = vm.toast("$what comes in the next Android build.")
        override fun dev(key: String) = when (key) {
            "onboarding" -> vm.showOnboarding(true)
            "splash" -> vm.showSplash()
            "loading" -> vm.showLoading()
            "pair-all" -> openSheet("pick-all")
            // Android has no cached web build to fetch; reloading the screen keeps every bit of data.
            "refresh" -> { vm.showLoading("Refreshing"); hostActivity?.recreate(); Unit }
            else -> Unit
        }
        override fun scenario(key: String?) = vm.setScenario(key)
        override fun click(on: Boolean) = vm.uiClick(on)
        override fun tab(key: String) { tabOf(key)?.let { tab = it } }
        override fun unlockDev() {
            val on = !s.settings.devUnlocked
            vm.toggleSetting("devUnlocked")
            vm.toast(if (on) "Developer tools are on, at the end of Settings." else "Developer tools are hidden.")
        }
        // Hide also leaves a running preview (demo data), which kept the card on screen (Krishna, 12-13).
        override fun hideDev() {
            if (live.scenario != null) vm.setScenario(null)
            if (s.settings.devUnlocked) vm.toggleSetting("devUnlocked")
            vm.toast("Developer tools are hidden.")
        }
    }
    // Floating bar only: scrolling down shrinks it to one circle with the current tab. It opens again on a tap,
    // or by itself 5 s after the scrolling stops (Krishna, 2026-12-12), like iOS 26's tab bar minimize.
    var barMin by remember { mutableStateOf(false) }
    val barScope = androidx.compose.runtime.rememberCoroutineScope()
    val minScroll = remember {
        object : androidx.compose.ui.input.nestedscroll.NestedScrollConnection {
            var run = 0f
            var reopen: kotlinx.coroutines.Job? = null
            override fun onPostScroll(consumed: androidx.compose.ui.geometry.Offset, available: androidx.compose.ui.geometry.Offset, source: androidx.compose.ui.input.nestedscroll.NestedScrollSource): androidx.compose.ui.geometry.Offset {
                val dy = consumed.y
                // Pulled down past the top of the page: the tabs open again (Krishna, 2026-12-12).
                if (available.y > 0f) { reopen?.cancel(); run = 0f; barMin = false; return androidx.compose.ui.geometry.Offset.Zero }
                if (dy == 0f) return androidx.compose.ui.geometry.Offset.Zero
                // Count travel in one direction; a change of direction starts the count again.
                run = if ((dy < 0) == (run < 0)) run + dy else dy
                if (run < -60f) barMin = true
                if (barMin) {
                    reopen?.cancel()
                    reopen = barScope.launch { kotlinx.coroutines.delay(5000); barMin = false }
                }
                return androidx.compose.ui.geometry.Offset.Zero
            }
            override suspend fun onPostFling(consumed: androidx.compose.ui.unit.Velocity, available: androidx.compose.ui.unit.Velocity): androidx.compose.ui.unit.Velocity {
                // A fling that runs into the top of the page opens the tabs too.
                if (available.y > 0f) { reopen?.cancel(); run = 0f; barMin = false }
                return androidx.compose.ui.unit.Velocity.Zero
            }
        }
    }
    LaunchedEffect(tab, page) { barMin = false }
    val haze = remember { HazeState() }
    Box(Modifier.fillMaxSize()) {
        // The screens are the blur source: the tab bar blurs whatever scrolls under it.
        Box(Modifier.fillMaxSize().hazeSource(haze).then(if (s.settings.floatTabBar && !s.settings.classicTabBar) Modifier.nestedScroll(minScroll) else Modifier)) {
        // Pull down at the top of any tab: the wheel rolls and spins; Today fetches fresh weather.
        androidx.compose.runtime.CompositionLocalProvider(app.waylink.ui.components.LocalBarBack provides (s.settings.floatTabBar && !s.settings.classicTabBar && (page != null || tab == Tab.ALERTS))) {
        app.waylink.ui.components.PullToRefresh(stack.isEmpty() && !live.rideMode, onRefresh = { if (page == null) vm.pullRefresh(tab.key) }) {
        val backK by androidx.compose.animation.core.animateFloatAsState(backP, if (backP == 0f) tween(220) else androidx.compose.animation.core.snap(), label = "backp")
        AnimatedContent(
            page ?: tab.key,
            modifier = Modifier.graphicsLayer {
                // The system's back preview: up to 10 % smaller, shifted towards the swipe, corners rounding.
                val k = backK
                scaleX = 1f - 0.1f * k; scaleY = 1f - 0.1f * k
                translationX = (if (backEdge == androidx.activity.BackEventCompat.EDGE_RIGHT) -1f else 1f) * size.width * 0.06f * k
                shape = RoundedCornerShape((28 * k).dp); clip = k > 0f
            },
            transitionSpec = {
                val push = isPage(targetState) && !isPage(initialState)
                val pop = (isPage(initialState) && !isPage(targetState)) || initialState == Tab.ALERTS.key
                val ease = tween<androidx.compose.ui.unit.IntOffset>(380, easing = app.waylink.ui.theme.Spring)
                when {
                    // Push like a native stack (Krishna, 12-13): the page slides in from the right edge over the old
                    // one, which drifts 30 % left; a pop runs the same in reverse, the old page on top.
                    push -> (slideInHorizontally(ease) { it } togetherWith slideOutHorizontally(ease) { -(it * 0.3f).toInt() } + fadeOut(tween(380), targetAlpha = 0.85f))
                        .apply { targetContentZIndex = 1f }
                    pop -> (slideInHorizontally(ease) { -(it * 0.3f).toInt() } + fadeIn(tween(380), initialAlpha = 0.85f) togetherWith slideOutHorizontally(ease) { it })
                        .apply { targetContentZIndex = -1f }
                    // .view.fade-in: fadeIn .3s ease, up from 6 px (tabs, and back from a page)
                    // A touch quicker than web's .3 s and starting part-visible, so a tab tap reads as instant.
                    else -> (fadeIn(tween(200, easing = androidx.compose.animation.core.CubicBezierEasing(0.25f, 0.1f, 0.25f, 1f)), initialAlpha = 0.25f) +
                        slideInVertically(tween(200, easing = androidx.compose.animation.core.CubicBezierEasing(0.25f, 0.1f, 0.25f, 1f))) { it / 140 }) togetherWith fadeOut(tween(60))
                }
            },
            label = "screen",
        ) { key ->
            when (key) {
                "logbook" -> LogbookScreen(s, object : LogbookActions {
                    override fun back() { page = null }
                    override fun sheet(key: String) = openSheet(key)
                    override fun help(key: String) = openSheet("help:$key")
                    override fun toggleCheck(id: String) = vm.toggleCheck(id)
                    override fun deleteCheck(id: String) = vm.deleteCheck(id)
                    override fun addCheck(text: String) = vm.addCheck(text)
                }, tabBarHeight)
                "fuel" -> FuelScreen(s, object : FuelActions {
                    override fun back() { page = null }
                    override fun sheet(key: String) = openSheet(key)
                    override fun help(key: String) = openSheet("help:$key")
                }, tabBarHeight)
                Tab.TODAY.key -> TodayScreen(s, live, object : TodayActions {
                    override fun exitPreview() = vm.setScenario(null)
                    override fun garage() = openSheet("garage")
                    override fun sos() = openSheet("sos")
                    override fun pair() = openSheet("pair")
                    override fun pairNew() = openSheet("pair-intro")
                    override fun reconnect() = vm.reconnect()
                    override fun cancelLink() = vm.disconnect()
                    override fun ride() = vm.openRideMode(true)
                    override fun logbook() { page = "logbook" }
                    override fun service(id: String) = openSheet("svc:$id")
                    override fun alerts() { tab = Tab.ALERTS }
                    override fun fuel() { page = "fuel" }
                    override fun trip(which: String) = openSheet("trip:$which")
                    override fun rides() { tab = Tab.RIDE }
                    override fun glovebox() = openSheet("glovebox")
                    override fun weather() { if (live.weather !is app.waylink.data.Weather.State.Ready) vm.refreshWeather(); openSheet("weather") }
                    override fun readingsHelp() = openSheet("help:readings")
                    override fun open(key: String) = openKey(key)
                }, tabBarHeight)
                "profile" -> ProfileScreen(s, back = { page = null }, sheet = openSheet, help = { openSheet("help:$it") }, bottom = tabBarHeight)
                Tab.SETTINGS.key -> SettingsScreen(s, live, settingsAct, tabBarHeight, onFocused = vm::clearFocus, computers = computers)
                "set:riding", "set:phone", "set:look", "set:data", "set:help" ->
                    SettingsPage(key, s, live, settingsAct, tabBarHeight, back = { page = null }, onFocused = vm::clearFocus, computers = computers)
                // Ride: plan a route on top, then your rides on the same page (Krishna, 2026-12-12).
                Tab.RIDE.key -> app.waylink.ui.route.RouteScreen(s, live, vm, openSheet, tabBarHeight, way) {
                    RidesBody(s, live, object : RidesActions {
                        override fun record() = beginRec()
                        override fun endRide() = openSheet("rec-end")
                        override fun open(id: String) = openSheet("trip-detail:$id")
                        override fun chart(page: Int) = vm.setRideChart(page)
                        override fun sheet(key: String) = openSheet(key)
                        override fun rideTo(lat: Double, lng: Double, name: String) = vm.rideWithWaylink(lat, lng, name)
                        override fun rideToQuery(q: String) = vm.rideWithWaylink(q)
                    }, inRide = true)
                }
                Tab.BIKE.key -> BikeScreen(s, live, tabBarHeight, page = { page = it }, sheet = openSheet)
                else -> AlertsScreen(s, live, object : AlertsActions {
                    override fun clickSound() = vm.uiClick(true)
                    override fun swipeSound(dir: Int) = vm.uiSwipe(dir)
                    override fun go(target: String) {
                        val (kind, rest) = target.substringBefore(':') to target.substringAfter(':')
                        when (kind) {
                            "sheet" -> openSheet(rest)
                            "page" -> page = rest
                            "tab" -> { page = null; tab = tabOf(rest) ?: tab }
                        }
                    }
                    override fun sheet(key: String) = openSheet(key)
                    override fun help(key: String) = openSheet("help:$key")
                    override fun toggle(key: String) = vm.toggleAlert(key)
                    override fun relay(kind: String, name: String) = vm.relay(kind, name)
                    override fun press(kind: String) = vm.press(kind)
                }, tabBarHeight, onBack = { tab = backTab })
            }
        }
        }
        }
        }
        val shownTab = if (page == "logbook" || page == "fuel") Tab.BIKE else if (page == "profile" || page?.startsWith("set:") == true) Tab.SETTINGS else tab
        var skipTap by remember { mutableStateOf(0L) }
        // The tapped tab lights up on the very next frame; the screen swaps one frame later, so a heavy
        // screen never holds back the feedback under the finger.
        var tapTab by remember { mutableStateOf<Tab?>(null) }
        LaunchedEffect(tapTab) { tapTab?.let { androidx.compose.runtime.withFrameNanos { }; page = null; tab = it; tapTab = null } }
        // Back from Settings or Alerts goes to the tab you came from.
        // Alerts goes back through the predictive back above.
        BackHandler(page == null && stack.isEmpty() && tab == Tab.SETTINGS) { tab = backTab }
        val floatBar = s.settings.floatTabBar && !s.settings.classicTabBar
        val order = if (floatBar) BAR_TABS else BAR_TABS + Tab.SETTINGS
        // Alerts has no tab of its own: the bar shows Today, where its bell lives.
        val barTab = if (shownTab == Tab.ALERTS) Tab.TODAY else shownTab
        var lastTap by remember { mutableStateOf(0L) }
        val inner = page != null || tab == Tab.ALERTS
        // Riding (Krishna, 12-21): no tab bar, just a floating back button and End in the bottom corners.
        val riding = barTab == Tab.RIDE && page == null && live.nav != null
        if (riding) Row(
            Modifier.align(Alignment.BottomCenter).fillMaxWidth().windowInsetsPadding(WindowInsets.navigationBars).padding(start = 20.dp, end = 20.dp, bottom = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            CircleBtn("back", "Back to Today", { page = null; tab = Tab.TODAY }, size = 56.dp, iconSize = 24.dp)
            Spacer(Modifier.weight(1f))
            // The back button's look, with End in the theme's red: readable in light and dark (Krishna, 12-21).
            Row(
                Modifier.height(56.dp).clip(CircleShape).background(W.c.card).border(1.dp, W.c.line, CircleShape)
                    .pressable(label = "End route") { openSheet("nav-end") }.padding(horizontal = 20.dp),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Ic("stop", size = 18.dp, tint = W.c.red)
                Txt("End", T.body.copy(fontSize = 16.sp, fontWeight = androidx.compose.ui.text.font.FontWeight(650)), W.c.red)
            }
        }
        else TabBar(tapTab ?: barTab, s, live, Modifier.align(Alignment.BottomCenter), haze = haze, minimized = barMin || (floatBar && inner), sub = inner,
            quiet = barTab == Tab.RIDE && page == null && live.nav != null,
            // On an inner page (and Alerts) the bar stays folded to one back circle (Krishna, 2026-12-12/13).
            onExpand = { if (page != null) page = null else if (tab == Tab.ALERTS) tab = backTab else barMin = false }, onSwipe = { dir ->
            skipTap = android.os.SystemClock.uptimeMillis()
            order.getOrNull(order.indexOf(barTab) + dir)?.let { vm.uiSwipe(dir); tapTab = it }
        }, onCircle = {
            // The round button: + opens Quick actions on Today; elsewhere it opens Settings, and closes it again.
            when {
                barTab == Tab.TODAY && page == null -> searching = true
                barTab == Tab.SETTINGS -> { page = null; tab = backTab }
                else -> { page = null; tab = Tab.SETTINGS }
            }
        }, onCircleLong = { page = null; tab = Tab.SETTINGS }, fab = when {
            !floatBar -> null
            page == "logbook" -> "Add reminder" to { openSheet("svc-edit:new") }
            page == "fuel" -> "Log fuel" to { openSheet("fuel:new") }
            else -> null
        }) {
            val now = android.os.SystemClock.uptimeMillis()
            if (now - skipTap <= 400) return@TabBar
            // Tap Today twice to search (Krishna, 2026-12-12).
            if (it == Tab.TODAY && barTab == Tab.TODAY && page == null && now - lastTap < 350) searching = true
            else if (it != barTab || tab != it) tapTab = it
            else if (page != null) page = null
            lastTap = now
        }
        // .live-pill: while a ride records (or a route runs), a dark pill in the page header shows km and time;
        // tap it to go to Rides (or Route). Hidden on the tab that already shows it, on inner pages and in ride mode.
        val pRec = live.rec; val pNav = live.nav
        val pillOn = (pNav != null || pRec != null) && !live.rideMode && page == null && stack.isEmpty() &&
            !(tab == Tab.RIDE || tab == Tab.TODAY) // on Today it sits in the header row (Krishna, 12-21)
        androidx.compose.animation.AnimatedVisibility(
            pillOn, Modifier.align(Alignment.TopEnd),
            enter = fadeIn(tween(220)) + androidx.compose.animation.scaleIn(tween(350, easing = app.waylink.ui.theme.Spring), initialScale = 0.8f),
            exit = fadeOut(tween(160)),
        ) {
            // On Today it sits beside the 42 dp SOS button, centred on it; elsewhere it takes the header's top corner.
            LivePill(live, Modifier.windowInsetsPadding(WindowInsets.statusBars).padding(top = 22.dp, end = 20.dp)) {
                page = null; tab = Tab.RIDE
            }
        }
        // Quick actions open from the All shortcut on Today (the old + button is gone, Krishna 2026-12-12).

        // Search: a page of its own over everything, opened from the bar on Today.
        androidx.compose.animation.AnimatedVisibility(
            searching && !live.rideMode,
            enter = fadeIn(tween(180)) + slideInVertically(tween(260, easing = app.waylink.ui.theme.Spring)) { it / 30 },
            exit = fadeOut(tween(140)),
        ) {
            app.waylink.ui.today.SearchPage(s, onClose = { searching = false }) { key -> searching = false; openKey(key) }
        }

        // One sheet host. The top of the stack shows; the last one stays drawn while it slides away.
        val top = sheets.lastOrNull()
        val spec = top?.let { buildSheet(it, s, live, vm, nav, host) }
        var last by remember { mutableStateOf<SheetSpec?>(null) }
        var lastKey by remember { mutableStateOf("") }
        if (spec != null) { last = spec; lastKey = top ?: "" }
        if (top != null && spec == null) LaunchedEffect(top) { nav.back() }
        val shown = spec ?: last
        // Each open sheet keeps what was typed into it while another sits on top (Log fuel under the brim help),
        // and forgets it once it's closed.
        val kept = androidx.compose.runtime.saveable.rememberSaveableStateHolder()
        val held = remember { mutableSetOf<String>() }
        LaunchedEffect(stack) { held.filter { it !in sheets }.forEach { kept.removeState(it); held.remove(it) } }
        // Dismissing an explainer stacked on another sheet goes back to that sheet; anything else closes all.
        val info = top != null && sheets.size > 1 && (top.startsWith("help:") || top.startsWith("cluster:"))
        Sheet(spec != null, if (info) nav::back else nav::close, shown?.title ?: "", null, // one short headline per sheet, no sub line
            onBack = if (sheets.size > 1) nav::back else null, key = lastKey, minHeight = shown?.minHeight ?: androidx.compose.ui.unit.Dp.Unspecified) {
            if (shown != null) {
                held += lastKey
                androidx.compose.runtime.key(lastKey) { kept.SaveableStateProvider(lastKey) { shown.content.invoke(this) } }
            }
        }

        androidx.compose.animation.AnimatedVisibility(live.rideMode, enter = fadeIn(tween(220)), exit = fadeOut(tween(200))) {
            RideMode(s, live, way = way, onSettings = { vm.gotoRiding(); tab = Tab.SETTINGS; page = "set:riding" }) { vm.openRideMode(false) }
        }
        androidx.compose.animation.AnimatedVisibility(live.call != null, enter = fadeIn(tween(200)), exit = fadeOut(tween(200))) {
            CallOverlay(live, vm::answerCall, vm::declineCall, vm::endCall)
        }
        // The crash countdown sits over everything, calls included.
        live.crash?.let { since -> CrashOverlay(s, since, live.crashTest, vm::crashOk, vm::callForHelp) }
    }
}

private val PAGES = setOf("logbook", "fuel", "profile")
/** Inner pages slide in from the side: Logbook, Fuel, Profile and the Settings groups. */
private fun isPage(k: String) = k in PAGES || k.startsWith("set:")

/** Every sheet the app can show, by key ("svc:<id>", "help:reminders", "garage"). */
internal fun buildSheet(key: String, s: AppState, live: Live, vm: AppViewModel, nav: SheetNav, host: ExtraHost): SheetSpec? {
    logbookSheet(key, s, vm, nav)?.let { return it }
    fuelSheet(key, s, vm, nav)?.let { return it }
    rideSheet(key, s, live, vm, nav)?.let { return it }
    settingsSheet(key, s, live, vm, nav)?.let { return it }
    devSheet(key, s, live, vm, nav, host)?.let { return it }
    linkSheet(key, s, live, vm, nav)?.let { return it }
    extraSheet(key, s, live, vm, nav, host)?.let { return it }
    app.waylink.ui.route.routeSheet(key, s, live, vm, nav)?.let { return it }
    app.waylink.ui.route.navSheet(key, s, live, vm, nav, host)?.let { return it }
    val arg = key.substringAfter(':', "")
    return when (key.substringBefore(':')) {
        "garage" -> SheetSpec("Your bikes", "Garage") {
            GarageList(s, onPick = { vm.switchVehicle(it); nav.close() }, onAdd = { nav.open("vehicle:new") })
        }
        "sos" -> SheetSpec("SOS", "Emergency · ${s.country.name}") { SosSheet(s, live, nearby = { nav.open("nearby:hospital") }) { nav.close(); host.page("profile") } }
        "clear" -> {
            val wa = arg == "clear-wa"
            val n = if (wa) s.alerts.wa.size else s.alerts.missed.size
            SheetSpec(if (wa) "Clear WhatsApp alerts?" else "Clear missed calls?", "Alerts") {
                Spacer(Modifier.height(12.dp))
                Txt("${app.waylink.core.plural(n, if (wa) "chat" else "call", if (wa) "chats" else "calls")} will be cleared from Waylink and your bike.", T.sheetLead, W.c.ink2, Modifier.padding(horizontal = 16.dp))
                Spacer(Modifier.height(24.dp))
                Btn("Clear", { if (wa) vm.clearWa() else vm.clearMissed(); nav.close() }, Modifier.fillMaxWidth(), kind = BtnKind.DANGER)
                Spacer(Modifier.height(8.dp))
                Btn("Keep them", nav::close, Modifier.fillMaxWidth(), kind = BtnKind.LINE)
            }
        }
        // Ride again asks first (Krishna, 12-22): "lat|lng|name", or "||words" to search for.
        "ride-to" -> arg.split("|", limit = 3).takeIf { it.size == 3 }?.let { parts ->
            val lat = parts[0].toDoubleOrNull(); val lng = parts[1].toDoubleOrNull(); val name = parts[2]
            val (head, rest) = app.waylink.ui.rides.placeParts(name)
            SheetSpec("Ride to $head?", "Ride again") {
                Spacer(Modifier.height(12.dp))
                Txt((if (rest.isEmpty()) "" else "$rest. ") + "Waylink plans the way from where you are and sends each turn to your bike.", T.sheetLead, W.c.ink2, Modifier.padding(horizontal = 16.dp))
                Spacer(Modifier.height(24.dp))
                Btn("Ride with Waylink", {
                    nav.close()
                    // Planning takes a few seconds: say so at once, then En route opens when the way is found.
                    vm.toast("Finding your route to $head…", log = "Finding a route")
                    if (lat != null && lng != null) vm.rideWithWaylink(lat, lng, name) else vm.rideWithWaylink(name)
                }, Modifier.fillMaxWidth(), icon = "nav")
                Spacer(Modifier.height(8.dp))
                Btn("Not now", nav::close, Modifier.fillMaxWidth(), kind = BtnKind.SOFT)
            }
        }
        // Waylink was ended mid-ride (Krishna, 12-22): ask whether to carry on.
        "ride-resume" -> vm.keptRide()?.let { (r, n) ->
            val what = listOfNotNull(r?.let { "recording a ride (${vm.fmt().num(it.km, 1)} km so far)" }, n?.let { "on your way to ${it.name}" }).joinToString(" and ")
            SheetSpec("Carry on your ride?", "Waylink was closed") {
                Spacer(Modifier.height(12.dp))
                Txt("You were $what when Waylink was closed. Carry on from here, or end it${if (r != null) " and keep what you rode" else ""}.", T.sheetLead, W.c.ink2, Modifier.padding(horizontal = 16.dp))
                Spacer(Modifier.height(24.dp))
                Btn("Carry on", { vm.resumeKeptRide(); host.open("tab:ride") }, Modifier.fillMaxWidth(), icon = "play")
                Spacer(Modifier.height(8.dp))
                Btn(if (r != null) "End and save" else "End route", { nav.close(); vm.endKeptRide() }, Modifier.fillMaxWidth(), kind = BtnKind.SOFT)
            }
        }
        // End asks first (Krishna, 12-13).
        "nav-end" -> SheetSpec("End this route?", "Navigation") {
            Spacer(Modifier.height(12.dp))
            Txt("Turns stop on the phone and the bike. Your ride keeps recording if it is on.", T.sheetLead, W.c.ink2, Modifier.padding(horizontal = 16.dp))
            Spacer(Modifier.height(24.dp))
            Btn("End route", { nav.close(); vm.endNav(); vm.toast("Navigation ended.") }, Modifier.fillMaxWidth(), kind = BtnKind.DANGER)
            Spacer(Modifier.height(8.dp))
            Btn("Keep going", nav::close, Modifier.fillMaxWidth(), kind = BtnKind.SOFT)
        }
        // A notification on Alerts opens what it was (Krishna, 12-13: taps went nowhere).
        "alert-item" -> {
            val parts = arg.split("|", limit = 3)
            val ts = parts.getOrNull(1)?.toLongOrNull()
            if (parts.size < 3 || ts == null) null else {
                val kind = parts[0]
                val nt = app.waylink.ui.alerts.NT[kind] ?: app.waylink.ui.alerts.NT.getValue("call")
                SheetSpec(if (kind == "button") "Handlebar" else app.waylink.core.shortName(parts[2]), nt.second) {
                    val ctx = androidx.compose.ui.platform.LocalContext.current
                    ListCard(rows = true) {
                        ListRow(nt.second, nt.third, icon = nt.first, chevron = false)
                        Hairline()
                        ListRow("${app.waylink.core.dMed(ts)}, ${app.waylink.core.tShort(ts)}", "When it reached your bike", icon = "clock", chevron = false)
                    }
                    Spacer(Modifier.height(16.dp))
                    val open: (() -> Unit)? = when (kind) {
                        "wa", "reply" -> ({ nav.close(); app.waylink.data.WhatsApps.intent(ctx, s.settings.waApp)?.let { runCatching { ctx.startActivity(it) } }; Unit })
                        "sms" -> ({ nav.close(); runCatching { ctx.startActivity(android.content.Intent.makeMainSelectorActivity(android.content.Intent.ACTION_MAIN, android.content.Intent.CATEGORY_APP_MESSAGING).addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)) }; Unit })
                        "missed", "call" -> ({ nav.close(); runCatching { ctx.startActivity(android.content.Intent(android.content.Intent.ACTION_VIEW).setType(android.provider.CallLog.Calls.CONTENT_TYPE).addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)) }; Unit })
                        else -> null
                    }
                    val label = when (kind) { "wa", "reply" -> "Open WhatsApp"; "sms" -> "Open Messages"; else -> "Open call log" }
                    if (open != null) { Btn(label, open, Modifier.fillMaxWidth()); Spacer(Modifier.height(8.dp)) }
                    Btn("Done", nav::close, Modifier.fillMaxWidth(), kind = BtnKind.SOFT)
                }
            }
        }
        "help" -> HELP[arg]?.let { h ->
            SheetSpec(h.title, h.eyebrow) {
                val c = W.c
                if (arg == "brim") { Spacer(Modifier.height(12.dp)); app.waylink.ui.fuel.BrimPicture() }
                h.paras.forEachIndexed { i, p ->
                    Spacer(Modifier.height(if (i == 0) 12.dp else 10.dp))
                    Txt(p, if (i == 0) T.sheetLead else T.sheetLead.copy(fontSize = 15.sp), if (i == 0) c.ink2 else c.ink3)
                }
                Spacer(Modifier.height(24.dp))
                Btn("Got it", nav::close, Modifier.fillMaxWidth())
            }
        }
        else -> null
    }
}

/** Eased fade from clear to the page colour: no visible edge where the bar starts (same stops as iOS). */
// The fade is done in the top third, so the page is fully covered behind the icons (Krishna, 2026-12-12: content
// showed through) while the edge stays soft.
private val BarFade = floatArrayOf(0f, 0.08f, 0.16f, 0.24f, 0.32f, 1f) to floatArrayOf(0f, 0.4f, 0.75f, 0.93f, 1f, 1f)

/**
 * What sits behind every tab bar (Krishna, 2026-12-12): blur only, no colour or tint, so the page still shows through,
 * growing stronger towards the bottom edge. Without a blur source (screenshots) the old page-colour fade stands in.
 */
private fun Modifier.barGround(haze: HazeState?, bg: androidx.compose.ui.graphics.Color): Modifier =
    if (haze != null) hazeEffect(haze) {
        backgroundColor = bg
        blurRadius = 16.dp
        noiseFactor = 0f
        tints = emptyList()
        progressive = HazeProgressive.verticalGradient(startIntensity = 0f, endIntensity = 1f)
    } else background(androidx.compose.ui.graphics.Brush.verticalGradient(*Array(BarFade.first.size) { i -> BarFade.first[i] to bg.copy(alpha = BarFade.second[i]) }))

/** Floating bar sizes, 10 % up from 64 / 54 / 68 (Krishna, 12-13). */
private val BAR_H = 70.dp
private val BAR_CIRCLE = 60.dp
private val BAR_ITEM = 75.dp

@Composable
internal fun TabBar(
    current: Tab, s: AppState, live: Live, modifier: Modifier, classic: Boolean = s.settings.classicTabBar,
    floating: Boolean = !classic && s.settings.floatTabBar, haze: HazeState? = null,
    minimized: Boolean = false, sub: Boolean = false, onExpand: () -> Unit = {}, onSwipe: (Int) -> Unit = {},
    onCircle: () -> Unit = {}, onCircleLong: () -> Unit = {},
    /** An inner page's main add action: + in the round button on the right (Krishna, 12-13: not up in the header). */
    fab: Pair<String, () -> Unit>? = null,
    /** En route (Krishna, 12-13): the bar stays folded to the current tab, with no round button; a tap opens it. */
    quiet: Boolean = false,
    onTab: (Tab) -> Unit,
) {
    var peek by remember(quiet, current) { mutableStateOf(false) }
    val c = W.c
    val v = s.vehicle
    val needs = app.waylink.core.needsYou(v) > 0 || app.waylink.core.fuelStats(v).onReserve
    val alerts = s.alerts.missed.size + s.alerts.wa.size > 0 || needs
    fun pipFor(t: Tab): androidx.compose.ui.graphics.Color? = when (t) {
        Tab.TODAY -> if (alerts) c.red else null
        Tab.RIDE -> if (live.nav != null) c.sageInk else if (live.rec != null) c.accent else null
        Tab.BIKE -> if (needs) c.red else null
        else -> null
    }
    if (floating) {
        // Floating (Krishna, 2026-12-12): the three tabs in a pill on the left, and one round button on the right:
        // + for Quick actions on Today, Settings on the other pages. Scrolling down folds the tabs into one circle;
        // the round button stays. A tap on the circle, or 5 s of stillness, opens the tabs again.
        Box(modifier.fillMaxWidth()) {
            // 0 = full bar, 1 = one circle. A soft spring, so the bar folds into the current tab like iOS.
            val m by androidx.compose.animation.core.animateFloatAsState(
                if (minimized || (quiet && !peek)) 1f else 0f,
                androidx.compose.animation.core.spring(dampingRatio = 0.82f, stiffness = 380f), label = "barmin",
            )
            // The page-colour ground behind the bar and the circles.
            Box(
                Modifier.matchParentSize().barGround(haze, c.bg),
            )
            val shape = RoundedCornerShape(35.dp)
            val tabs = BAR_TABS
            Row(
                Modifier.align(Alignment.BottomStart).fillMaxWidth().windowInsetsPadding(WindowInsets.navigationBars)
                    .padding(start = 20.dp, end = 20.dp, top = 26.dp, bottom = 6.dp), // closer to the edge (Krishna, 2026-12-12: empty space under it)
                verticalAlignment = Alignment.CenterVertically,
            ) {
                // 10 % up from 64 / 54 / 68 (Krishna, 12-13).
                val open = 9.dp * 2 + BAR_ITEM * tabs.size
                // On an inner page the folded circle is a back button the size of the round button on the right.
                val fw = if (sub) BAR_CIRCLE else BAR_H
                val w = open - (open - fw) * m
                Box(
                    Modifier.width(w).height(BAR_H - (BAR_H - fw) * m)
                        .shadow(if (c.dark) 0.dp else 14.dp, shape, ambientColor = c.ink.copy(alpha = 0.18f), spotColor = c.ink.copy(alpha = 0.18f))
                        .clip(shape).background(c.card).border(1.dp, c.line, shape),
                ) {
                    // Full bar: the tabs fade out over the first half of the fold.
                    if (m < 0.5f) Row(
                        Modifier.wrapContentWidth(Alignment.Start, unbounded = true).width(open).fillMaxHeight().graphicsLayer { alpha = 1f - m * 2f }
                            .swipeSides(24.dp, ratio = 1.4f, maxMs = 700, blockTaps = true, onSwipe = onSwipe).padding(horizontal = 9.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        tabs.forEach { t -> FloatTabItem(t, t == current, pipFor(t), Modifier.weight(1f)) { onTab(t) } }
                    }
                    // Folded: the current tab alone in its pill; a tap opens the bar again.
                    if (m > 0.5f) Box(
                        Modifier.fillMaxSize().graphicsLayer { alpha = (m - 0.5f) * 2f }
                            .clickable(onClickLabel = if (sub) "Back" else "Show tabs", role = Role.Button, onClick = { if (quiet && !sub) peek = true else onExpand() }),
                        contentAlignment = Alignment.Center,
                    ) {
                        // On an inner page: a back arrow to the tab's main page. Otherwise the current tab.
                        val on = current in tabs && !sub
                        Box(Modifier.size(53.dp).clip(CircleShape).background(if (!on) c.card else c.inkA(if (c.dark) 0.14f else 0.08f)), contentAlignment = Alignment.Center) {
                            Ic(if (sub) "back" else if (on) current.icon else "today", size = 26.dp, tint = c.ink)
                        }
                        val pip = tabs.firstNotNullOfOrNull { pipFor(it) }
                        if (pip != null) Box(
                            Modifier.align(Alignment.TopEnd).offset(x = (-9).dp, y = 9.dp).size(10.dp).clip(CircleShape).background(c.card).padding(2.dp).clip(CircleShape).background(pip),
                        )
                    }
                }
                Spacer(Modifier.weight(1f))
                // On an inner page the bar is one circle, the back button (Krishna, 2026-12-13).
                if (!sub && !quiet) BarCircle(current, onCircle, onCircleLong)
                else if (fab != null) BarCircle(current, fab.second, {}, plusLabel = fab.first)
            }
        }
        return
    }
    if (classic) {
        // Classic: labels under the icons, a short line over the current tab. Behind it a progressive blur with no tint or
        // colour fill, so only the page content shows through, softened (Krishna, 2026-12-12).
        Column(
            modifier.fillMaxWidth().barGround(haze, c.bg),
        ) {
            Spacer(Modifier.height(30.dp))
            Row(
                Modifier.fillMaxWidth().swipeSides(24.dp, ratio = 1.4f, maxMs = 700, blockTaps = true, onSwipe = onSwipe)
                    .windowInsetsPadding(WindowInsets.navigationBars).padding(start = 10.dp, end = 10.dp, top = 4.dp, bottom = 10.dp),
                horizontalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterHorizontally),
            ) {
                (BAR_TABS + Tab.SETTINGS).forEach { t -> ClassicTabItem(t, t == current, pipFor(t), Modifier.weight(1f).widthIn(max = 90.dp)) { onTab(t) } }
            }
        }
        return
    }
    // Pill (default): icons only, the current tab in a rounded pill. The page headers already name
    // each tab. One long eased gradient runs from clear to the page colour, so there is no band edge.
    Column(modifier.fillMaxWidth().barGround(haze, c.bg)) {
        Spacer(Modifier.height(30.dp))
        Row(
            // Swipe along the bar to page between tabs, one step per swipe (web #tabbar touch handlers).
            Modifier.fillMaxWidth().swipeSides(24.dp, ratio = 1.4f, maxMs = 700, blockTaps = true, onSwipe = onSwipe)
                .windowInsetsPadding(WindowInsets.navigationBars).padding(start = 6.dp, end = 6.dp, top = 0.dp, bottom = 10.dp),
            horizontalArrangement = Arrangement.SpaceEvenly,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            (BAR_TABS + Tab.SETTINGS).forEach { t -> TabItem(t, t == current, pipFor(t), Modifier.weight(1f)) { onTab(t) } }
        }
    }
}

/**
 * The round button at the end of the floating bar, a little smaller than the bar (54 against 64, Krishna 2026-12-12).
 * On Today it is + for Quick actions, and a long press opens Settings; elsewhere it is Settings, filled while open.
 */
@Composable
private fun BarCircle(current: Tab, tap: () -> Unit, hold: () -> Unit, plusLabel: String? = null) {
    val c = W.c
    val plus = current == Tab.TODAY || plusLabel != null
    val canHold = plus && plusLabel == null
    // Search on Today wears the Settings circle's look: card fill and line, never a see-through tint (Krishna, 12-19).
    val filled = plusLabel != null || current == Tab.SETTINGS
    var pressed by remember { mutableStateOf(false) }
    val k by androidx.compose.animation.core.animateFloatAsState(if (pressed) 0.9f else 1f, tween(220, easing = app.waylink.ui.theme.Spring), label = "circk")
    val bg by androidx.compose.animation.animateColorAsState(if (filled) (if (c.dark) c.inkA(0.16f) else c.ink) else c.card, tween(220), label = "circbg")
    val tint by androidx.compose.animation.animateColorAsState(if (filled && !c.dark) c.bg else c.ink, tween(220), label = "circtint")
    val view = LocalView.current
    Box(
        Modifier.size(BAR_CIRCLE).graphicsLayer { scaleX = k; scaleY = k }
            .shadow(if (c.dark) 0.dp else 12.dp, CircleShape, ambientColor = c.ink.copy(alpha = 0.18f), spotColor = c.ink.copy(alpha = 0.18f))
            .clip(CircleShape).background(bg).border(1.dp, if (filled) Color.Transparent else c.line, CircleShape)
            .semantics(mergeDescendants = true) {
                contentDescription = plusLabel ?: if (plus) "Search" else "Settings"
                selected = current == Tab.SETTINGS
                role = Role.Button
                onClick(label = null) { tap(); true }
                if (canHold) onLongClick(label = "Settings") { hold(); true }
            }
            .pointerInput(canHold, tap) {
                detectTapGestures(
                    onPress = { pressed = true; tryAwaitRelease(); pressed = false },
                    onLongPress = if (canHold) { _ -> view.performHapticFeedback(android.view.HapticFeedbackConstants.LONG_PRESS); hold() } else null,
                    onTap = { tap() },
                )
            },
        contentAlignment = Alignment.Center,
    ) {
        androidx.compose.animation.Crossfade(plus, animationSpec = tween(180), label = "circicon") { p ->
            // On Today the round button is search (Krishna, 12-13); Quick actions sit behind More in the bike card.
            if (p && plusLabel == null && current == Tab.TODAY) app.waylink.ui.today.Magnifier(tint, 26.dp, 2.2.dp, glint = true)
            else Ic(if (p) "plus" else "settings", size = if (p) 26.dp else 25.dp, tint = tint)
        }
    }
}

@Composable
private fun TabItem(t: Tab, on: Boolean, pip: androidx.compose.ui.graphics.Color?, modifier: Modifier, onClick: () -> Unit) {
    val c = W.c
    val src = remember { androidx.compose.foundation.interaction.MutableInteractionSource() }
    val pressed by src.collectIsPressedAsState()
    val k by androidx.compose.animation.core.animateFloatAsState(if (pressed) 0.88f else 1f, tween(250, easing = app.waylink.ui.theme.Spring), label = "tabk")
    // The pill fades in and grows from 70 % around the current tab.
    val pill by androidx.compose.animation.core.animateFloatAsState(if (on) 1f else 0f, tween(300, easing = app.waylink.ui.theme.Spring), label = "tabpill")
    val tint by androidx.compose.animation.animateColorAsState(if (on) c.ink else c.ink3, tween(200), label = "tabc")
    Box(
        modifier.height(52.dp).semantics { selected = on }
            .clickable(src, indication = null, role = Role.Tab, onClickLabel = null, onClick = onClick)
            .semantics { contentDescription = t.label },
        contentAlignment = Alignment.Center,
    ) {
        Box(
            Modifier.width(64.dp).height(44.dp)
                .graphicsLayer { alpha = pill; scaleX = 0.7f + 0.3f * pill; scaleY = 0.7f + 0.3f * pill }
                .clip(RoundedCornerShape(22.dp)).background(c.inkA(0.08f)),
        )
        Box {
            Ic(t.icon, size = 27.dp, tint = tint, modifier = Modifier.graphicsLayer { scaleX = k; scaleY = k })
            if (pip != null) Box(
                Modifier.offset(x = 19.dp, y = (-2).dp).size(11.dp).clip(CircleShape).background(c.bg).padding(2.dp).clip(CircleShape).background(pip),
            )
        }
    }
}

@Composable
private fun FloatTabItem(t: Tab, on: Boolean, pip: androidx.compose.ui.graphics.Color?, modifier: Modifier, onClick: () -> Unit) {
    val c = W.c
    val src = remember { androidx.compose.foundation.interaction.MutableInteractionSource() }
    val pressed by src.collectIsPressedAsState()
    val k by androidx.compose.animation.core.animateFloatAsState(if (pressed) 0.88f else 1f, tween(250, easing = app.waylink.ui.theme.Spring), label = "ftabk")
    val pill by androidx.compose.animation.core.animateFloatAsState(if (on) 1f else 0f, tween(300, easing = app.waylink.ui.theme.Spring), label = "ftabpill")
    // Dark themes: a raised pill, not a white one (Krishna, 2026-12-12).
    // A subtle pill, the other tabs light (Krishna, 12-13).
    val tint by androidx.compose.animation.animateColorAsState(if (on) c.ink else c.ink4, tween(200), label = "ftabc")
    Box(
        modifier.height(55.dp).semantics { selected = on }
            .clickable(src, indication = null, role = Role.Tab, onClickLabel = null, onClick = onClick)
            .semantics { contentDescription = t.label },
        contentAlignment = Alignment.Center,
    ) {
        // The current tab sits in a solid ink pill with the icon in the page colour: easy to spot at a glance.
        Box(
            // Fills its slot, so the first and last pills sit 8 from the bar's edge, as from its top and bottom.
            Modifier.fillMaxWidth().height(53.dp)
                .graphicsLayer { alpha = pill; scaleX = 0.75f + 0.25f * pill; scaleY = 0.75f + 0.25f * pill }
                .clip(RoundedCornerShape(27.dp)).background(c.inkA(if (c.dark) 0.14f else 0.08f)),
        )
        Box {
            Ic(t.icon, size = 26.dp, tint = tint, modifier = Modifier.graphicsLayer { scaleX = k; scaleY = k })
            if (pip != null) Box(
                Modifier.offset(x = 19.dp, y = (-2).dp).size(10.dp).clip(CircleShape).background(c.card).padding(2.dp).clip(CircleShape).background(pip),
            )
        }
    }
}

@Composable
private fun ClassicTabItem(t: Tab, on: Boolean, pip: androidx.compose.ui.graphics.Color?, modifier: Modifier, onClick: () -> Unit) {
    val c = W.c
    val src = remember { androidx.compose.foundation.interaction.MutableInteractionSource() }
    val pressed by src.collectIsPressedAsState()
    val k by androidx.compose.animation.core.animateFloatAsState(if (pressed) 0.88f else 1f, tween(250, easing = app.waylink.ui.theme.Spring), label = "ctabk")
    val bar by androidx.compose.animation.core.animateFloatAsState(if (on) 1f else 0f, tween(300, easing = app.waylink.ui.theme.Spring), label = "tabbar")
    val tint by androidx.compose.animation.animateColorAsState(if (on) c.ink else c.ink4, tween(200), label = "ctabc")
    Box(
        modifier.semantics { selected = on }
            .clickable(src, indication = null, role = Role.Tab, onClickLabel = null, onClick = onClick)
            .semantics { contentDescription = t.label },
        contentAlignment = Alignment.TopCenter,
    ) {
        Box(
            Modifier.offset(y = (-12).dp).width(22.dp).height(3.dp)
                .graphicsLayer { alpha = bar; scaleX = 0.3f + 0.7f * bar }
                .clip(RoundedCornerShape(bottomStart = 3.dp, bottomEnd = 3.dp)).background(c.ink),
        )
        Column(Modifier.padding(vertical = 4.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Box {
                Ic(t.icon, size = 29.dp, tint = tint, modifier = Modifier.graphicsLayer { scaleX = k; scaleY = k })
                if (pip != null) Box(
                    Modifier.offset(x = 22.5.dp, y = 1.dp).size(11.dp).clip(CircleShape).background(c.bg).padding(2.dp).clip(CircleShape).background(pip),
                )
            }
            Spacer(Modifier.height(4.dp))
            Txt(t.label, T.tab.copy(fontWeight = if (on) androidx.compose.ui.text.font.FontWeight.Bold else androidx.compose.ui.text.font.FontWeight.Medium), tint, maxLines = 1)
        }
    }
}

@Composable
private fun ToastHost(live: Live, clear: () -> Unit) {
    val t = live.toast
    val density = androidx.compose.ui.platform.LocalDensity.current.density
    // Longer messages stay up longer: about 55 ms a character, between 2.6 and 7 seconds.
    LaunchedEffect(t?.id) { if (t != null) { delay(if (t.action != null) 9000L else (t.text.length * 55L).coerceIn(2600L, 7000L)); clear() } }
    Box(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.navigationBars).padding(bottom = 96.dp, start = 20.dp, end = 20.dp), contentAlignment = Alignment.BottomCenter) {
        // toastIn .4s spring: up 14 px from 96 %; out: fadeOut .25s
        AnimatedVisibility(
            t != null,
            enter = fadeIn(tween(400, easing = app.waylink.ui.theme.Spring)) + androidx.compose.animation.scaleIn(tween(400, easing = app.waylink.ui.theme.Spring), initialScale = 0.96f) +
                slideInVertically(tween(400, easing = app.waylink.ui.theme.Spring)) { (14 * density).toInt() },
            exit = fadeOut(tween(250)),
        ) {
            val c = W.c
            Row(
                Modifier.shadow(10.dp, RoundedCornerShape(16.dp), ambientColor = Color(0x80000000), spotColor = Color(0x80000000))
                    .clip(RoundedCornerShape(16.dp)).background(c.ink).padding(horizontal = 18.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp),
            ) {
                Txt(t?.text ?: "", T.row.copy(fontSize = 15.sp, lineHeight = 21.75.sp), c.bg, Modifier.weight(1f, fill = false))
                // An optional button, such as Open for a saved log (Krishna, 12-21).
                val run = t?.action
                if (run != null) Txt(t?.actionLabel ?: "Open", T.row.copy(fontSize = 15.sp, fontWeight = FontWeight.SemiBold, textDecoration = androidx.compose.ui.text.style.TextDecoration.Underline), c.bg,
                    Modifier.pressable(label = t?.actionLabel ?: "Open") { run(); clear() })
            }
        }
    }
}

/** A tab that isn't on Android yet: same header as the web page, and what's coming. */
@Composable
private fun Placeholder(title: String, sub: String, what: String, bottom: androidx.compose.ui.unit.Dp) {
    val c = W.c
    Column(
        Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.statusBars).windowInsetsPadding(WindowInsets.navigationBars).padding(start = 20.dp, end = 20.dp, top = 24.dp, bottom = bottom),
    ) {
        Txt(title, T.title, c.ink)
        Spacer(Modifier.height(3.dp))
        Txt(sub, T.subtitle, c.ink3)
        Spacer(Modifier.height(18.dp))
        Column(Modifier.fillMaxWidth().card(20.dp).padding(20.dp)) {
            Txt("Coming next on Android", T.rowTitle, c.ink)
            Spacer(Modifier.height(6.dp))
            Txt(what, T.sheetLead, c.ink2, Modifier.padding(horizontal = 16.dp))
        }
    }
}

@Composable
private fun SosSheet(s: AppState, @Suppress("UNUSED_PARAMETER") live: Live, nearby: () -> Unit, profile: () -> Unit) {
    // web sheet 'sos': a flat list of numbers to tap (the number big on the right), the emergency contact,
    // nearest hospitals, then the blood-group card that opens the profile.
    val c = W.c
    val ctx = LocalContext.current
    val co = s.country
    val p = s.profile
    fun open(i: Intent) = runCatching { ctx.startActivity(i) }
    fun dial(n: String) = open(Intent(Intent.ACTION_DIAL, Uri.parse("tel:" + Uri.encode(n.replace(" ", "")))))
    val med = listOfNotNull(p.blood.ifBlank { null }, p.medical.ifBlank { "no notes yet" }).joinToString(" · ")
    // r35: the numbers in one card (ambulance first, its tile red), then your own people and facts in a second.
    Spacer(Modifier.height(4.dp))
    @Composable
    fun tel(n: String, t: String, d: String, ic: String, red: Boolean = false) = Row(
        Modifier.fillMaxWidth().rowPress(label = "Call $t, $n") { dial(n) }.padding(vertical = 11.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        app.waylink.ui.components.IconTile(ic, size = app.waylink.ui.components.TILE, radius = app.waylink.ui.components.TILE_R, iconSize = app.waylink.ui.components.TILE_ICON, bg = if (red) c.tintRed else c.inkA(0.06f), tint = if (red) c.red else c.ink2)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
            Txt(t, T.body.copy(fontSize = 15.5.sp, fontWeight = FontWeight(550), lineHeight = 21.sp), c.ink, maxLines = 1)
            Txt(d, T.row.copy(fontSize = 13.sp, lineHeight = 18.sp), c.ink3, maxLines = 1)
        }
        Txt(n, T.body.copy(fontSize = 18.sp, fontWeight = FontWeight.Bold), c.ink, maxLines = 1)
    }
    ListCard(flat = true, rows = true) {
        tel(co.amb, "Ambulance", "Medical emergency", "ambulance", red = true); Hairline()
        tel(co.sos, "Emergency", "All services", "siren"); Hairline()
        tel(co.police, "Police", "Police help", "shield"); Hairline()
        tel(co.rsa, "Highway help", "Roadside assistance", "wrench")
    }
    Spacer(Modifier.height(20.dp))
    ListCard(flat = true, rows = true) {
        if (p.icePhone.isNotEmpty()) ListRow(p.iceName.ifEmpty { "Emergency contact" }, "Emergency contact · tap to call", "heart", chevron = false, onClick = { dial(p.icePhone) }, trailing = {
            Ic("phone", size = 16.dp, tint = c.ink2)
        })
        else ListRow("Add an emergency contact", "Someone to call first", "heart", onClick = profile)
        Hairline()
        ListRow("Nearest hospitals", "Nearest first, tap to go", "hospital", onClick = nearby)
        Hairline()
        ListRow("Medical ID", med, "idcard", onClick = profile)
    }
}

@Composable
internal fun LivePill(live: Live, modifier: Modifier, height: androidx.compose.ui.unit.Dp = 32.dp, onClick: () -> Unit) {
    val c = W.c
    var now by remember { mutableStateOf(System.currentTimeMillis()) }
    LaunchedEffect(Unit) { while (true) { kotlinx.coroutines.delay(1000); now = System.currentTimeMillis() } }
    val f = remember { app.waylink.core.Fmt() }
    val rec = live.rec; val nav = live.nav
    val blink = androidx.compose.animation.core.rememberInfiniteTransition(label = "pill")
    val a by blink.animateFloat(initialValue = 1f, targetValue = 0.25f, animationSpec = androidx.compose.animation.core.infiniteRepeatable(tween(700), androidx.compose.animation.core.RepeatMode.Reverse), label = "dot")
    Row(
        modifier.height(height).shadow(8.dp, RoundedCornerShape(height / 2), ambientColor = Color(0x73000000), spotColor = Color(0x73000000))
            .clip(RoundedCornerShape(height / 2)).background(c.ink).pressable(label = if (nav != null) "Back to the route" else "Back to the ride", onClick = onClick)
            .padding(start = 9.dp, end = 12.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        if (rec != null) Box(Modifier.size(8.dp).graphicsLayer { alpha = if (app.waylink.ui.theme.Motion.still) 1f else a }.clip(CircleShape).background(c.accent))
        val text = if (nav != null) { val (v, u) = app.waylink.core.distText(nav.stepMeters, f); "$v $u" }
            else if (rec != null) "${f.num(rec.km, 1)} km · ${app.waylink.core.clock((now - rec.start) / 1000.0)}" else ""
        if (nav != null) app.waylink.ui.route.TurnArrow(app.waylink.core.Maneuvers.of(nav.maneuver).glyph, Modifier.padding(horizontal = 1.dp).size(18.dp, 22.dp), sw = 11f)
        Txt(text, T.rowSub.copy(fontSize = 13.5.sp, fontWeight = FontWeight.SemiBold, fontFeatureSettings = "tnum"), c.bg, maxLines = 1)
    }
}
