package app.waylink.data

import android.app.Application
import android.util.AtomicFile
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import app.waylink.core.AppState
import app.waylink.core.Catalog
import app.waylink.core.Computer
import app.waylink.core.LinkClient
import app.waylink.core.LinkCrypto
import app.waylink.core.LinkSync
import app.waylink.core.ChecklistItem
import app.waylink.core.DAY_MS
import app.waylink.core.Alerts
import app.waylink.core.Fmt
import app.waylink.core.LogEvent
import app.waylink.core.NamedEvent
import app.waylink.core.FuelEntry
import app.waylink.core.fuelStats
import app.waylink.core.addRide
import app.waylink.core.haversine
import app.waylink.core.ServiceItem
import app.waylink.core.ServiceRecord
import app.waylink.core.TripMeter
import app.waylink.core.Vehicle
import app.waylink.core.kmPerDay
import app.waylink.core.markDone
import app.waylink.core.SERVICE_ICONS
import app.waylink.core.uid
import app.waylink.core.Sample
import app.waylink.core.Vault
import app.waylink.core.freshState
import app.waylink.core.newVehicle
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.conflate
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import java.io.File

/** What the bike link is doing (web link.state): idle, looking for bikes, linking, linked, or retrying after a drop. */
enum class LinkState { IDLE, SCANNING, CONNECTING, CONNECTED, RECONNECTING }

data class Live(
    val link: LinkState = LinkState.IDLE,
    val simulated: Boolean = false,
    val speed: Int = 0,
    val engine: Int? = null,
    val battery: Int? = null,
    val weather: Weather.State = Weather.State.Idle,
    /** "Use my location" is looking (fuel rate or weather). */
    val locating: Boolean = false,
    val toast: Toast? = null,
    /** A ride being recorded, or null. */
    val rec: Rec? = null,
    val gpsErr: Boolean = false,
    /** Turn-by-turn in progress (rehearsal or one test turn), or null. */
    val nav: Nav? = null,
    /** Stopped (a red light, a chai break): the turn stays up, arrival and reroutes wait until you move. */
    val navPaused: Boolean = false,
    val navSpeed: Int = 1,
    /** The turn picked on "Test one turn". */
    val turn: TurnTest = TurnTest(),
    /** A call shown on the bike (ringing or active), or null. */
    val call: Call? = null,
    /** Ride mode is open. */
    val rideMode: Boolean = false,
    /** The splash is up (at launch, or from Developer); the number restarts its animation. */
    val splash: Int = 1,
    /** The loading screen's line, while it shows. */
    val loading: String? = null,
    /** Developer: onboarding shown over the app as a preview. */
    val onbTest: Boolean = false,
    /** Developer preview states: null (my data), "empty" or "edge". Nothing is saved while previewing. */
    val scenario: String? = null,
    /** Each step of the Bluetooth link, newest last (time, text). */
    val linkLog: List<Pair<Long, String>> = emptyList(),
    /** Recent frames sent to the cluster, as hex, for "Show Bluetooth messages". */
    val frames: List<String> = emptyList(),
    /** The last frame built for the bike: its name and bytes (web link.lastFrame), and how many went out. */
    val lastFrame: Pair<String, ByteArray>? = null,
    val frameCount: Int = 0,
    /** Bikes seen by the last Bluetooth scan, strongest signal first. */
    val found: List<FoundBike> = emptyList(),
    /** The cluster's Bluetooth name while a real bike is linked or linking. */
    val linkName: String? = null,
    /** A sheet to open as soon as the main screens are up (e.g. "pair" after onboarding). */
    val ask: String? = null,
    /** A Settings section to scroll to and flash (web goto-riding), or null. */
    val focus: String? = null,
    /** Crash detection fired at this time: the SOS countdown is up. [crashTest] when it's only a try-out. */
    val crash: Long? = null,
    val crashTest: Boolean = false,
)

data class Call(val name: String, val ringing: Boolean, val since: Long)

data class Nav(
    val mode: String, val idx: Int, val maneuver: String, val stepMeters: Double, val totalMeters: Double,
    val street: String, val say: String, val exit: Int, val eta: Long,
)

/** One other way to the destination, for the En route screen: where it goes and how long it takes. */
data class RouteOption(val id: Int, val via: String, val km: Double, val minutes: Int)

/** Ride with Waylink's route, for En route and ride mode. */
data class WayUi(
    /** A route is being worked out. */
    val planning: Boolean = false,
    val via: String = "",
    val steps: List<app.waylink.core.WayStep> = emptyList(),
    val options: List<RouteOption> = emptyList(),
    /** Where each turn is (town, area), by step index, for grouping Next turns. */
    val places: Map<Int, Pair<String, String>> = emptyMap(),
    /** The fake ride is driving the route, at 1×, 5× or 20× real time. */
    val demo: Boolean = false,
    val demoRate: Int = 20,
    /** The ride that just finished, for the arrival card on Route. */
    val arrival: Arrival? = null,
)

/** A finished Waylink ride: where to, how far, how long (a fake ride's time counts at its play speed). */
data class Arrival(val name: String, val meters: Double, val seconds: Double, val at: Long, val demo: Boolean)

data class TurnTest(val maneuver: String = "TURN_RIGHT", val m: Int = 250, val exit: Int = 2, val street: String = "")

/** A ride in progress: [pts] are [lat, lng, epoch ms]. */
data class Rec(val start: Long, val km: Double = 0.0, val top: Int = 0, val pts: List<List<Double>> = emptyList(), val auto: Boolean = false)

/** A message at the foot of the screen, with an optional button such as Open for a saved log (Krishna, 12-21). */
data class Toast(val text: String, val id: Long = System.nanoTime(), val actionLabel: String? = null, val action: (() -> Unit)? = null)

/**
 * Holds the app's state and saves it to a JSON file on this phone (same shape as the web app's
 * localStorage), with a short delay so quick taps write once.
 */
const val PAPER_LOCKED = "Paper themes are a thank-you for supporters."

class AppViewModel(app: Application) : AndroidViewModel(app), app.waylink.ui.route.RouteActions {
    private val file = AtomicFile(File(app.filesDir, "waylink-state.json"))
    private val _state = MutableStateFlow(load())
    val state: StateFlow<AppState> = _state.asStateFlow()
    /** Google Play support products; a ₹100+ purchase unlocks the Paper themes. */
    val billing = Billing(app,
        onSupporter = { ad, early -> viewModelScope.launch {
            val st = _state.value.settings
            if (!st.supporter || (ad && !st.adFree) || (early && !st.supporterPlus))
                commit { it.copy(settings = it.settings.copy(supporter = true, adFree = st.adFree || ad, supporterPlus = st.supporterPlus || early)) }
        } },
        onMessage = { m -> viewModelScope.launch { toast(m) } },
        onThanks = { id -> viewModelScope.launch { _live.update { it.copy(ask = "thanks:$id") } } })
    private val _live = MutableStateFlow(Live())
    val live: StateFlow<Live> = _live.asStateFlow()
    private var saveJob: Job? = null

    /** The web's sound effects; follows the "Sound effects" switch. */
    val sound = Sound(app).also { it.enabled = _state.value.settings.sounds }

    /** The real Bluetooth link. Its states only show while the simulated bike is off. */
    private val link: BikeLink by lazy {
        BikeLink(
            app, viewModelScope,
            onState = { st, _ ->
                if (!_live.value.simulated) {
                    val was = _live.value.link
                    _live.update { it.copy(link = st, linkName = link.deviceName, engine = if (st == LinkState.CONNECTED) it.engine else null) }
                    if (st == LinkState.CONNECTED && was != LinkState.CONNECTED) onRealLinked()
                    if (was == LinkState.CONNECTED && st != LinkState.CONNECTED) onLinkLost(idle = st == LinkState.IDLE)
                    if (was == LinkState.CONNECTED && st == LinkState.RECONNECTING) { sound.click(false); toast("Bike went quiet. Retrying.") }
                }
            },
            onLog = ::logLink,
            onFound = { f -> _live.update { it.copy(found = f) } },
            onButton = { kind -> press(kind) },
        )
    }

    init {
        clearShared(app)
        runCatching { billing.start() }
        // Live turns from Google Maps & co. (Android notification access).
        viewModelScope.launch { NavFeed.turns.collect(::onLiveTurn) }
        viewModelScope.launch { PhoneFeed.events.collect(::onPhoneEvent) }
        // Crash detection listens only while it's on and a ride is under way (recording, or the bike linked).
        viewModelScope.launch {
            kotlinx.coroutines.flow.combine(_state.map { it.settings.crashDetect }, _live.map { it.rec != null || it.link == LinkState.CONNECTED }) { on, riding -> on && riding }
                .distinctUntilChanged().collect { if (it) crashWatch().start() else cw?.stop() }
        }
        // A ride (route or recording) keeps the app awake with the phone locked, and shows the live turn on the lock screen.
        viewModelScope.launch {
            _live.map { rideCard(it) }.distinctUntilChanged().conflate().collect { c ->
                RideService.show(getApplication(), c)
                delay(800)
            }
        }
        // A call starting, being answered or ending reaches the bike at once, not at the next 5 s heartbeat.
        viewModelScope.launch { _live.map { it.call?.ringing }.distinctUntilChanged().collect { beat = 0L } }
        refreshWeather(); sound.play(Sound.Fx.ENGINE_START)
        // Phone reminders: the daily look, and one now (after the saved state is on disk).
        viewModelScope.launch(Dispatchers.IO) { delay(3000); Reminders.schedule(getApplication()); Reminders.check(getApplication()) }
        // A ride or route cut short when the app was ended: ask whether to carry on (Krishna, 12-22).
        viewModelScope.launch { delay(2400); if (_state.value.onboarded && keptRide() != null) _live.update { it.copy(ask = "ride-resume") } }
        // A ride (recording or route) keeps the bike linked; otherwise a search lasts 10 s (BikeLink.SEARCH_MS).
        link.keepAlive = { _live.value.rec != null || _live.value.nav != null }
        // A bike paired before links again by itself when the app opens, as the web app's restore().
        _state.value.vehicle.bike.id?.let { id ->
            if (BikeLink.hasPermissions(app) && link.enabled) viewModelScope.launch { delay(1200); if (_live.value.link == LinkState.IDLE) link.connect(id, _state.value.vehicle.bike.name) }
        }
    }

    private fun load(): AppState = try {
        if (file.baseFile.exists()) Vault.decode(String(file.readFully(), Charsets.UTF_8)) else freshState()
    } catch (e: Exception) { freshState() }

    /** The rider's real data, put aside while a developer preview state is shown (web realState). */
    private var realState: AppState? = null

    private fun commit(f: (AppState) -> AppState) {
        _state.update(f)
        if (realState != null) return // previewing: nothing is saved
        saveJob?.cancel()
        saveJob = viewModelScope.launch {
            delay(150)
            val text = Vault.encode(_state.value)
            withContext(Dispatchers.IO) {
                val out = file.startWrite()
                try { out.write(text.toByteArray(Charsets.UTF_8)); file.finishWrite(out) } catch (e: Exception) { file.failWrite(out) }
            }
            schedulePush()
            runCatching { BikeWidget.refresh(getApplication()) }
        }
    }

    override fun toast(text: String) { _live.update { it.copy(toast = Toast(text)) }; DiagLog.note("Shown: $text") }
    /** A message with a name, a place or the rider's own words in it: the troubleshooting log gets [log] instead. */
    fun toast(text: String, log: String) { _live.update { it.copy(toast = Toast(text)) }; DiagLog.note("Shown: $log") }
    fun toast(text: String, actionLabel: String, action: () -> Unit) { _live.update { it.copy(toast = Toast(text, actionLabel = actionLabel, action = action)) } }

    /** Starts a troubleshooting log; after 20 minutes it stops by itself, saves the file and says where it is. */
    fun startDiagLog() {
        val ctx: Application = getApplication()
        DiagLog.start(ctx, app.waylink.ui.shell.APP_VERSION) { uri ->
            toast(if (android.os.Build.VERSION.SDK_INT >= 29) "Log saved after 20 minutes in Downloads › Waylink." else "Log saved after 20 minutes.", "Open") { DiagLog.open(ctx, uri) }
        }
    }

    /** The web app's buzz(): a short vibration (or a pattern, off/on in ms) on toggles and events. Silent if unavailable. */
    private fun buzz(vararg ms: Long) {
        try {
            val ctx = getApplication<Application>()
            val vib = if (android.os.Build.VERSION.SDK_INT >= 31)
                (ctx.getSystemService(android.content.Context.VIBRATOR_MANAGER_SERVICE) as? android.os.VibratorManager)?.defaultVibrator
            else @Suppress("DEPRECATION") (ctx.getSystemService(android.content.Context.VIBRATOR_SERVICE) as? android.os.Vibrator)
            if (vib == null || !vib.hasVibrator()) return
            val effect = if (ms.size <= 1) android.os.VibrationEffect.createOneShot(if (ms.isEmpty()) 8L else ms[0], android.os.VibrationEffect.DEFAULT_AMPLITUDE)
            else android.os.VibrationEffect.createWaveform(longArrayOf(0L) + ms, -1)
            vib.vibrate(effect)
        } catch (_: Exception) { }
    }
    fun clearToast() = _live.update { it.copy(toast = null) }

    // ---------- Developer ----------
    fun showSplash() { _live.update { it.copy(splash = it.splash + 1) }; sound.play(Sound.Fx.ENGINE_START) }
    fun hideSplash() = _live.update { it.copy(splash = 0) }
    fun showLoading(text: String = "Loading your garage") = _live.update { it.copy(loading = text) }
    fun hideLoading() = _live.update { it.copy(loading = null) }
    fun showOnboarding(on: Boolean) { sound.click(on); _live.update { it.copy(onbTest = on) } }
    fun setScenario(k: String?) {
        val kind = k?.takeIf { x -> x == "empty" || x == "edge" || x == "demo" }
        sound.click(true)
        if (kind == null) { realState?.let { _state.value = it }; realState = null }
        else { val real = realState ?: _state.value; realState = real; _state.value = app.waylink.core.scenarioState(kind, real) }
        _live.update { it.copy(scenario = kind) }
    }
    fun logLink(text: String) { _live.update { it.copy(linkLog = (it.linkLog + (System.currentTimeMillis() to text)).takeLast(200)) }; DiagLog.note("Link: $text") }

    // ---------- Onboarding ----------
    fun onboardSample() {
        commit { Sample.seed(freshState()) }
        toast("Sample data loaded. Erase it any time in Settings.")
        refreshWeather()
    }

    fun saveBike(model: String, plate: String, odo: Double, country: String) = commit { s ->
        val v = newVehicle(model = model, plate = plate.trim().uppercase().take(13), odo = odo.coerceIn(0.0, 9_999_999.9))
        s.copy(vehicles = listOf(v), active = v.id, profile = s.profile.copy(country = Catalog.country(country).code))
    }

    fun saveAboutYou(avatar: String, name: String, city: String, blood: String, iceName: String, icePhone: String) {
        commit { s ->
            s.copy(profile = s.profile.copy(
                avatar = avatar, name = name.trim().take(30), city = city.trim().take(24), blood = blood,
                iceName = iceName.trim().take(30), icePhone = icePhone.trim().take(20),
            ))
        }
        refreshWeather()
    }

    fun finishOnboarding(simulated: Boolean, pair: Boolean = false) {
        commit { it.copy(onboarded = true) }
        if (simulated) simOn()
        if (pair) _live.update { it.copy(ask = "pick") }
    }

    fun clearAsk() = _live.update { it.copy(ask = null) }
    /** Opens a sheet as soon as the main screens are up (the home screen widget's buttons). */
    fun askFor(key: String) = _live.update { it.copy(ask = key) }

    /** The ride mode hint "Auto-open · Settings › Riding": leave ride mode and show that section. */
    fun gotoRiding() = _live.update { it.copy(rideMode = false, focus = "riding") }

    fun clearFocus() = _live.update { it.copy(focus = null) }

    // ---------- Garage ----------
    fun switchVehicle(id: String) {
        buzz(10)
        val s = _state.value
        if (s.active == id || s.vehicles.none { it.id == id }) return
        commit { it.copy(active = id) }
        toast("Now riding ${app.waylink.core.vehicleTitle(_state.value)}.", log = "Now riding another bike")
    }

    // ---------- Logbook ----------
    private fun veh(f: (Vehicle) -> Vehicle) = commit { it.updateVehicle(f = f) }
    private fun item(id: String) = _state.value.vehicle.service.firstOrNull { it.id == id }

    /** Marks a job done now, or back-dated to [at] (and [km], when known). */
    fun serviceDone(id: String, at: Long? = null, km: Double? = null) {
        buzz(12)
        val it0 = item(id) ?: return
        val now = System.currentTimeMillis()
        veh { v ->
            v.copy(service = v.service.map { x ->
                if (x.id != id) x else x.markDone(v.odo, now).let { d ->
                    d.copy(lastDate = at ?: d.lastDate, lastKm = (km ?: d.lastKm).coerceAtLeast(0.0))
                }
            })
        }
        if (at == null) toast("${it0.name} · done at ${fmt().num(_state.value.vehicle.odo)} km", log = "Service marked done")
    }

    /** "Yesterday" and "Last week": back-dates the job and guesses the odometer from recent riding. */
    fun serviceEarlier(id: String, days: Int) {
        val v = _state.value.vehicle
        val at = System.currentTimeMillis() - days * DAY_MS
        serviceDone(id, at, Math.round(v.odo - kmPerDay(v) * days).toDouble().coerceAtLeast(0.0))
        item(id)?.let { toast("${it.name} · logged ${if (days == 1) "yesterday" else "last week"}", log = "Service marked done") }
    }

    /** Adds a reminder (null id) or saves an edited one. Returns an error to show, or null. */
    fun saveService(
        id: String?, name: String, everyKm: Double, everyMonths: Double, targetKm: Double?, lastKm: Double, lastDate: Long,
        icon: String? = null, firstKm: Double? = null, firstDate: Long? = null,
    ): String? {
        val old = id?.let(::item)
        val milestone = old?.milestone == true
        val every = Math.round(everyMonths.coerceAtLeast(0.0) * 30.4).toInt()
        if (!milestone && everyKm <= 0 && every <= 0) return "Set a distance or a time."
        val base = old ?: ServiceItem(kind = "custom", name = "", icon = "wrench")
        val it = base.copy(
            name = name.trim().take(40).ifEmpty { "Reminder" },
            everyKm = if (milestone) base.everyKm else everyKm.coerceAtLeast(0.0),
            everyDays = if (milestone) base.everyDays else every,
            targetKm = if (milestone) (targetKm ?: 0.0).coerceAtLeast(0.0) else base.targetKm,
            lastKm = lastKm.coerceAtLeast(0.0), lastDate = lastDate,
            icon = icon?.takeIf { x -> x in SERVICE_ICONS } ?: base.icon,
            // A first service only makes sense ahead of where the bike is now.
            firstKm = if (milestone) null else firstKm?.takeIf { x -> x > lastKm.coerceAtLeast(0.0) && x < 10_000_000 },
            firstDate = if (milestone) null else firstDate?.takeIf { x -> x > lastDate },
        )
        veh { v -> v.copy(service = if (old == null) v.service + it else v.service.map { x -> if (x.id == it.id) it else x }) }
        toast(if (old == null) "Reminder added." else "Saved.")
        return null
    }

    fun deleteService(id: String) { veh { v -> v.copy(service = v.service.filter { it.id != id }) }; toast("Reminder removed.") }

    fun saveRecord(id: String?, title: String, date: Long, odo: Double, workshop: String, cost: Double, notes: String) {
        val r = ServiceRecord(
            id = id ?: uid(), date = date, odo = odo.coerceAtLeast(0.0), title = title.trim().take(60),
            workshop = workshop.trim().take(40), cost = cost.coerceAtLeast(0.0), notes = notes.trim().take(500),
        )
        veh { v -> v.copy(records = if (v.records.any { it.id == r.id }) v.records.map { if (it.id == r.id) r else it } else v.records + r) }
    }

    fun deleteRecord(id: String) = veh { v -> v.copy(records = v.records.filter { it.id != id }) }

    fun addCheck(text: String) { val t = text.trim().take(80); if (t.isNotEmpty()) veh { v -> v.copy(checklist = v.checklist + ChecklistItem(text = t)) } }
    fun toggleCheck(id: String) = veh { v -> v.copy(checklist = v.checklist.map { if (it.id == id) it.copy(done = !it.done) else it }) }
    fun deleteCheck(id: String) = veh { v -> v.copy(checklist = v.checklist.filter { it.id != id }) }

    fun setOdometer(km: Double) { if (km >= 0 && km < 10_000_000) veh { it.copy(odo = Math.round(km * 10) / 10.0) } }

    fun resetTrip(which: String) {
        val t = TripMeter(0.0, System.currentTimeMillis())
        veh { if (which == "A") it.copy(tripA = t) else it.copy(tripB = t) }
        toast("Trip $which reset.")
    }

    // ---------- Fuel ----------
    /** Logs or edits a fill-up. Returns an error to show, or null. */
    fun saveFuel(id: String?, odo: Double?, litres: Double?, costIn: Double?, full: Boolean, ts: Long, price: Double): String? {
        if (odo == null || odo <= 0 || litres == null || litres <= 0) return "Odometer and litres, please."
        val cost = if (costIn != null && costIn > 0) costIn else Math.round(litres * price * 100) / 100.0
        val e = FuelEntry(id = id ?: uid(), ts = ts, odo = odo, litres = litres, cost = cost, full = full)
        veh { v ->
            val list = if (v.fuel.any { it.id == e.id }) v.fuel.map { if (it.id == e.id) e else it } else v.fuel + e
            v.copy(
                fuel = list,
                fuelPrice = if (cost > 0) Math.round(cost / litres * 100) / 100.0 else v.fuelPrice,
                odo = if (odo > v.odo) Math.round(odo * 10) / 10.0 else v.odo,
            )
        }
        val t = fuelStats(_state.value.vehicle).tanks.firstOrNull { it.id == e.id }
        toast(if (t != null) "${fmt().num(t.kmpl, 1)} km/L on that tank." else if (full) "Logged. Next full tank gives you mileage." else "Top-up logged.")
        return null
    }

    fun deleteFuel(id: String) { veh { v -> v.copy(fuel = v.fuel.filter { it.id != id }) }; toast("Fill-up removed.") }

    /** Your pump price for this bike. */
    fun setFuelPrice(n: Double) { if (n > 0 && n < 100_000) veh { it.copy(fuelPrice = n) } }

    /** Uses a state rate for every bike. */
    fun useFuelPrice(n: Double) {
        if (!(n > 0)) return
        commit { s -> s.copy(vehicles = s.vehicles.map { it.copy(fuelPrice = n) }) }
        toast("Petrol set to ${_state.value.country.cur}${fmt().num(n, 2)} a litre.")
    }

    // ---------- Rides ----------
    private val locations = app.getSystemService(android.content.Context.LOCATION_SERVICE) as android.location.LocationManager
    private var lastFix: Triple<Double, Double, Long>? = null
    private var simJob: Job? = null
    private val sim = doubleArrayOf(12.9716, 77.5946, 0.6, 0.0, 0.0) // lat, lng, heading, speed, t
    private val listener = android.location.LocationListener { l ->
        onFix(l.latitude, l.longitude, if (l.hasSpeed()) l.speed.toDouble() else null, if (l.hasAccuracy()) l.accuracy.toDouble() else 999.0, l.time)
    }
    private var watching = false

    fun hasLocation(): Boolean = androidx.core.content.ContextCompat.checkSelfPermission(
        getApplication(), android.Manifest.permission.ACCESS_FINE_LOCATION,
    ) == android.content.pm.PackageManager.PERMISSION_GRANTED

    /** Starts or stops GPS (or the simulated bike's route) to match what needs it. */
    private fun ensureGeo() {
        val want = _live.value.rec != null
        val simulated = _live.value.simulated
        if (want && simulated) {
            stopGps()
            if (simJob == null) simJob = viewModelScope.launch { while (true) { simStep(); delay(1000) } }
        } else if (want) {
            simJob?.cancel(); simJob = null
            if (!watching && hasLocation()) {
                try {
                    val provider = if (locations.isProviderEnabled(android.location.LocationManager.GPS_PROVIDER)) android.location.LocationManager.GPS_PROVIDER
                        else android.location.LocationManager.NETWORK_PROVIDER
                    locations.requestLocationUpdates(provider, 1000L, 0f, listener, android.os.Looper.getMainLooper())
                    watching = true
                } catch (e: SecurityException) { _live.update { it.copy(gpsErr = true) } }
                  catch (e: IllegalArgumentException) { _live.update { it.copy(gpsErr = true) }; toast("No GPS on this phone. Try the simulated bike.") }
            }
        } else {
            stopGps(); simJob?.cancel(); simJob = null
            _live.update { it.copy(speed = 0) }
        }
    }

    private fun stopGps() { if (watching) { locations.removeUpdates(listener); watching = false } }

    private fun simStep() {
        sim[4] += 1
        val t = sim[4]
        val target = maxOf(0.0, 42 + 18 * Math.sin(t / 23) + 8 * Math.sin(t / 7) - (if (t % 90 > 82) 60 else 0))
        sim[3] += (target - sim[3]) * 0.25
        sim[2] += Math.sin(t / 11) * 0.12
        val m = sim[3] / 3.6
        sim[0] += Math.cos(sim[2]) * m / 111320
        sim[1] += Math.sin(sim[2]) * m / (111320 * Math.cos(sim[0] * Math.PI / 180))
        _live.update { it.copy(engine = Math.round(80 + 6 * Math.sin(t / 40) + sim[3] / 25).toInt()) }
        onFix(sim[0], sim[1], m, 5.0, System.currentTimeMillis())
    }

    private fun onFix(lat: Double, lng: Double, speedMs: Double?, acc: Double, ts: Long) {
        var kmh = speedMs?.takeIf { !it.isNaN() }?.let { it * 3.6 }
        var rec = _live.value.rec
        val lf = lastFix
        if (lf != null) {
            val d = haversine(listOf(lf.first, lf.second), listOf(lat, lng))
            val dt = (ts - lf.third) / 1000.0
            if (kmh == null && dt > 0) kmh = d / dt * 3.6
            if (rec != null && acc <= 40 && dt > 0 && d / dt * 3.6 < 220 && d > 2) {
                val lp = rec.pts.lastOrNull()
                val pts = if (lp == null || haversine(lp, listOf(lat, lng)) >= 12) rec.pts + listOf(listOf(r6(lat), r6(lng), ts.toDouble())) else rec.pts
                rec = rec.copy(km = rec.km + d / 1000, pts = pts)
            }
        } else if (rec != null && rec.pts.isEmpty()) rec = rec.copy(pts = listOf(listOf(r6(lat), r6(lng), ts.toDouble())))
        lastFix = Triple(lat, lng, ts)
        val speed = maxOf(0, Math.round(kmh ?: 0.0).toInt())
        if (rec != null) rec = rec.copy(top = maxOf(rec.top, speed))
        _live.update { it.copy(speed = speed, rec = rec, gpsErr = false) }
        if (rec != null) {
            RideKeeper.save(getApplication(), rec)
            // A reminder after an hour, and the ride ends and is saved by itself after 3 hours (Krishna, 12-21).
            val age = System.currentTimeMillis() - rec.start
            if (age >= 3 * 3_600_000L) { stopRecording(true); toast("Ride saved after 3 hours.") }
            else if (age >= 3_600_000L && hourToldFor != rec.start) {
                hourToldFor = rec.start
                RideService.remind(getApplication(), "Still riding?", "Waylink has been recording your ride for an hour. Stop it in the app when you’re done.")
            }
        }
        checkSpeed(speed)
        cw?.speed(kmh ?: 0.0)
    }

    private fun r6(x: Double) = Math.round(x * 1e6) / 1e6

    /** The ride whose hour reminder went out, so it goes once. */
    private var hourToldFor = 0L

    fun startRecording(auto: Boolean = false) {
        if (_live.value.rec != null) return
        if (!_live.value.simulated && !hasLocation()) { if (!auto) toast("Allow location to record rides, or use the simulated bike."); return }
        autoStopJob?.cancel()
        lastFix = null
        sound.play(Sound.Fx.REV_UP)
        _live.update { it.copy(rec = Rec(System.currentTimeMillis(), auto = auto)) }
        _live.value.rec?.let { RideKeeper.save(getApplication(), it, now = true) }
        ensureGeo()
        if (!auto) toast("Recording. Ride safe.")
    }

    // ---------- What happens when the bike links or goes quiet (web link 'state' listener) ----------
    private var autoStopJob: Job? = null

    /** Linked: with "Record rides by themselves" on, a ride starts recording. */
    private fun onLinked() {
        autoStopJob?.cancel(); autoStopJob = null
        if (_state.value.settings.autoRecord && _live.value.rec == null) startRecording(auto = true)
    }

    /**
     * The link dropped: where the phone last was becomes the parking spot, and a ride that started by itself
     * stops by itself, at once when the bike was switched off, or after 30 s if it only went quiet.
     */
    private fun onLinkLost(idle: Boolean) {
        lastFix?.let { (lat, lng, _) -> veh { it.copy(parking = app.waylink.core.Parking(r6(lat), r6(lng), System.currentTimeMillis())) } }
        if (_live.value.rec?.auto == true) {
            autoStopJob?.cancel()
            autoStopJob = viewModelScope.launch { delay(if (idle) 0 else 30_000); if (_live.value.rec?.auto == true) stopRecording(true) }
        }
    }

    fun stopRecording(keep: Boolean) {
        val r = _live.value.rec ?: return
        autoStopJob?.cancel(); autoStopJob = null
        RideKeeper.clear(getApplication())
        _live.update { it.copy(rec = null) }
        sound.play(Sound.Fx.ENGINE_OFF)
        if (keep && r.km >= 0.1) {
            veh { it.addRide(r.start, System.currentTimeMillis(), r.km, r.top.toDouble(), r.pts) }
            toast("Saved · ${fmt().num(r.km, 1)} km")
        } else toast(if (keep) "Too short to keep." else "Ride discarded.")
        ensureGeo()
    }

    fun renameTrip(id: String, title: String) = veh { v -> v.copy(trips = v.trips.map { if (it.id == id) it.copy(title = title.trim().take(60).ifEmpty { it.title }) else it }) }
    fun deleteTrip(id: String) { veh { v -> v.copy(trips = v.trips.filter { it.id != id }) }; toast("Ride deleted. The odometer is unchanged.") }

    /** The ongoing notification for a ride: the next turn, or the ride being recorded; null when nothing runs. */
    private fun rideCard(l: Live): RideService.Card? {
        val n = l.nav
        if (n == null) {
            val r = l.rec ?: return null
            return RideService.Card("Recording your ride", "${fmt().num(r.km, 1)} km so far", "Waylink", null)
        }
        val m = app.waylink.core.Maneuvers.of(n.maneuver)
        val (d, u) = app.waylink.core.distText(n.stepMeters, fmt())
        val p = app.waylink.core.ShortTurn.parts(n.say, n.maneuver, n.exit)
        val (ld, lu) = app.waylink.core.distText(n.totalMeters, fmt())
        val at = java.text.DateFormat.getTimeInstance(java.text.DateFormat.SHORT).format(java.util.Date(n.eta))
        val onBike = l.link == LinkState.CONNECTED && !l.simulated
        val sub = when { l.navPaused -> "Paused"; onBike -> "On your bike"; else -> "Phone only" }
        val head = if (p.name.isEmpty()) "$d $u" else "$d $u · ${p.lead}"
        return RideService.Card(head, p.name.ifEmpty { p.lead }, "Arrive $at · $ld $lu left · $sub", m.glyph, n.exit, l.navPaused)
    }

    /** What was cut short when the app was last ended: a recording ride and/or a Waylink route. Null when nothing. */
    fun keptRide(): Pair<Rec?, RideKeeper.Route?>? {
        if (_live.value.rec != null || _live.value.nav != null) return null
        val r = RideKeeper.load(getApplication()); val n = RideKeeper.loadRoute(getApplication())
        return if (r == null && n == null) null else r to n
    }

    /** Carry on: the ride keeps recording from where it was and the route is planned again from here. */
    fun resumeKeptRide() {
        val (r, n) = keptRide() ?: return
        if (r != null) {
            _live.update { it.copy(rec = r) }
            if (System.currentTimeMillis() - r.start >= RideKeeper.LIMIT_MS) stopRecording(true) else { lastFix = null; ensureGeo() }
        }
        if (n != null) rideWithWaylink(n.lat, n.lng, n.name)
        toast(if (n != null) "Carrying on to ${n.name}." else "Your ride carries on.", log = "Carrying on")
    }

    /** End what was cut short: the ride so far is saved, the route is dropped. */
    fun endKeptRide() {
        val (r, _) = keptRide() ?: return
        RideKeeper.clearRoute(getApplication())
        if (r != null) { _live.update { it.copy(rec = r) }; stopRecording(true) } else RideKeeper.clear(getApplication())
    }

    companion object {
        @Volatile private var one: AppViewModel? = null
        /** The app's one model, kept for as long as the app's process runs. */
        fun shared(app: Application): AppViewModel = one ?: synchronized(this) { one ?: AppViewModel(app).also { one = it } }
    }

    override fun onCleared() { RideService.show(getApplication(), null); billing.end(); stopGps(); stopWayGps(); sound.release(); runCatching { link.stopScan() }; super.onCleared() }

    // ---------- Alerts ----------
    private fun logAlert(a: Alerts, kind: String, name: String, count: Boolean = true): Alerts {
        val connected = count && _live.value.link == LinkState.CONNECTED
        return a.copy(log = (listOf(LogEvent(kind, name, System.currentTimeMillis())) + a.log).take(50), sent = a.sent + if (connected) 1 else 0)
    }

    /**
     * Shows a sample call, missed call or chat on the bike, to see how the display looks. Real ones arrive on their
     * own from the phone's notifications, so a test never touches the missed-call or chat counts or the history.
     */
    fun relay(kind: String, nameIn: String) {
        val name = nameIn.trim().take(32).ifEmpty { "Rohan" }
        if (_live.value.link != LinkState.CONNECTED) { toast("Link your bike first, then try again."); return }
        when (kind) {
            "ring" -> { ring(name, test = true); buzz(30, 60, 30); toast("Test call from $name. It stops on its own in 25 s.", log = "Test call") }
            "missed" -> { pushFrame("Missed call (test)", app.waylink.core.Protocol.missedCall(name)); toast("Test missed call sent.") }
            "wa" -> { pushFrame("WhatsApp (test)", app.waylink.core.Protocol.whatsAppAlert(name)); toast("$name on the display for 6 s.", log = "Test chat") }
        }
    }

    /** The key of the phone's own call card while it rings or the call is on, so its removal ends the call here. */
    private var realCall: String? = null

    /** A real call or chat read from the phone's notifications (needs notification access), passed on per the switches. */
    private fun onPhoneEvent(e: PhoneEvent) {
        val a = _state.value.settings.alerts
        val linked = _live.value.link == LinkState.CONNECTED
        val now = System.currentTimeMillis()
        when (e.kind) {
            PhoneEvent.Kind.CALL, PhoneEvent.Kind.WA_CALL -> {
                if (if (e.kind == PhoneEvent.Kind.CALL) !a.calls else !a.waCalls) return
                realCall = e.key
                ringJob?.cancel()
                _live.update { it.copy(call = Call(e.name, true, now)) }
                commit { it.copy(alerts = logAlert(it.alerts, "call", e.name)) }
            }
            PhoneEvent.Kind.CALL_ANSWERED -> if (realCall == e.key) _live.update { l -> l.copy(call = l.call?.copy(ringing = false, since = now)) }
            PhoneEvent.Kind.CALL_GONE -> if (realCall == e.key) { realCall = null; _live.update { it.copy(call = null) } }
            PhoneEvent.Kind.MISSED -> {
                if (!a.calls) return
                if (realCall != null) { realCall = null; _live.update { it.copy(call = null) } }
                commit { it.copy(alerts = logAlert(it.alerts, "missed", e.name).let { x -> x.copy(missed = x.missed + NamedEvent(e.name, now)) }) }
                if (linked) pushFrame("Missed call", app.waylink.core.Protocol.missedCall(e.name))
            }
            PhoneEvent.Kind.WA -> {
                autoReply(e)
                if (!a.waMsgs) return
                commit { it.copy(alerts = logAlert(it.alerts, "wa", e.name).let { x -> x.copy(wa = x.wa + NamedEvent(e.name, now)) }) }
                if (linked) pushFrame("WhatsApp", app.waylink.core.Protocol.whatsAppAlert(e.name))
            }
            PhoneEvent.Kind.SMS -> {
                autoReply(e)
                if (!a.sms) return
                commit { it.copy(alerts = logAlert(it.alerts, "sms", e.name)) }
                if (linked) pushFrame("SMS", app.waylink.core.Protocol.smsAlert(e.name))
            }
        }
    }

    /** Who got an auto-reply and when, so each sender gets one per half hour, not one per message. */
    private val replied = mutableMapOf<String, Long>()

    /** Is the rider riding, for auto-reply: a ride recording or the bike linked ("riding"), or only linked ("linked"). */
    fun riding(): Boolean {
        val l = _live.value
        val linked = l.link == LinkState.CONNECTED
        return if (_state.value.settings.autoReplyWhen == "linked") linked else linked || l.rec != null || l.nav != null
    }

    private fun autoReply(e: PhoneEvent) {
        val st = _state.value.settings
        if (!st.autoReply || !riding() || st.autoReplyText.isBlank()) return
        val now = System.currentTimeMillis()
        val who = e.name.lowercase()
        if ((replied[who] ?: 0L) > now - 30 * 60_000L) return
        if (!PhoneFeed.reply(getApplication(), e.key, st.autoReplyText.trim().take(300))) return
        replied[who] = now
        commit { it.copy(alerts = logAlert(it.alerts, "reply", e.name, count = false)) }
    }

    fun setAutoReply(text: String? = null, whenKey: String? = null) = commit { s ->
        s.copy(settings = s.settings.copy(
            autoReplyText = text?.trim()?.take(300)?.ifEmpty { null } ?: s.settings.autoReplyText,
            autoReplyWhen = whenKey ?: s.settings.autoReplyWhen,
        ))
    }

    // ---------- Crash detection ----------
    // Made on first use: init (above) runs before this class's later fields are set up, so no lazy delegate here.
    private var cw: CrashWatch? = null
    private fun crashWatch(): CrashWatch = cw ?: CrashWatch(getApplication()) { viewModelScope.launch { crashDetected(test = false) } }.also { cw = it }
    private var crashJob: Job? = null
    private var alarm: android.media.Ringtone? = null

    /** A crash (or the try-out): a loud alarm and buzzing, and help is called when the countdown runs out. */
    fun crashDetected(test: Boolean) {
        if (_live.value.crash != null) return
        _live.update { it.copy(crash = System.currentTimeMillis(), crashTest = test, rideMode = false) }
        val ctx = getApplication<Application>()
        alarm = runCatching {
            android.media.RingtoneManager.getRingtone(ctx, android.media.RingtoneManager.getDefaultUri(android.media.RingtoneManager.TYPE_ALARM))?.apply {
                audioAttributes = android.media.AudioAttributes.Builder().setUsage(android.media.AudioAttributes.USAGE_ALARM)
                    .setContentType(android.media.AudioAttributes.CONTENT_TYPE_SONIFICATION).build()
                if (!test) play()
            }
        }.getOrNull()
        crashJob?.cancel()
        crashJob = viewModelScope.launch {
            repeat(app.waylink.core.CrashLogic.COUNTDOWN_S) { buzz(400, 200, 400); delay(1000) }
            alarm?.stop()
            if (test) { _live.update { it.copy(crash = null) }; toast("That’s what a crash looks like. Help would be called now.") } else callForHelp()
        }
    }

    /** "I'm OK": stops the alarm and the countdown. */
    fun crashOk() {
        crashJob?.cancel(); alarm?.stop(); alarm = null
        val test = _live.value.crashTest
        _live.update { it.copy(crash = null) }
        if (!test) toast("Glad you’re OK. Ride safe.")
    }

    /** Calls the emergency contact (straight away when Waylink may place calls), and opens SOS. */
    fun callForHelp() {
        crashJob?.cancel(); alarm?.stop(); alarm = null
        val ctx = getApplication<Application>()
        val p = _state.value.profile
        val n = p.icePhone.ifBlank { _state.value.country.sos }.replace(" ", "")
        val can = p.icePhone.isNotBlank() && androidx.core.content.ContextCompat.checkSelfPermission(ctx, android.Manifest.permission.CALL_PHONE) == android.content.pm.PackageManager.PERMISSION_GRANTED
        val i = android.content.Intent(if (can) android.content.Intent.ACTION_CALL else android.content.Intent.ACTION_DIAL, android.net.Uri.parse("tel:" + android.net.Uri.encode(n)))
            .addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
        runCatching { ctx.startActivity(i) }
        _live.update { it.copy(crash = null, ask = "sos") }
    }

    fun clearMissed() { commit { it.copy(alerts = it.alerts.copy(missed = emptyList())) }; toast("Missed calls cleared.") }
    fun clearWa() { commit { it.copy(alerts = it.alerts.copy(wa = emptyList())) }; toast("WhatsApp alerts cleared.") }

    fun toggleAlert(key: String) { buzz(6); commit { s ->
        val a = s.settings.alerts
        s.copy(settings = s.settings.copy(alerts = when (key) {
            "calls" -> a.copy(calls = !a.calls)
            "waCalls" -> a.copy(waCalls = !a.waCalls)
            "sms" -> a.copy(sms = !a.sms)
            else -> a.copy(waMsgs = !a.waMsgs)
        }))
    }
        val a = _state.value.settings.alerts
        sound.click(when (key) { "calls" -> a.calls; "waCalls" -> a.waCalls; else -> a.waMsgs })
    }

    private var ringJob: Job? = null

    /** Shows an incoming call; unanswered after 25 s it becomes a missed call. */
    private fun ring(name: String, test: Boolean = false) {
        _live.update { it.copy(call = Call(name, true, System.currentTimeMillis())) }
        ringJob?.cancel()
        ringJob = viewModelScope.launch {
            delay(25_000)
            val c = _live.value.call
            if (c != null && c.ringing) {
                _live.update { it.copy(call = null) }
                if (!test) commit { it.copy(alerts = logAlert(it.alerts, "missed", c.name).let { x -> x.copy(missed = x.missed + NamedEvent(c.name, System.currentTimeMillis())) }) }
            }
        }
    }

    fun answerCall() { ringJob?.cancel(); if (!realAct(answer = true)) return; _live.update { l -> l.copy(call = l.call?.copy(ringing = false, since = System.currentTimeMillis())) } }
    fun declineCall() { ringJob?.cancel(); if (!realAct(answer = false)) return; _live.update { it.copy(call = null) } }
    fun endCall() { ringJob?.cancel(); if (!realAct(answer = false)) return; _live.update { it.copy(call = null) }; toast("Call ended.") }

    fun openRideMode(open: Boolean) {
        if (open) buzz(12)
        // The phone's battery, with or without a bike linked (it read "—" until the first link).
        val bat = if (open) PhoneStatus.read(getApplication()).battery else null
        _live.update { it.copy(rideMode = open, battery = bat ?: it.battery) }
    }

    /**
     * For a real call, presses Answer or Decline on the phone's own call card. False (and a hint) when the card
     * has no such button, so the screen keeps showing the call instead of pretending it was handled.
     */
    private fun realAct(answer: Boolean): Boolean {
        val key = realCall ?: return true
        if (PhoneFeed.act(key, answer)) return true
        toast(if (answer) "Couldn’t answer from here. Answer on the phone." else "Couldn’t decline from here. Use the phone.")
        return false
    }

    /** A handlebar press: the M button on the bike (while a call shows), or the simulated bike. */
    fun press(kind: String) {
        // With a call showing, a tap answers and a long press declines or ends it.
        val call = _live.value.call
        if (call != null) {
            if (kind == "tap" && call.ringing) answerCall() else if (call.ringing) declineCall() else endCall()
            commit { it.copy(alerts = logAlert(it.alerts, "button", if (kind == "tap") "Tap · Answer" else "Long press · ${if (call.ringing) "Decline" else "End call"}", count = false)) }
            return
        }
        // No call: on most Pulsars M only changes the display's own screens. Only a display Bajaj says controls
        // music (the NS400Z) gets media keys, and only with that switch on; otherwise nothing reaches the phone.
        val music = _state.value.model.connect?.music == true && _state.value.settings.handlebarMedia
        if (!music) { toast("No call right now."); return }
        val label = if (kind == "tap") "Play / pause" else "Next track"
        commit { it.copy(alerts = logAlert(it.alerts, "button", "${if (kind == "tap") "Tap" else "Long press"} · $label", count = false)) }
        val ctx = getApplication<Application>()
        val playing = PhoneStatus.musicActive(ctx)
        PhoneStatus.media(ctx, next = kind != "tap")
        buzz(10)
        toast(if (kind == "tap") (if (playing) "Paused" else "Playing") else "Next track")
    }

    fun fmt() = Fmt(_state.value.country.locale)

    // ---------- Link ----------
    /** Can this phone pair at all, and is Bluetooth on? */
    fun btSupported() = link.supported
    fun btEnabled() = link.enabled

    /** Look for bikes (web pair()); [showAll] lists every device nearby, for clusters that don't advertise the service. */
    fun pair(showAll: Boolean = false) {
        if (!link.supported) { toast("This phone has no Bluetooth LE. Try the simulated bike."); return }
        if (!link.enabled) { toast("Turn on Bluetooth first."); return }
        if (_live.value.simulated) quietSimOff()
        link.scan(showAll)
    }

    fun stopScan() { link.stopScan(); if (_live.value.link == LinkState.SCANNING) _live.update { it.copy(link = LinkState.IDLE) } }

    /** The rider picked a bike from the list: remember it on this vehicle and link. */
    fun connectTo(b: FoundBike) {
        commit { it.updateVehicle { v -> v.copy(bike = app.waylink.core.PairedBike(b.address, b.name)) } }
        link.connect(b.address, b.name)
    }

    fun reconnect() {
        val bike = _state.value.vehicle.bike
        val id = bike.id ?: run { pair(false); return }
        if (!link.enabled) { toast("Turn on Bluetooth first."); return }
        if (_live.value.simulated) quietSimOff()
        link.connect(id, bike.name)
    }

    /** Cancel, Stop or Disconnect (web cancel-link / disconnect). */
    fun disconnect() {
        if (_live.value.simulated) { simOff(); return }
        streamJob?.cancel()
        link.disconnect()
        sound.click(false)
        ensureGeo()
    }

    /** Forget this bike: unlink and drop its address from the vehicle. */
    fun forgetBike() {
        if (_live.value.simulated) quietSimOff() else link.forget()
        streamJob?.cancel()
        commit { it.updateVehicle { v -> v.copy(bike = app.waylink.core.PairedBike()) } }
        _live.update { it.copy(link = LinkState.IDLE, linkName = null) }
        toast("Bike forgotten. Pair it again any time.")
    }

    private fun onRealLinked() {
        buzz(15); sound.click(true)
        logLink("Linked. Status every 5 s, turns every 0.8 s")
        startStream()
        toast("Linked to ${link.deviceName}.")
        onLinked()
        ensureGeo()
    }

    private fun quietSimOff() { streamJob?.cancel(); _live.update { it.copy(link = LinkState.IDLE, simulated = false, engine = null) } }

    fun simOn() {
        if (!_live.value.simulated && _live.value.link != LinkState.IDLE) link.disconnect()
        if (_live.value.link != LinkState.CONNECTED) { buzz(15); sound.click(true) }
        logLink("Simulated cluster: started"); logLink("Linked. Status every 5 s, turns every 0.8 s")
        _live.update { it.copy(link = LinkState.CONNECTED, simulated = true, engine = 83, speed = 0) }
        startStream()
        toast("Simulated cluster linked.")
        onLinked()
        ensureGeo()
    }

    // The frames the cluster would get, built by the real protocol code, so "Show Bluetooth messages" has something to show.
    private var streamJob: Job? = null
    /** When the last status frame went out; zeroed to send one at once (a call started, was answered or ended). */
    private var beat = 0L
    private fun pushFrame(label: String, bytes: ByteArray) {
        // A real cluster gets the bytes too; the simulated one only shows them.
        val ch = when {
            label.startsWith("Turn") -> "tbt"; label.startsWith("Missed call") -> "missedCall"
            label.startsWith("WhatsApp") || label.startsWith("SMS") -> "alerts"; else -> "general"
        }
        // Only the newest turn and status matter to the bike; alerts are all sent.
        val slot = when { ch == "tbt" -> "tbt"; label == "Status" -> "status"; label.startsWith("Status") -> "legacy"; else -> null }
        if (!_live.value.simulated) link.write(ch, bytes, slot)
        _live.update { it.copy(frames = (it.frames + "$label · ${app.waylink.core.Protocol.hex(bytes)}").takeLast(6), lastFrame = label to bytes, frameCount = it.frameCount + 1) }
    }
    private var batteryTold = -1
    private fun startStream() {
        streamJob?.cancel()
        batteryTold = -1
        streamJob = viewModelScope.launch {
            beat = 0L
            var guiding = false
            while (_live.value.link == LinkState.CONNECTED) {
                val l = _live.value
                val now = System.currentTimeMillis()
                if (now - beat >= app.waylink.core.Protocol.HEARTBEAT_MS) {
                    beat = now
                    val call = l.call
                    // The phone's real battery, signal and volume, every heartbeat.
                    val ph = PhoneStatus.read(getApplication())
                    val cs = if (call == null) 0 else if (call.ringing) app.waylink.core.Protocol.Call.INCOMING else app.waylink.core.Protocol.Call.ACTIVE
                    val bat = ph.battery ?: l.battery ?: 80
                    pushFrame("Status", app.waylink.core.Protocol.generalV2(bat, cs, call?.name, _state.value.alerts.missed.size,
                        volumeLevel = ph.volume, signalBars = ph.bars ?: 4, phoneModel = ph.model, callAcceptAck = link.acceptAck, callRejectAck = link.rejectAck))
                    // Older cluster firmware (on some models and years) reads calls from the legacy frame instead.
                    if (call != null) pushFrame("Status (legacy)", app.waylink.core.Protocol.generalLegacy(bat, cs, call.name, _state.value.alerts.missed.size,
                        ph.volume, link.acceptAck, link.rejectAck))
                    _live.update { it.copy(battery = ph.battery ?: it.battery) }
                    if (bat / 10 != batteryTold) { batteryTold = bat / 10; logLink("Phone battery ${ph.battery?.let { b -> "$b %" } ?: "unknown"} sent to the bike") }
                }
                // Ended or arrived: clear the bike's turn screen, or it keeps showing the last turn and distance.
                if (l.nav == null && guiding) pushFrame("Turn off", app.waylink.core.Protocol.tbtStopFrame())
                guiding = l.nav != null
                l.nav?.let { n ->
                    val eta = java.time.Instant.ofEpochMilli(n.eta).atZone(java.time.ZoneId.systemDefault())
                    pushFrame("Turn", app.waylink.core.Protocol.tbtFrame(app.waylink.core.Maneuvers.of(n.maneuver).op, n.stepMeters, n.totalMeters,
                        (eta.hour + 11) % 12 + 1, eta.minute, eta.hour < 12, n.exit, if (_state.value.settings.streetNames) n.street else ""))
                }
                delay(app.waylink.core.Protocol.TBT_STREAM_MS)
            }
        }
    }

    fun simOff() {
        val was = _live.value.link == LinkState.CONNECTED
        streamJob?.cancel(); sound.click(false); logLink("Disconnected"); _live.update { it.copy(link = LinkState.IDLE, simulated = false, engine = null) }
        if (was) onLinkLost(idle = true)
        ensureGeo()
    }

    // ---------- Route ----------
    private var navJob: Job? = null

    private fun etaFor(total: Double): Long {
        val sp = _live.value.speed
        val v = if (sp > 5) sp / 3.6 else 11.1
        return System.currentTimeMillis() + (total / v * 1000).toLong()
    }

    override fun startRehearsal() {
        val st = app.waylink.core.Rehearsal.STEPS[0]
        val total = app.waylink.core.Rehearsal.totalMeters
        _live.update { it.copy(nav = Nav("rehearse", 0, st.maneuver, st.m, total, st.street, st.say, st.exit, etaFor(total)), navSpeed = 1) }
        toast(if (_live.value.link == LinkState.CONNECTED) "Turns are streaming to your bike." else "Rehearsing on the phone. Link the bike to see it on the cluster.")
        navJob?.cancel()
        navJob = viewModelScope.launch {
            var last = System.currentTimeMillis()
            while (true) {
                delay(250)
                val now = System.currentTimeMillis()
                val dt = (now - last) / 1000.0; last = now
                val n = _live.value.nav ?: break
                if (n.mode != "rehearse") break
                val sp = _live.value.speed
                val v = (if (sp > 5) sp / 3.6 else 11.1) * _live.value.navSpeed
                val step = n.stepMeters - v * dt
                val total = maxOf(0.0, n.totalMeters - v * dt)
                if (step <= 0) nextTurn() else _live.update { it.copy(nav = n.copy(stepMeters = step, totalMeters = total, eta = etaFor(total))) }
            }
        }
    }

    override fun nextTurn() {
        val n = _live.value.nav ?: return
        buzz(10)
        if (n.mode != "rehearse") return
        val steps = app.waylink.core.Rehearsal.STEPS
        val total = maxOf(0.0, n.totalMeters - maxOf(0.0, n.stepMeters))
        val i = n.idx + 1
        if (i >= steps.size) { endNav(); toast("You’ve arrived."); return }
        val st = steps[i]
        _live.update { it.copy(nav = n.copy(idx = i, maneuver = st.maneuver, stepMeters = st.m, totalMeters = total, street = st.street, say = st.say, exit = st.exit, eta = etaFor(total))) }
    }

    override fun setNavSpeed(x: Int) = _live.update { it.copy(navSpeed = x.coerceIn(1, 16)) }

    fun setTurn(t: TurnTest) = _live.update { it.copy(turn = t.copy(m = t.m.coerceIn(0, 3000), exit = t.exit.coerceIn(1, 7), street = t.street.take(31))) }

    override fun sendTurn() {
        val t = _live.value.turn
        val m = app.waylink.core.Maneuvers.of(t.maneuver)
        val street = t.street.trim()
        navJob?.cancel()
        _live.update {
            it.copy(nav = Nav(
                "single", 0, t.maneuver, t.m.toDouble(), t.m + 1200.0, street, if (street.isNotEmpty()) "${m.label} · $street" else m.label,
                if (m.glyph.startsWith("roundabout")) t.exit else 0, System.currentTimeMillis() + 6 * 60_000,
            ))
        }
        if (_live.value.link != LinkState.CONNECTED) toast("Showing on the phone. Link the bike to see it on the cluster.")
    }

    /** Drags the single test turn's distance. */
    override fun setNavDistance(m: Double) {
        val n = _live.value.nav ?: return
        val d = m - n.stepMeters
        _live.update { it.copy(nav = n.copy(stepMeters = m, totalMeters = maxOf(m, n.totalMeters + d))) }
    }

    override fun endNav() {
        val n = _live.value.nav
        // Ending a live route here only stops following it; the maps app keeps guiding until it is closed there.
        if (n?.mode == "maps") muted = NavFeed.turn.value?.first
        stopDemo()
        slowSince = null
        RideKeeper.clearRoute(getApplication())
        navJob?.cancel(); navJob = null; _live.update { it.copy(nav = null, navPaused = false) }
        planJob?.cancel(); planJob = null
        if (way != null || _way.value.planning) {
            way = null; wayOthers = emptyList(); placesJob?.cancel()
            _way.update { WayUi(arrival = it.arrival, demoRate = it.demoRate) }
            stopWayGps()
        }
    }

    // ---------- Ride with Waylink: OSRM routes on OpenStreetMap, turns from the phone's GPS ----------
    private var way: app.waylink.core.WayRoute? = null
    private var wayOthers: List<app.waylink.core.WayRoute> = emptyList()
    private var planJob: Job? = null
    private var placesJob: Job? = null
    private var demoJob: Job? = null
    private var lastReroute = 0L
    private var lastFasterCheck = 0L
    private var slowSince: Long? = null
    /** At least this long between new routes: short after riding the current one, longer when a new one didn't help. */
    private var rerouteGap = 8_000L
    private var replanning = false
    /** The last raw fix, for a speed when the phone doesn't give one. */
    private var rawFix: Triple<Double, Double, Long>? = null
    private var navNoted = 0L
    private var gpsWatch: Job? = null
    private val _way = MutableStateFlow(WayUi())
    /** The route Waylink is following, its other ways and place names, for En route and ride mode. */
    val wayUi: StateFlow<WayUi> = _way.asStateFlow()


    private val wayListener = android.location.LocationListener { l ->
        wayFix(l.latitude, l.longitude, if (l.hasSpeed()) l.speed * 3.6 else null, if (l.hasAccuracy()) l.accuracy.toDouble() else 999.0,
            course = if (l.hasBearing()) l.bearing.toDouble() else null)
    }
    private var wayWatching = false

    /** Waylink navigation follows the phone's real GPS, even with the simulated bike. */
    private fun startWayGps() {
        if (wayWatching || !hasLocation()) return
        try {
            val provider = if (locations.isProviderEnabled(android.location.LocationManager.GPS_PROVIDER)) android.location.LocationManager.GPS_PROVIDER
                else android.location.LocationManager.NETWORK_PROVIDER
            locations.requestLocationUpdates(provider, 1000L, 0f, wayListener, android.os.Looper.getMainLooper())
            wayWatching = true
            // No fix for 10 s on a ride: say so on screen and in the log, as the turns can't move without one.
            rawFix = null
            gpsWatch?.cancel()
            gpsWatch = viewModelScope.launch {
                while (true) {
                    delay(5_000)
                    val last = rawFix ?: continue
                    val age = (System.currentTimeMillis() - last.third) / 1000
                    if (age >= 10 && !_live.value.gpsErr && !_way.value.demo) { _live.update { it.copy(gpsErr = true) }; logLink("No GPS for $age s") }
                }
            }
        } catch (e: Exception) { _live.update { it.copy(gpsErr = true) } }
    }

    private fun stopWayGps() {
        if (wayWatching) { runCatching { locations.removeUpdates(wayListener) }; wayWatching = false }
        gpsWatch?.cancel(); gpsWatch = null
        if (_live.value.rec == null) _live.update { it.copy(speed = 0) }
    }

    /** Rides to a place with Waylink's own turn-by-turn: OSRM plans the route and each turn goes to the bike. */
    override fun rideWithWaylink(lat: Double, lng: Double, name: String) {
        if (!lat.isFinite() || !lng.isFinite() || lat !in -90.0..90.0 || lng !in -180.0..180.0) { toast("That place has no position. Pick it from the search."); return }
        if (!hasLocation()) { toast("Allow location so Waylink can find your route."); return }
        val dest = name.trim().take(80).ifEmpty { "your destination" }
        _way.update { it.copy(planning = true) }
        planJob?.cancel()
        planJob = viewModelScope.launch {
            val here = currentFix()
            if (here == null) { _way.update { it.copy(planning = false) }; toast("Couldn’t get your location. Try again outside."); return@launch }
            if (haversine(listOf(here.first, here.second), listOf(lat, lng)) < 60) { _way.update { it.copy(planning = false) }; toast("You’re already there."); return@launch }
            val all = planRoutes(here.first, here.second, lat, lng, dest)
            if (all.isEmpty()) { _way.update { it.copy(planning = false) }; toast("Couldn’t find a route there. Check your connection and try again."); return@launch }
            navJob?.cancel(); navJob = null
            stopDemo(); way = null // a new ride, not a reroute
            useWay(all.first(), all.drop(1))
            RideKeeper.saveRoute(getApplication(), lat, lng, dest)
            RideKeeper.addRecent(getApplication(), lat, lng, dest)
            _way.update { it.copy(planning = false) }
            lastReroute = System.currentTimeMillis(); lastFasterCheck = System.currentTimeMillis(); rerouteGap = 8_000L
            startWayGps()
            toast(if (_live.value.link == LinkState.CONNECTED) "Turns are going to your bike." else "Navigating on the phone. Link the bike to see turns on the cluster.")
        }
    }

    /** The same, from typed words: the place search finds it near the phone first. */
    override fun rideWithWaylink(query: String) {
        val q = query.trim().take(120)
        if (q.isEmpty()) { toast("Type where you’re riding to."); return }
        _way.update { it.copy(planning = true) }
        viewModelScope.launch {
            val near = lastAny()
            val r = PlaceSearch.search(getApplication(), q, near?.latitude, near?.longitude)
            val h = r.hits.firstOrNull()
            if (h == null) { _way.update { it.copy(planning = false) }; toast("Couldn’t find “$q”. Try a fuller name.", log = "Couldn’t find that place"); return@launch }
            rideWithWaylink(h.lat, h.lng, h.title)
        }
    }

    /** Where the phone is: a recent fix if there is one, else one fresh fix (up to 12 s). */
    private suspend fun currentFix(fresh: Boolean = false): Pair<Double, Double>? {
        if (!hasLocation()) return null
        if (!fresh) lastAny()?.takeIf { System.currentTimeMillis() - it.time < 2 * 60_000 }?.let { return it.latitude to it.longitude }
        return kotlinx.coroutines.withTimeoutOrNull(12_000) {
            kotlinx.coroutines.suspendCancellableCoroutine<Pair<Double, Double>?> { cont ->
                try {
                    val provider = listOf(android.location.LocationManager.GPS_PROVIDER, android.location.LocationManager.NETWORK_PROVIDER).firstOrNull { locations.isProviderEnabled(it) }
                    if (provider == null) { cont.resumeWith(Result.success(null)); return@suspendCancellableCoroutine }
                    androidx.core.location.LocationManagerCompat.getCurrentLocation(
                        locations, provider, null as android.os.CancellationSignal?, androidx.core.content.ContextCompat.getMainExecutor(getApplication()),
                        androidx.core.util.Consumer<android.location.Location?> { l -> if (cont.isActive) cont.resumeWith(Result.success((l ?: lastAny())?.let { it.latitude to it.longitude })) })
                } catch (e: SecurityException) { if (cont.isActive) cont.resumeWith(Result.success(null)) }
            }
        } ?: lastAny()?.let { it.latitude to it.longitude }
    }

    /**
     * OSRM's routes from here to there, quickest first; empty on any failure. With [heading], one that starts the way
     * the rider is going, or any route when no road there runs that way.
     */
    private suspend fun planRoutes(fLat: Double, fLng: Double, tLat: Double, tLng: Double, name: String, heading: Double? = null): List<app.waylink.core.WayRoute> {
        if (heading != null) askRoutes(fLat, fLng, tLat, tLng, name, heading).let { if (it.isNotEmpty()) return it }
        return askRoutes(fLat, fLng, tLat, tLng, name, null)
    }

    private suspend fun askRoutes(fLat: Double, fLng: Double, tLat: Double, tLng: Double, name: String, heading: Double?): List<app.waylink.core.WayRoute> = withContext(Dispatchers.IO) {
        runCatching {
            val c = java.net.URL(app.waylink.core.WayRoute.url(fLat, fLng, tLat, tLng, heading)).openConnection() as java.net.HttpURLConnection
            try {
                c.connectTimeout = 10_000; c.readTimeout = 15_000
                c.setRequestProperty("User-Agent", "Waylink/1.0 (Android; github.com/krishnaar21/Waylink)"); c.setRequestProperty("Accept", "application/json")
                if (c.responseCode != 200) return@runCatching emptyList<app.waylink.core.WayRoute>()
                val body = c.inputStream.bufferedReader().use { it.readText().take(8_000_000) }
                app.waylink.core.WayRoute.parse(body, tLat, tLng, name, app.waylink.core.Geo.leftHand(_state.value.country.code))
            } finally { c.disconnect() }
        }.getOrDefault(emptyList())
    }

    private var navMeters = 0.0
    private var navSeconds = 0.0
    private var lastNavFix: Triple<Double, Double, Long>? = null

    private fun useWay(n: app.waylink.core.WayRoute, others: List<app.waylink.core.WayRoute>) {
        // A new ride (not a reroute): start the clock and the odometer for the arrival card.
        if (way == null) { navMeters = 0.0; navSeconds = 0.0; lastNavFix = null; _way.update { it.copy(arrival = null) } }
        way = n; wayOthers = others
        _way.update {
            it.copy(via = n.via, steps = n.steps, places = emptyMap(),
                options = others.mapIndexed { i, o -> RouteOption(i, o.via, o.total / 1000, Math.round(o.seconds / 60).toInt()) })
        }
        showWay(0, n.steps.firstOrNull()?.at ?: n.total, n.total)
        namePlaces(n)
    }

    /** Where each turn is (town, and the area within it), looked up gently in the background for grouping Next turns. */
    private fun namePlaces(n: app.waylink.core.WayRoute) {
        placesJob?.cancel()
        placesJob = viewModelScope.launch(Dispatchers.IO) {
            if (!android.location.Geocoder.isPresent()) return@launch
            val geo = android.location.Geocoder(getApplication(), java.util.Locale.ENGLISH)
            var last: Triple<Double, Double, Pair<String, String>>? = null
            n.steps.forEachIndexed { i, st ->
                if (way !== n) return@launch
                if (st.lat == 0.0 && st.lng == 0.0) return@forEachIndexed
                // Turns close together share a place, which saves lookups in town.
                val l = last
                if (l != null && haversine(listOf(l.first, l.second), listOf(st.lat, st.lng)) < 700) { _way.update { it.copy(places = it.places + (i to l.third)) }; return@forEachIndexed }
                @Suppress("DEPRECATION")
                val a = runCatching { geo.getFromLocation(st.lat, st.lng, 1)?.firstOrNull() }.getOrNull()
                if (a == null) { delay(1500); return@forEachIndexed }
                val town = a.locality ?: a.subAdminArea ?: a.adminArea ?: ""
                val area = a.subLocality ?: a.thoroughfare ?: town
                last = Triple(st.lat, st.lng, town to area)
                _way.update { it.copy(places = it.places + (i to (town to area))) }
                delay(400)
            }
        }
    }

    /** Rides the other route the rider picked on En route. */
    override fun switchRoute(id: Int) {
        val cur = way ?: return
        val pick = wayOthers.getOrNull(id) ?: return
        useWay(pick, (wayOthers - pick + cur).sortedBy { it.seconds })
        toast(if (pick.via.isEmpty()) "Switched route." else "Switched to the route via ${pick.via}.", log = "Switched route")
    }

    private fun showWay(i: Int, stepMeters: Double, total: Double) {
        val n = way ?: return
        val st = n.steps.getOrNull(i) ?: return
        val old = _live.value.nav
        if (old != null && old.mode == "way" && old.idx != i) buzz(10)
        val eta = if (n.total > 0) System.currentTimeMillis() + (n.seconds * total / n.total * 1000).toLong() else etaFor(total)
        _live.update { it.copy(nav = Nav("way", i, st.maneuver, stepMeters, total, st.street, st.say, st.exit, eta)) }
    }

    private fun wayFix(lat: Double, lng: Double, kmhIn: Double?, acc: Double, fromDemo: Boolean = false, course: Double? = null) {
        // While the fake ride runs, the real GPS stays out of it.
        if (_way.value.demo && !fromDemo) return
        val n = way ?: return
        if (_live.value.nav?.mode != "way" || acc < 0 || acc >= 200) return
        val now = System.currentTimeMillis()
        // Some fixes carry no speed. Taking that as 0 paused the turns for good, so work it out from the move instead.
        val kmh = kmhIn ?: rawFix?.let { (a, b, t) -> if (now > t) haversine(listOf(a, b), listOf(lat, lng)) / ((now - t) / 1000.0) * 3.6 else null } ?: _live.value.speed.toDouble()
        rawFix = Triple(lat, lng, now)
        if (!fromDemo && _live.value.rec == null) _live.update { it.copy(speed = maxOf(0, Math.round(kmh).toInt()), gpsErr = false) }
        // Stopped for 4 s: "Paused", and the ride's own distance waits. The turn still follows the phone, so crawling up
        // to a turn in traffic keeps counting down; only a new route waits, as GPS drifts at a standstill.
        val still = kmh < 4
        if (still) {
            if (slowSince == null) slowSince = now
            if (!_live.value.navPaused && now - (slowSince ?: now) >= 4000) _live.update { it.copy(navPaused = true) }
        } else {
            slowSince = null
            if (_live.value.navPaused) _live.update { it.copy(navPaused = false) }
        }
        if (!_live.value.navPaused) {
            lastNavFix?.let { (pl, pg, pt) ->
                val d = haversine(listOf(pl, pg), listOf(lat, lng))
                if (d < 2000) navMeters += d
                navSeconds += (now - pt) / 1000.0 * (if (fromDemo) _way.value.demoRate else 1)
            }
            lastNavFix = Triple(lat, lng, now)
        }
        // The phone's heading is only worth trusting while moving.
        val at = n.update(lat, lng, acc, course.takeIf { fromDemo || kmh >= 7 }, still)
        var lost = false
        when (val p = at) {
            is app.waylink.core.WayRoute.Progress.On -> {
                showWay(p.step, p.stepMeters, p.totalMeters)
                lost = p.reroute
                if (!lost) rerouteGap = 8_000L
                if (now - navNoted >= 10_000 || (lost && now - navNoted >= 3_000)) {
                    navNoted = now
                    DiagLog.note("Turn ${p.step + 1} of ${n.steps.size} in ${p.stepMeters.toInt()} m, ${kmh.toInt()} km/h, GPS ±${acc.toInt()} m" + (if (lost) ", off the route" else "") + (if (still) ", stopped" else ""))
                }
                // Off the route: a new one from here.
                if (lost && !_way.value.demo && !replanning && now - lastReroute > rerouteGap && planJob?.isActive != true) { lastReroute = now; replan(n, lat, lng, "New route from here.") }
            }
            app.waylink.core.WayRoute.Progress.Arrived -> {
                buzz(20)
                val done = Arrival(n.name, navMeters, navSeconds, now, _way.value.demo)
                endNav()
                _way.update { it.copy(arrival = done) }
                openRideMode(false)
                toast("You’ve arrived at ${n.name}.", log = "Arrived")
                return
            }
        }
        // Every 5 minutes, ask again; switch if another way now saves 3+ minutes.
        val cur = _live.value.nav
        if (!lost && !_way.value.demo && now - lastFasterCheck > 300_000 && planJob?.isActive != true && cur != null && cur.mode == "way") {
            lastFasterCheck = now
            replan(n, lat, lng, null, ifFasterThan = (cur.eta - now) / 1000.0)
        }
    }

    /** Asks for routes from (lat, lng). With [ifFasterThan], only switches when the quickest saves 3+ minutes and 5 %. */
    private fun replan(n: app.waylink.core.WayRoute, lat: Double, lng: Double, why: String?, ifFasterThan: Double? = null) {
        planJob = viewModelScope.launch {
            replanning = true
            val all = try { planRoutes(lat, lng, n.destLat, n.destLng, n.name, n.heading) } finally { replanning = false }
            val best = all.firstOrNull() ?: run { DiagLog.note("New route: no answer, trying again"); return@launch }
            if (way !== n) return@launch
            if (ifFasterThan != null) {
                val saves = ifFasterThan - best.seconds
                if (saves < 180 || saves < ifFasterThan * 0.05) return@launch
                useWay(best, all.drop(1)); buzz(15)
                toast("Faster route found. Saves ${Math.round(saves / 60)} min.")
            } else {
                useWay(best, all.drop(1))
                rerouteGap = 20_000L // if this one doesn't fit either, ask less often
                if (why != null) toast(why)
            }
        }
    }

    // ---------- Pull to refresh ----------
    /** Pulled down on a tab: refresh what that tab shows from where the phone is now, never the whole ride. */
    fun pullRefresh(tab: String) {
        when (tab) {
            "today" -> { refreshWeather(); refreshNav(quiet = true) }
            "route", "ride" -> refreshNav(quiet = false)
        }
    }

    /** A fresh GPS fix through the usual path: the current turn, distances and arrival catch up. The route itself stays. */
    private fun refreshNav(quiet: Boolean) {
        val n = way ?: return
        if (_live.value.nav?.mode != "way" || _way.value.demo) return
        viewModelScope.launch {
            val p = currentFix(fresh = true)
            if (p == null) { if (!quiet) toast("Couldn’t get your location. Try again in a moment."); return@launch }
            slowSince = null; _live.update { it.copy(navPaused = false) }
            wayFix(p.first, p.second, 5.0, 10.0)
            if (_way.value.places.isEmpty()) namePlaces(n)
            if (!quiet) toast("Updated from where you are.")
        }
    }

    // ---------- Fake ride: drives the planned route without moving ----------
    /** Plays the route at riding speeds, slowing for turns, feeding the same path a real GPS fix takes. 20× by default, so a whole ride fits in a few minutes. */
    override fun toggleDemo() {
        if (_way.value.demo) { stopDemo(); return }
        val n = way ?: return
        _way.update { it.copy(demo = true) }
        openRideMode(true)
        toast("Fake ride playing. Tap Stop to end it.")
        var at = n.progress
        var route = n
        val held = HashSet<Int>(); var holdTicks = 0
        demoJob?.cancel()
        demoJob = viewModelScope.launch {
            while (true) {
                delay(500)
                val cur = way ?: break
                val nv = _live.value.nav ?: break
                if (!_way.value.demo || nv.mode != "way") break
                // A switched or new route starts from where the ride is on it.
                if (cur !== route) { route = cur; at = cur.progress; held.clear() }
                // Slower into a turn, quicker on the open road; every third turn, a short stop (a red light) to show the pause.
                if (nv.stepMeters < 50 && nv.idx % 3 == 1 && nv.idx !in held) { held += nv.idx; holdTicks = 11 }
                val kmh = if (holdTicks > 0) 0.0 else if (nv.stepMeters < 120) 22.0 else if (nv.stepMeters < 400) 38.0 else 52.0
                if (holdTicks > 0) holdTicks--
                // Faster plays cover more road per tick; the speed shown stays a real riding speed.
                at = minOf(cur.total, at + kmh / 3.6 * 0.5 * _way.value.demoRate)
                val p = cur.point(at) ?: break
                _live.update { it.copy(speed = Math.round(kmh).toInt()) }
                val ahead = cur.point(at + 3)
                val dir = if (ahead != null && at + 3 < cur.total) app.waylink.core.RouteFollower.bearing(p, ahead) else null
                wayFix(p.first, p.second, kmh, 5.0, fromDemo = true, course = dir)
            }
        }
    }

    /** 1× → 5× → 20× → 1×. */
    override fun cycleDemoRate() { buzz(8); _way.update { it.copy(demoRate = when (it.demoRate) { 1 -> 5; 5 -> 20; else -> 1 }) } }

    override fun closeArrival() = _way.update { it.copy(arrival = null) }

    private fun stopDemo() {
        demoJob?.cancel(); demoJob = null
        if (_way.value.demo) { _way.update { it.copy(demo = false) }; _live.update { it.copy(speed = 0, navPaused = false) }; slowSince = null }
    }

    // ---------- Live turns from a navigation app ----------
    /** A source the rider stopped following; it is heard again once that app's navigation ends and starts anew. */
    private var muted: String? = null

    private fun onLiveTurn(t: Pair<String, app.waylink.core.LiveTurn>?) {
        val src = _state.value.settings.navSource
        if (t == null) {
            muted = null
            if (_live.value.nav?.mode == "maps") { _live.update { it.copy(nav = null) }; toast("Navigation ended.") }
            return
        }
        val (key, turn) = t
        if (key != src || key == muted || !app.waylink.core.Platform.caps.readNavApps) return
        val cur = _live.value.nav
        if (cur != null && cur.mode != "maps") { navJob?.cancel(); navJob = null } // live turns win over a rehearsal
        val now = System.currentTimeMillis()
        val eta = turn.etaClock?.let { (h, m) ->
            val z = java.time.ZonedDateTime.now().withHour(h).withMinute(m).withSecond(0)
            (if (z.toInstant().toEpochMilli() < now - 3_600_000) z.plusDays(1) else z).toInstant().toEpochMilli()
        } ?: turn.etaMin?.let { now + it * 60_000L } ?: cur?.takeIf { it.mode == "maps" }?.eta ?: (now + 10 * 60_000)
        val total = turn.totalMeters ?: cur?.takeIf { it.mode == "maps" }?.totalMeters?.coerceAtLeast(turn.stepMeters) ?: turn.stepMeters
        if (cur?.mode != "maps") { buzz(15); toast("Following ${app.waylink.core.NavSource.of(key).name}.") }
        _live.update { it.copy(nav = Nav("maps", 0, turn.maneuver, turn.stepMeters, total, turn.street, turn.say, turn.exit, eta)) }
    }

    fun setTileLayout(key: String) {
        if (key !in listOf("cards", "icons", "list", "pills")) return
        commit { it.copy(settings = it.settings.copy(tileLayout = key)) }
    }

    fun setNavSource(key: String) {
        val k = app.waylink.core.NavSource.available().firstOrNull { it.key == key }?.key ?: return
        sound.click(true)
        commit { it.copy(settings = it.settings.copy(navSource = k)) }
        if (_live.value.nav?.mode == "maps") _live.update { it.copy(nav = null) }
        NavFeed.turn.value?.let(::onLiveTurn)
    }

    /** "personal" or "business": which WhatsApp the Open button starts. */
    fun setWaApp(key: String) {
        if (key !in listOf("personal", "business")) return
        sound.click(true)
        commit { it.copy(settings = it.settings.copy(waApp = key)) }
    }

    // ---------- Speed alert ----------
    private var speeding = false
    private var lastSpeedAlert = 0L

    fun setSpeedAlert(kmh: Int) {
        commit { it.copy(settings = it.settings.copy(speedAlert = app.waylink.core.SpeedAlert.clamp(kmh))) }
        speeding = false
    }

    /** Over the limit: a firm double buzz and a horn note, then quiet until back under (and at most every 20 s). */
    private fun checkSpeed(speed: Int) {
        val limit = _state.value.settings.speedAlert
        if (limit <= 0) { speeding = false; return }
        if (app.waylink.core.SpeedAlert.under(speed, limit)) { speeding = false; return }
        if (speeding || !app.waylink.core.SpeedAlert.over(speed, limit)) return
        speeding = true
        val now = System.currentTimeMillis()
        if (now - lastSpeedAlert < 20_000) return
        lastSpeedAlert = now
        buzz(120, 80, 120)
        sound.play(Sound.Fx.HORN)
        toast("Over $limit km/h")
    }

    // ---------- Saved places ----------
    fun savePlace(id: String?, name: String, kind: String, address: String, lat: Double?, lng: Double?, label: String = ""): String? {
        val n = name.trim().take(30)
        if (n.isEmpty()) return "Give it a name."
        if (address.isBlank() && (lat == null || lng == null)) return "Add an address, or pin where you are."
        val k = if (kind in listOf("home", "work", "pin")) kind else "pin"
        // Only one Home and one Work. A new Home takes the old one's place instead of adding a second (Krishna, 12-19:
        // saving Home again stacked up three "Home" chips).
        val old = if (k == "pin") null else state.value.places.firstOrNull { it.kind == k && it.id != id }
        val target = id ?: old?.id ?: app.waylink.core.uid()
        commit { s ->
            val list = if (old != null && id != null) s.places.filter { it.id != old.id } else s.places // an edited place became Home: the old Home goes
            val p = app.waylink.core.Place(id = target, name = n, kind = k, label = if (k == "pin") label.trim().take(20) else "", lat = lat?.let(::r6), lng = lng?.let(::r6), address = address.trim().take(600), added = list.firstOrNull { it.id == target }?.added ?: System.currentTimeMillis())
            s.copy(places = if (list.any { it.id == p.id }) list.map { if (it.id == p.id) p else it } else list + p)
        }
        toast(if (old != null) "${if (k == "home") "Home" else "Work"} updated." else if (id == null) "Place saved." else "Saved.")
        return null
    }

    fun deletePlace(id: String) { commit { s -> s.copy(places = s.places.filter { it.id != id }) }; toast("Place removed.") }

    /** Petrol pumps or hospitals near the phone: within 5 km, else 15 km. [done] gets the list, or null and why. */
    fun findNearby(kind: Nearby.Kind, done: (List<Nearby.Spot>?, String?) -> Unit) {
        val go = { lat: Double, lon: Double ->
            viewModelScope.launch {
                val r = runCatching { Nearby.find(kind, lat, lon).ifEmpty { Nearby.find(kind, lat, lon, 15_000) } }
                done(r.getOrNull(), if (r.isFailure) "Couldn’t reach the map service. Check your connection and try again." else null)
            }
        }
        if (_live.value.simulated) { go(sim[0], sim[1]); return }
        // Straight to a fix and the search: no town lookup first, which made the list take its time (Krishna, 12-19).
        locateOnce({ lat, lon, _, _ -> go(lat, lon) }, { done(null, it) }, lookup = false)
    }

    /**
     * Low fuel: finds the nearest petrol pump and starts voice navigation to it in the rider's maps app (two-wheeler
     * mode in Google Maps), whose turns then reach the bike as usual.
     */
    fun goNearestPump() {
        toast("Finding the nearest pump…")
        findNearby(Nearby.Kind.FUEL) { list, why ->
            val p = list?.minByOrNull { it.meters }
            if (p == null) { toast(why ?: "No pumps found nearby. Try Pumps nearby."); return@findNearby }
            val src = app.waylink.core.NavSource.of(_state.value.settings.navSource).let { if (it.readsNotifications) it else app.waylink.core.NavSource.of("gmaps") }
            if (!NavApps.go(getApplication(), src, p.name, p.lat, p.lng)) toast("No app can open maps.")
        }
    }

    /** Pins where the phone is now, for the place sheet. */
    fun placeHere(done: (lat: Double, lng: Double, label: String) -> Unit) = locateOnce({ lat, lon, place, _ -> done(lat, lon, place) }, ::toast)

    // ---------- Parked bike ----------
    /** Saves where the phone is now as the bike's parking spot. Location permission is asked by the screen first. */
    @android.annotation.SuppressLint("MissingPermission")
    fun saveParking() = locateOnce { lat, lng, _ -> setParking(lat, lng) }

    /** One location fix for the parking sheet: [onFix] gets latitude, longitude and accuracy in metres (if known). */
    fun locateOnce(onFix: (Double, Double, Float?) -> Unit) {
        if (_live.value.simulated) { onFix(sim[0], sim[1], 8f); return }
        if (!hasLocation()) { toast("Allow location to save where you parked."); return }
        val provider = when {
            locations.isProviderEnabled(android.location.LocationManager.GPS_PROVIDER) -> android.location.LocationManager.GPS_PROVIDER
            locations.isProviderEnabled(android.location.LocationManager.NETWORK_PROVIDER) -> android.location.LocationManager.NETWORK_PROVIDER
            else -> null
        }
        if (provider == null) { toast("Location is off. Turn it on in quick settings."); return }
        try {
            androidx.core.location.LocationManagerCompat.getCurrentLocation(
                locations, provider, null as android.os.CancellationSignal?, androidx.core.content.ContextCompat.getMainExecutor(getApplication()),
                androidx.core.util.Consumer<android.location.Location?> { loc ->
                val l = loc ?: locations.getLastKnownLocation(provider)
                if (l == null) toast("Couldn’t get a location fix. Try again outside.") else onFix(l.latitude, l.longitude, if (l.hasAccuracy()) l.accuracy else null)
            })
        } catch (e: SecurityException) { toast("Allow location to save where you parked.") }
    }

    private fun setParking(lat: Double, lng: Double, address: String? = null, photo: String? = null) {
        val old = state.value.vehicle.parking?.photo
        if (old != photo) dropPhoto(old)
        veh { it.copy(parking = app.waylink.core.Parking(r6(lat), r6(lng), System.currentTimeMillis(), address?.take(120), photo)) }
        toast("Parking saved.")
    }

    /** Saves the spot the rider confirmed on the parking sheet, with its street and an optional photo. */
    fun confirmParking(lat: Double, lng: Double, address: String?, photo: String?) = setParking(lat, lng, address, photo)

    fun clearParking() {
        dropPhoto(state.value.vehicle.parking?.photo)
        veh { it.copy(parking = null) }; toast("Parking cleared.")
    }

    /** Where the camera writes a parking photo; kept in the app's own files, out of the gallery and out of backups. */
    fun newParkingPhoto(): File = File(File(getApplication<Application>().filesDir, "parking").apply { mkdirs() }, "p-${System.currentTimeMillis()}.jpg")

    /** Deletes one of Waylink's own pictures; any other path is left alone. */
    private fun dropPhoto(path: String?) {
        val p = Vault.ownPhoto(path) ?: return
        runCatching { File(p).canonicalFile.takeIf { it.startsWith(getApplication<Application>().filesDir.canonicalFile) }?.delete() }
    }

    /** Drops a photo that was taken but not kept (retake, cancel). */
    fun discardParkingPhoto(path: String?) {
        if (path != state.value.vehicle.parking?.photo) dropPhoto(path)
    }

    /** The street for a spot, from the phone's geocoder ("12th Main, Indiranagar"), or null offline. */
    fun streetOf(lat: Double, lng: Double, done: (String?) -> Unit) {
        viewModelScope.launch(kotlinx.coroutines.Dispatchers.IO) {
            val line = runCatching {
                if (!android.location.Geocoder.isPresent()) return@runCatching null
                @Suppress("DEPRECATION")
                val a = android.location.Geocoder(getApplication(), java.util.Locale.ENGLISH).getFromLocation(lat, lng, 1)?.firstOrNull() ?: return@runCatching null
                listOfNotNull(a.thoroughfare ?: a.featureName, a.subLocality ?: a.locality).distinct().joinToString(", ").ifBlank { null }
            }.getOrNull()
            kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.Main) { done(line) }
        }
    }

    // ---------- Glovebox ----------
    private val gloveDir get() = File(getApplication<Application>().filesDir, "glove")
    fun docFile(slot: String) = File(gloveDir, slot.replace(Regex("[^A-Za-z0-9_-]"), "_"))

    /** Copies a picked photo or PDF into app storage. Up to 15 MB. */
    fun addDoc(slot: String, uri: android.net.Uri) {
        val ctx = getApplication<Application>()
        viewModelScope.launch {
            val res = withContext(Dispatchers.IO) {
                try {
                    val cr = ctx.contentResolver
                    val type = cr.getType(uri) ?: "application/octet-stream"
                    if (!type.startsWith("image/") && type != "application/pdf") return@withContext "Choose a photo or a PDF."
                    var name = "Document"
                    cr.query(uri, arrayOf(android.provider.OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c -> if (c.moveToFirst()) name = c.getString(0) ?: name }
                    gloveDir.mkdirs()
                    val tmp = File(gloveDir, ".incoming")
                    var total = 0L
                    cr.openInputStream(uri)?.use { input ->
                        tmp.outputStream().use { out ->
                            val buf = ByteArray(64 * 1024)
                            while (true) {
                                val n = input.read(buf); if (n < 0) break
                                total += n
                                if (total > 15L * 1024 * 1024) { out.close(); tmp.delete(); return@withContext "That file is over 15 MB. Try a smaller photo." }
                                out.write(buf, 0, n)
                            }
                        }
                    } ?: return@withContext "Couldn’t open the file."
                    val dest = docFile(slot)
                    dest.delete()
                    if (!tmp.renameTo(dest)) return@withContext "Couldn’t save the file."
                    commit { s ->
                        val old = s.glove.firstOrNull { it.slot == slot }
                        s.copy(glove = s.glove.filter { it.slot != slot } + app.waylink.core.GloveDoc(slot, name.take(80), type, System.currentTimeMillis(), old?.expiry))
                    }
                    null
                } catch (e: Exception) { "Couldn’t save the file." }
            }
            toast(res ?: "Saved in your papers.")
        }
    }

    fun setDocExpiry(slot: String, ts: Long?) = commit { s -> s.copy(glove = s.glove.map { if (it.slot == slot) it.copy(expiry = ts) else it }) }

    fun deleteDoc(slot: String) {
        docFile(slot).delete()
        commit { s -> s.copy(glove = s.glove.filter { it.slot != slot }) }
        toast("Removed from your papers.")
    }

    private fun wipeGlove() { try { gloveDir.deleteRecursively() } catch (e: Exception) { } }

    // ---------- Settings ----------
    /** Paper and Paper dark are for supporters: anyone else gets a toast and keeps their theme. */
    fun setTheme(key: String) {
        if (key in app.waylink.ui.theme.PREMIUM_THEMES && !_state.value.settings.supporter) { toast(PAPER_LOCKED); return }
        commit { it.copy(settings = it.settings.copy(theme = key)) }
    }
    /** Tab bar style: "pill" (default), "float" or "classic". */
    fun setTabBar(k: String) { sound.click(true); commit { it.copy(settings = it.settings.copy(classicTabBar = k == "classic", floatTabBar = k == "float")) } }
    fun setRideChart(i: Int) { sound.click(true); commit { it.copy(settings = it.settings.copy(rideChart = i.coerceIn(0, 2))) } }
    fun setProgress(k: String) { sound.click(true); commit { it.copy(settings = it.settings.copy(progress = if (k in listOf("gauge", "road", "tread", "dipstick")) k else "gauge")) } }
    fun setIconLook(k: String) { sound.click(true); commit { it.copy(settings = it.settings.copy(icons = if (k == "duo" || k == "fill") k else "line")) } }
    fun setAppIcon(k: String) { sound.click(true); commit { it.copy(settings = it.settings.copy(iconStyle = k)) }; AppIcon.apply(getApplication(), k, _state.value.settings.accent) }
    fun setFont(k: String) { sound.click(true); commit { it.copy(settings = it.settings.copy(font = k)) } }
    fun setBodyFont(k: String) { sound.click(true); commit { it.copy(settings = it.settings.copy(bodyFont = k)) } }
    /** UI-only sounds the screens ask for (tab swipes, open/close disclosure, slider). */
    fun uiClick(on: Boolean = true) = sound.click(on)
    fun uiSwipe(dir: Int) = sound.swipe(dir)
    override fun uiTick(p: Float) = sound.tick(p)
    /** Remembers that the auto-ride question was asked (web settings.autoAsked); true if this is the first time. */
    fun takeAutoAsk(): Boolean {
        if (_state.value.settings.autoAsked) return false
        commit { it.copy(settings = it.settings.copy(autoAsked = true)) }
        return true
    }
    fun playSplashSound() = sound.play(Sound.Fx.ENGINE_START)
    // The launcher icon changes only when picked in Settings > Icons: switching it can unpin a Home Screen shortcut.
    fun setAccent(key: String) = commit { it.copy(settings = it.settings.copy(accent = key)) }

    /** Riding and sound switches by their web key. */
    override fun toggleSetting(key: String) { buzz(6); commit { s ->
        val st = s.settings
        s.copy(settings = when (key) {
            "autoRide" -> st.copy(autoRide = !st.autoRide)
            "autoRecord" -> st.copy(autoRecord = !st.autoRecord)
            "wakeLock" -> st.copy(wakeLock = !st.wakeLock)
            "streetNames" -> st.copy(streetNames = !st.streetNames)
            "classicTabBar" -> st.copy(classicTabBar = !st.classicTabBar)
            "handlebarMedia" -> st.copy(handlebarMedia = !st.handlebarMedia)
            "autoReply" -> st.copy(autoReply = !st.autoReply)
            "fuelNudge" -> st.copy(fuelNudge = !st.fuelNudge)
            "crashDetect" -> st.copy(crashDetect = !st.crashDetect)
            "reminders" -> st.copy(reminders = !st.reminders)
            "sounds" -> st.copy(sounds = !st.sounds)
            "devFrames" -> st.copy(devFrames = !st.devFrames)
            "devUnlocked" -> st.copy(devUnlocked = !st.devUnlocked)
            "supporter" -> st.copy(supporter = !st.supporter)
            "adFree" -> st.copy(adFree = !st.adFree)
            "supporterPlus" -> st.copy(supporterPlus = !st.supporterPlus)
            "adRides" -> st.copy(adRides = !st.adRides)
            "adTop" -> st.copy(adTop = !st.adTop)
            "hideAds" -> st.copy(hideAds = !st.hideAds)
            "adLists" -> st.copy(adLists = !st.adLists)
            else -> st
        })
    }
        val st = _state.value.settings
        sound.enabled = st.sounds
        sound.click(when (key) { "autoRide" -> st.autoRide; "autoRecord" -> st.autoRecord; "wakeLock" -> st.wakeLock; "streetNames" -> st.streetNames; "classicTabBar" -> st.classicTabBar; "sounds" -> st.sounds; "devFrames" -> st.devFrames; else -> true })
    }

    fun setCountry(code: String) {
        val co = Catalog.country(code)
        commit { it.copy(profile = it.profile.copy(country = co.code)) }
        toast("Country set to ${co.name}.")
    }

    // ---------- Profile ----------
    /**
     * Profile photo (web av-photo): read the picked image, centre-crop it to a 320 px square JPEG in app storage and
     * point the profile at it. A new file name each time, so the picture refreshes; the old file is removed.
     */
    fun setPhoto(uri: android.net.Uri) {
        val ctx = getApplication<Application>()
        viewModelScope.launch(kotlinx.coroutines.Dispatchers.IO) {
            val out = runCatching {
                val bounds = android.graphics.BitmapFactory.Options().apply { inJustDecodeBounds = true }
                ctx.contentResolver.openInputStream(uri)?.use { android.graphics.BitmapFactory.decodeStream(it, null, bounds) }
                var sample = 1
                while (minOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= 320) sample *= 2
                val src = ctx.contentResolver.openInputStream(uri)?.use {
                    android.graphics.BitmapFactory.decodeStream(it, null, android.graphics.BitmapFactory.Options().apply { inSampleSize = sample })
                } ?: return@runCatching null
                val side = minOf(src.width, src.height)
                val sq = android.graphics.Bitmap.createBitmap(src, (src.width - side) / 2, (src.height - side) / 2, side, side)
                val small = android.graphics.Bitmap.createScaledBitmap(sq, 320, 320, true)
                val f = File(ctx.filesDir, "profile-${System.currentTimeMillis()}.jpg")
                f.outputStream().use { small.compress(android.graphics.Bitmap.CompressFormat.JPEG, 86, it) }
                f.absolutePath
            }.getOrNull()
            kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.Main) {
                if (out == null) { toast("Couldn’t open that picture"); return@withContext }
                val old = _state.value.profile.photo
                commit { it.copy(profile = it.profile.copy(photo = out)) }
                if (old != out) dropPhoto(old)
            }
        }
    }

    /**
     * A bike photo for the vehicle sheet (web veh-photo): turned upright, scaled to 960 px on its long side and kept
     * as the original, then cut out into a sticker on the phone. [done] gets the original, and the sticker or null
     * when the bike couldn't be cut out (the photo is then used as it is). Both are kept until saved.
     */
    fun importVehiclePhoto(uri: android.net.Uri, done: (src: String?, sticker: String?) -> Unit) {
        val ctx = getApplication<Application>()
        viewModelScope.launch(kotlinx.coroutines.Dispatchers.IO) {
            val small = runCatching { decodeUpright(uri, 960) }.getOrNull()
            val src = small?.let { b ->
                runCatching {
                    val f = File(ctx.filesDir, "bike-${System.currentTimeMillis()}.jpg")
                    f.outputStream().use { b.compress(android.graphics.Bitmap.CompressFormat.JPEG, 88, it) }
                    f.absolutePath
                }.getOrNull()
            }
            if (small == null || src == null) {
                kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.Main) { toast("Couldn’t open that picture"); done(null, null) }
                return@launch
            }
            val sticker = cutOut(small)
            kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.Main) {
                if (sticker == null) toast("Couldn’t find the bike in this photo, so it’s shown as it is.")
                done(src, sticker)
            }
        }
    }

    /** Makes a sticker from a kept original, or from a photo picked before stickers. Quiet: no toast if it fails. */
    fun makeVehicleSticker(src: String, quiet: Boolean = false, done: (String?) -> Unit) {
        viewModelScope.launch(kotlinx.coroutines.Dispatchers.IO) {
            val b = runCatching { android.graphics.BitmapFactory.decodeFile(src) }.getOrNull()
            val sticker = b?.let { cutOut(it) }
            kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.Main) {
                if (sticker == null && !quiet) toast("Couldn’t find the bike in this photo, so it’s shown as it is.")
                done(sticker)
            }
        }
    }

    private suspend fun cutOut(b: android.graphics.Bitmap): String? {
        val ctx = getApplication<Application>()
        val st = StickerMaker.make(ctx, b) ?: return null
        return runCatching { StickerMaker.save(ctx, st) }.getOrNull()
    }

    /** Decodes a picked picture the right way up (camera photos store their turn separately), at most [max] px long. */
    private fun decodeUpright(uri: android.net.Uri, max: Int): android.graphics.Bitmap? {
        val ctx = getApplication<Application>()
        val src = if (android.os.Build.VERSION.SDK_INT >= 28) {
            android.graphics.ImageDecoder.decodeBitmap(android.graphics.ImageDecoder.createSource(ctx.contentResolver, uri)) { d, info, _ ->
                d.allocator = android.graphics.ImageDecoder.ALLOCATOR_SOFTWARE
                val k = minOf(1f, max.toFloat() / maxOf(info.size.width, info.size.height))
                if (k < 1f) d.setTargetSize(maxOf(1, (info.size.width * k).toInt()), maxOf(1, (info.size.height * k).toInt()))
            }
        } else {
            val bounds = android.graphics.BitmapFactory.Options().apply { inJustDecodeBounds = true }
            ctx.contentResolver.openInputStream(uri)?.use { android.graphics.BitmapFactory.decodeStream(it, null, bounds) }
            var sample = 1
            while (maxOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= max) sample *= 2
            ctx.contentResolver.openInputStream(uri)?.use {
                android.graphics.BitmapFactory.decodeStream(it, null, android.graphics.BitmapFactory.Options().apply { inSampleSize = sample })
            }
        } ?: return null
        val k = minOf(1f, max.toFloat() / maxOf(src.width, src.height))
        return if (k < 1f) android.graphics.Bitmap.createScaledBitmap(src, (src.width * k).toInt(), (src.height * k).toInt(), true) else src
    }

    fun setAvatar(key: String) { if (Regex("^a([1-9]|1[01])$").matches(key)) commit { it.copy(profile = it.profile.copy(avatar = key, photo = null)) } }

    fun saveProfileAbout(name: String, phone: String, email: String, city: String) {
        val oldCity = _state.value.profile.city
        commit { it.copy(profile = it.profile.copy(name = name.trim().take(30), phone = phone.trim().take(20), email = email.trim().take(60), city = city.trim().take(24))) }
        if (city.trim() != oldCity) {
            commit { it.copy(profile = it.profile.copy(weatherAt = null)) } // a new city wins over an old location fix
            refreshWeather()
        }
    }

    // ---------- "Use my location" (web wx-locate, fuel-locate) ----------
    /** One location fix, then the place it's in (town and state), or null with a reason. Location must be allowed. */
    @android.annotation.SuppressLint("MissingPermission")
    private fun locateOnce(done: (lat: Double, lon: Double, place: String, state: String) -> Unit, fail: (String) -> Unit, lookup: Boolean = true) {
        if (!hasLocation()) { fail("Location is off. Allow it, or add your city in Profile."); return }
        _live.update { it.copy(locating = true) }
        val finish: (android.location.Location?) -> Unit = { loc ->
            if (loc == null) { _live.update { it.copy(locating = false) }; fail("Couldn’t get a fix. Try again outdoors, or add your city in Profile.") }
            else viewModelScope.launch {
                val (place, state) = if (lookup) withContext(Dispatchers.IO) { placeOf(loc.latitude, loc.longitude) } else "" to ""
                _live.update { it.copy(locating = false) }
                done(loc.latitude, loc.longitude, place, state)
            }
        }
        try {
            val provider = listOf(android.location.LocationManager.NETWORK_PROVIDER, android.location.LocationManager.GPS_PROVIDER).firstOrNull { locations.isProviderEnabled(it) }
            if (provider == null) { _live.update { it.copy(locating = false) }; fail("Location is off. Switch it on, or add your city in Profile."); return }
            val recent = locations.getLastKnownLocation(provider)?.takeIf { System.currentTimeMillis() - it.time < 10 * 60_000 }
            if (recent != null) { finish(recent); return }
            var settled = false
            val once: (android.location.Location?) -> Unit = { l -> if (!settled) { settled = true; finish(l) } }
            viewModelScope.launch { delay(12_000); once(null) }
            androidx.core.location.LocationManagerCompat.getCurrentLocation(
                locations, provider, null as android.os.CancellationSignal?, androidx.core.content.ContextCompat.getMainExecutor(getApplication()),
                androidx.core.util.Consumer<android.location.Location?> { once(it ?: lastAny()) })
        } catch (e: Exception) { _live.update { it.copy(locating = false) }; fail("Couldn’t get your location.") }
    }

    /** The newest fix any provider still holds, up to two hours old: indoors a fresh one may never come. */
    @android.annotation.SuppressLint("MissingPermission")
    private fun lastAny(): android.location.Location? = runCatching {
        locations.getProviders(true).mapNotNull { p -> runCatching { locations.getLastKnownLocation(p) }.getOrNull() }
            .filter { System.currentTimeMillis() - it.time < 2 * 3_600_000 }.maxByOrNull { it.time }
    }.getOrNull()

    /** Town and state for a fix: the phone's own geocoder, else OpenStreetMap as on the web (coordinates rounded to ~100 m). */
    private fun placeOf(lat: Double, lon: Double): Pair<String, String> {
        try {
            if (android.location.Geocoder.isPresent()) {
                @Suppress("DEPRECATION")
                val a = android.location.Geocoder(getApplication(), java.util.Locale.ENGLISH).getFromLocation(lat, lon, 1)?.firstOrNull()
                if (a != null) return (a.locality ?: a.subAdminArea ?: a.adminArea ?: "") to (a.adminArea ?: "")
            }
        } catch (e: Exception) { }
        return try {
            val c = java.net.URL("https://nominatim.openstreetmap.org/reverse?format=jsonv2&zoom=10&accept-language=en&lat=${"%.3f".format(java.util.Locale.US, lat)}&lon=${"%.3f".format(java.util.Locale.US, lon)}")
                .openConnection() as java.net.HttpURLConnection
            c.connectTimeout = 8000; c.readTimeout = 8000; c.setRequestProperty("User-Agent", "Waylink-Android"); c.setRequestProperty("Accept", "application/json")
            val a = org.json.JSONObject(c.inputStream.bufferedReader().use { it.readText() }).optJSONObject("address") ?: return "" to ""
            val place = listOf("city", "town", "village", "state_district", "county").firstNotNullOfOrNull { k -> a.optString(k).ifBlank { null } } ?: ""
            place to a.optString("state")
        } catch (e: Exception) { "" to "" }
    }

    /** Weather where the phone is: kept until the profile city changes. */
    fun weatherHere() = locateOnce({ lat, lon, place, _ ->
        commit { it.copy(profile = it.profile.copy(weatherAt = app.waylink.core.WeatherAt(Math.round(lat * 1000) / 1000.0, Math.round(lon * 1000) / 1000.0, place))) }
        refreshWeather()
    }, ::toast)

    /** The state petrol rate where the phone is (India), used for every bike. */
    fun fuelHere() = locateOnce({ _, _, place, state ->
        val hit = app.waylink.core.FuelPrices.lookup(state, place)
        if (hit == null) { toast("Couldn’t match your area to a state rate. Enter your pump price."); return@locateOnce }
        commit { s -> s.copy(profile = s.profile.copy(fuelArea = app.waylink.core.FuelArea(hit.state, place.ifBlank { hit.state }, System.currentTimeMillis()))) }
        val p = hit.price
        if (p != null) { commit { s -> s.copy(vehicles = s.vehicles.map { it.copy(fuelPrice = p) }) }; toast("Petrol in ${hit.state}: ${_state.value.country.cur}${fmt().num(p, 2)} a litre.", log = "Petrol price found") }
        else toast("No rate for ${hit.state} yet. Enter your pump price.", log = "No petrol price here")
    }, ::toast)

    fun saveLicence(no: String, expiry: Long?) =
        commit { it.copy(profile = it.profile.copy(licenceNo = no.trim().uppercase().take(20), licenceExpiry = expiry)) }

    fun saveMedical(blood: String, medical: String, iceName: String, icePhone: String) = commit {
        it.copy(profile = it.profile.copy(
            blood = blood.takeIf { b -> b in Catalog.BLOOD_GROUPS } ?: "", medical = medical.trim().take(240),
            iceName = iceName.trim().take(30), icePhone = icePhone.trim().take(20),
        ))
    }

    // ---------- Vehicles ----------
    /** Adds a vehicle ([id] null) or edits one. Returns an error to show, or null. */
    /** The current bike's Bluetooth display on or off, from Settings › Riding. */
    fun setDisplay(on: Boolean) {
        val id = _state.value.vehicle.id
        commit { s -> s.updateVehicle(id) { it.copy(display = on) } }
    }

    fun saveVehicle(id: String?, model: String, nickname: String, plate: String, odo: Double?, colour: String, photo: String? = id?.let { x -> _state.value.vehicles.firstOrNull { it.id == x }?.photo }, display: Boolean = true,
                    photoSrc: String? = id?.let { x -> _state.value.vehicles.firstOrNull { it.id == x } }?.takeIf { it.photo == photo }?.photoSrc): String? {
        if (odo == null || odo < 0 || odo >= 10_000_000) return "Add the odometer reading." // web: any reading ≥ 0; the cap only stops typos
        val m = Catalog.model(model).id
        val col = Catalog.COLOURS.firstOrNull { it.first == colour }?.first ?: Catalog.COLOURS[0].first
        val nick = nickname.trim().take(20)
        val pl = plate.trim().uppercase().take(13)
        if (id == null) {
            val src = photoSrc?.takeIf { photo != null && it != photo }
            val v = newVehicle(model = m, nickname = nick, plate = pl, odo = odo, colour = col).copy(photo = photo, photoSrc = src, display = display)
            commit { it.copy(vehicles = it.vehicles + v, active = v.id) }
            toast("Added to your garage.")
        } else {
            val was = _state.value.vehicles.firstOrNull { it.id == id }
            val src = photoSrc?.takeIf { photo != null && it != photo }
            commit { s -> s.updateVehicle(id) { it.copy(model = m, nickname = nick, plate = pl, odo = Math.round(odo * 10) / 10.0, colour = col, photo = photo, photoSrc = src, display = display) } }
            // The photo, sticker or original this bike no longer uses goes.
            listOfNotNull(was?.photo, was?.photoSrc).filter { it != photo && it != src }.forEach(::dropPhoto)
            toast("Saved.")
        }
        return null
    }

    fun deleteVehicle(id: String) {
        val s = _state.value
        if (s.vehicles.size < 2 || s.vehicles.none { it.id == id }) return
        commit { st -> val rest = st.vehicles.filter { it.id != id }; st.copy(vehicles = rest, active = if (st.active == id) rest.first().id else st.active, glove = st.glove.filter { !it.slot.startsWith("$id:") }) }
        // Its pictures and papers go with it.
        s.vehicles.first { it.id == id }.let { v -> listOf(v.photo, v.photoSrc, v.parking?.photo).forEach(::dropPhoto) }
        s.glove.filter { it.slot.startsWith("$id:") }.forEach { docFile(it.slot).delete() }
        toast("Removed from your garage.")
    }

    // ---------- Backup ----------
    // ---------- Linked computers (Waylink for desktop, relay/PROTOCOL.md) ----------

    private val computerStore = Computers(app)
    private val client = LinkClient()
    private val _computers = MutableStateFlow<List<Computer>>(emptyList())
    /** The computers linked to this phone. The phone stays the one source of truth. */
    val computers: StateFlow<List<Computer>> = _computers.asStateFlow()
    private val syncLock = kotlinx.coroutines.sync.Mutex()
    private var pushJob: Job? = null
    private var pollJob: Job? = null
    private val _linking = MutableStateFlow(false)
    val linking: StateFlow<Boolean> = _linking.asStateFlow()

    private val deviceName: String by lazy {
        runCatching { android.provider.Settings.Global.getString(app.contentResolver, "device_name") }.getOrNull()?.takeIf { it.isNotBlank() }
            ?: listOf(android.os.Build.MANUFACTURER.replaceFirstChar { it.uppercase() }, android.os.Build.MODEL).distinct().joinToString(" ").trim()
    }

    init {
        viewModelScope.launch(Dispatchers.IO) { _computers.value = computerStore.load(); syncComputers() }
    }

    private fun saveComputers(f: (List<Computer>) -> List<Computer>) {
        _computers.update(f)
        computerStore.save(_computers.value)
    }

    private var scanned: LinkCrypto.Qr? = null

    /** Reads a QR code. True when it is Waylink's; nothing is sent until the rider says yes ([linkComputer]). */
    fun scanLink(text: String): Boolean {
        scanned = LinkCrypto.parseQr(text.trim())
        if (scanned == null) toast("That isn’t a Waylink code. Open Waylink on your computer to show one.")
        return scanned != null
    }

    /** Answers the scanned code from the computer's screen, once the rider has agreed. */
    fun linkComputer() {
        if (_linking.value) return
        val qr = scanned ?: return
        scanned = null
        _linking.value = true
        viewModelScope.launch(Dispatchers.IO) {
            try {
                val c = client.pair(qr, deviceName)
                client.push(c, LinkSync.vault(realState ?: _state.value, 0, deviceName))
                syncLock.withLock { saveComputers { it.filter { x -> x.linkId != c.linkId } + c.copy(syncedAt = System.currentTimeMillis()) } }
                buzz(12, 60, 12); toast("Linked. Your garage shows on the computer in a moment.")
            } catch (e: LinkClient.Expired) {
                toast("That code has expired or was used. Show a new one on the computer.")
            } catch (e: Exception) {
                toast("Couldn’t link. Check your internet and try again.")
            } finally { _linking.value = false }
        }
    }

    /** Unlinks one computer: it forgets the phone the next time it checks. */
    fun unlinkComputer(linkId: String) {
        val c = _computers.value.firstOrNull { it.linkId == linkId } ?: return
        viewModelScope.launch(Dispatchers.IO) {
            syncLock.withLock { saveComputers { it.filter { x -> x.linkId != linkId } } }
            runCatching { client.unlink(c) }
        }
        toast("Computer unlinked.")
    }

    /** Uploads a few seconds after the last change, once per linked computer. */
    private fun schedulePush() {
        if (_computers.value.isEmpty() || realState != null) return
        pushJob?.cancel()
        pushJob = viewModelScope.launch(Dispatchers.IO) { delay(3000); syncLock.withLock { pushAll() } }
    }

    private fun pushAll() {
        val s = _state.value
        for (c in _computers.value) {
            try {
                client.push(c, LinkSync.vault(s, c.ackSeq, deviceName))
                saveComputers { l -> l.map { if (it.linkId == c.linkId) it.copy(syncedAt = System.currentTimeMillis()) else it } }
            } catch (e: LinkClient.Gone) { dropGone(c) } catch (e: Exception) { /* offline: the next change or check tries again */ }
        }
    }

    private fun dropGone(c: Computer) {
        saveComputers { l -> l.filter { it.linkId != c.linkId } }
        toast("A computer was unlinked from Waylink for desktop.")
    }

    /** Pulls the changes made on each computer, applies them in order, saves, and uploads the result. */
    fun syncComputers() {
        if (_computers.value.isEmpty() || realState != null) return
        viewModelScope.launch(Dispatchers.IO) {
            if (!syncLock.tryLock()) return@launch
            try {
                var any = false
                for (c in _computers.value) {
                    try {
                        val (ops, last) = client.pull(c)
                        if (last <= c.ackSeq) continue
                        if (ops.isNotEmpty()) {
                            withContext(Dispatchers.Main) { commit { s -> ops.fold(s) { acc, op -> LinkSync.apply(acc, op) } } }
                            any = true
                        }
                        saveComputers { l -> l.map { if (it.linkId == c.linkId) it.copy(ackSeq = last) else it } }
                        val now = _computers.value.firstOrNull { it.linkId == c.linkId } ?: continue
                        client.push(now, LinkSync.vault(_state.value, last, deviceName))
                        client.ack(now, last)
                    } catch (e: LinkClient.Gone) { dropGone(c) } catch (e: Exception) { }
                }
                // The other computers see the change too.
                if (any) { pushJob?.cancel(); pushAll() }
            } finally { syncLock.unlock() }
        }
    }

    /** While the app is on screen: check now, then every 2 minutes. */
    fun onForeground(visible: Boolean) {
        pollJob?.cancel()
        if (visible) pollJob = viewModelScope.launch { while (true) { syncComputers(); delay(120_000) } }
    }

    fun backupText(): String = Vault.export(_state.value)

    /** Replaces everything with a backup. Returns false (and says why) when it isn't one. */
    fun restore(text: String): Boolean = try {
        val s = Vault.import(text)
        simOff()
        commit { cur -> s.copy(glove = cur.glove) }
        toast("Restored ${app.waylink.core.plural(s.vehicles.size, "bike", "bikes")} from your backup.")
        refreshWeather()
        true
    } catch (e: Vault.NotABackup) { toast(e.message ?: "That isn’t a backup."); false }

    /** Wipes everything on this phone and returns to onboarding. */
    fun eraseAll() {
        wipeTraces()
        commit { s -> freshState().copy(settings = s.settings) }
        toast("Erased. Waylink starts fresh.")
    }

    /** Like a fresh install: data and every setting go. */
    fun resetAll() {
        wipeTraces()
        commit { freshState() }
    }

    /** What the rider's data left outside the saved state: a ride under way, linked computers, pictures, papers, recent places and searches, logs. */
    private fun wipeTraces() {
        if (realState != null) setScenario(null) // a developer preview must not shield the real data
        simOff()
        stopRecording(false); endNav()
        _computers.value.map { it.linkId }.forEach(::unlinkComputer)
        wipeGlove()
        val ctx = getApplication<Application>()
        runCatching { ctx.filesDir.listFiles()?.filter { Vault.ownPhoto(it.name) != null }?.forEach { it.delete() } }
        runCatching { File(ctx.filesDir, "parking").deleteRecursively() }
        clearShared(ctx)
        for (p in listOf(RideKeeper.PREFS, "search", Reminders.PREFS)) ctx.getSharedPreferences(p, android.content.Context.MODE_PRIVATE).edit().clear().commit()
        runCatching { androidx.core.app.NotificationManagerCompat.from(ctx).cancelAll() }
        NavFeed.log.value = emptyList()
        DiagLog.discard()
        _way.value = WayUi()
        _live.update { it.copy(linkLog = emptyList(), frames = emptyList(), toast = null) }
    }

    /** Ride cards and logs made for sharing are copies: they go the next time the app starts. */
    private fun clearShared(ctx: Application) { runCatching { File(ctx.cacheDir, "share").deleteRecursively() } }


    // ---------- Weather ----------
    fun refreshWeather() {
        val city = _state.value.profile.city
        val at = _state.value.profile.weatherAt
        if (city.isBlank() && at == null) { _live.update { it.copy(weather = Weather.State.Need) }; return }
        _live.update { it.copy(weather = Weather.State.Loading((it.weather as? Weather.State.Ready)?.data)) }
        viewModelScope.launch {
            val r = withContext(Dispatchers.IO) { if (at != null) Weather.fetchAt(at.lat, at.lon, at.place) else Weather.fetch(city) }
            _live.update { it.copy(weather = r) }
        }
    }
}
