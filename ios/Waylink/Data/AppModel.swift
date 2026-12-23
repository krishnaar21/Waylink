import CoreLocation
import Foundation
import SwiftUI
import UIKit
import UserNotifications
import WaylinkCore

struct Call: Equatable { var name: String; var ringing: Bool; var since: Int }

struct Nav: Equatable {
    var mode: String, idx: Int, maneuver: String, stepMeters: Double, totalMeters: Double
    var street: String, say: String, exit: Int, eta: Int
}

struct TurnTest: Equatable { var maneuver = "TURN_RIGHT"; var m = 250; var exit = 2; var street = "" }

/// A ride in progress: [pts] are [lat, lng, epoch ms].
struct Rec: Equatable { var start: Int; var km = 0.0; var top = 0; var pts: [[Double]] = []; var auto = false }

struct Toast: Equatable {
    let text: String
    /// An optional button on the toast, such as Open for a saved log (Krishna, 12-21).
    var action: (label: String, run: () -> Void)? = nil
    let id = UUID()
    static func == (a: Toast, b: Toast) -> Bool { a.id == b.id }
}

struct Live: Equatable {
    var link = LinkState.idle
    var simulated = false
    var speed = 0
    var engine: Int? = nil
    var battery: Int? = nil
    var weather = Weather.State.idle
    /// "Use my location" is looking (fuel rate or weather).
    var locating = false
    var toast: Toast? = nil
    /// A ride being recorded, or nil.
    var rec: Rec? = nil
    var gpsErr = false
    /// Turn-by-turn in progress (rehearsal or one test turn), or nil.
    var nav: Nav? = nil
    /// Stopped (a red light, a chai break): the turn stays up, arrival and reroutes wait until you move.
    var navPaused = false
    var navSpeed = 1
    /// The turn picked on "Test one turn".
    var turn = TurnTest()
    /// A call shown on the bike (ringing or active), or nil.
    var call: Call? = nil
    var rideMode = false
    /// The splash is up (at launch, or from Developer); the number restarts its animation.
    var splash = 1
    var loading: String? = nil
    /// Developer: onboarding shown over the app as a preview.
    var onbTest = false
    /// Developer preview states: nil (my data), "empty" or "edge". Nothing is saved while previewing.
    var scenario: String? = nil
    /// Each step of the Bluetooth link, newest last (time, text).
    var linkLog: [LinkLine] = []
    /// Recent frames sent to the cluster, as hex, for "Show Bluetooth messages".
    var frames: [String] = []
    var lastFrame: LastFrame? = nil
    var frameCount = 0
    var found: [FoundBike] = []
    var linkName: String? = nil
    /// A sheet to open as soon as the main screens are up (e.g. "pair" after onboarding).
    var ask: String? = nil
    /// A Settings section to scroll to and flash (web goto-riding), or nil.
    var focus: String? = nil
    /// Crash detection fired at this time: the SOS countdown is up. [crashTest] when it's only a try-out.
    var crash: Int? = nil
    var crashTest = false
}

struct LinkLine: Equatable, Hashable { let ts: Int; let text: String }
struct LastFrame: Equatable { let name: String; let bytes: [UInt8] }

let PAPER_LOCKED = "Paper themes are made for supporters, as a token of thanks."

/// Holds the app's state and saves it to a JSON file on this phone (the same shape as the web and Android apps),
/// with a short delay so quick taps write once. The same actions as the Android AppViewModel.
@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var s: AppState
    @Published var live = Live() {
        didSet {
            if live.nav != oldValue.nav || live.navPaused != oldValue.navPaused || live.link != oldValue.link { syncLiveTurn() }
        }
    }
    @Published private(set) var computers: [Computer] = []
    @Published private(set) var linking = false

    let sound = Sound()
    lazy var billing = Billing(
        onSupporter: { [weak self] ad, early in
            guard let self else { return }
            let st = self.s.settings
            if !st.supporter || (ad && !st.adFree) || (early && !st.supporterPlus) {
                self.commit { var x = $0; x.settings.supporter = true; x.settings.adFree = st.adFree || ad; x.settings.supporterPlus = st.supporterPlus || early; return x }
            }
        },
        onMessage: { [weak self] m in self?.toast(m) },
        onThanks: { [weak self] id in self?.live.ask = "thanks:\(id)" })

    private var saveTask: Task<Void, Never>?
    /// The rider's real data, put aside while a developer preview state is shown (web realState).
    private var realState: AppState?
    private let file: URL = {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d.appendingPathComponent("waylink-state.json")
    }()

    private lazy var link = BikeLink(
        onState: { [weak self] st, _ in self?.onLinkState(st) },
        onLog: { [weak self] t in self?.logLink(t) },
        onFound: { [weak self] f in self?.live.found = f },
        onButton: { [weak self] k in self?.press(k) })

    private lazy var crashWatcher = CrashWatch { [weak self] in self?.crashDetected(test: false) }

    init(preview: AppState? = nil) {
        if let preview { s = preview } else if let d = try? Data(contentsOf: file) { s = Vault.decode(d) } else { s = freshState() }
        sound.enabled = s.settings.sounds
        computers = ComputerStore.load()
        if preview != nil { realState = s; return }
        Share.clear()
        billing.start()
        calls.onChange = { [weak self] ch in self?.phoneCall(ch) }
        Location.shared.onFix = { [weak self] l in
            self?.fixAt = Date()
            self?.onFix(l.coordinate.latitude, l.coordinate.longitude, l.speed >= 0 ? l.speed : nil, l.horizontalAccuracy, Int(l.timestamp.timeIntervalSince1970 * 1000))
            self?.appleFix(l)
            self?.lockedFix(l)
        }
        // The phone's battery from the start and as it changes, bike linked or not (Ride mode read "—" until a link).
        PhoneStatus.start()
        live.battery = PhoneStatus.read().battery
        NotificationCenter.default.addObserver(forName: UIDevice.batteryLevelDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if let b = PhoneStatus.read().battery { self?.live.battery = b } }
        }
        watchLock()
        refreshWeather()
        sound.play(.engineStart)
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in if let s = self?.s { Reminders.check(s) } }
        // A bike paired before links again by itself when the app opens, as the web app's restore().
        // A ride (recording or route) keeps the bike linked; otherwise a search lasts 10 s (BikeLink.SEARCH_S).
        link.keepAlive = { [weak self] in self.map { $0.live.rec != nil || $0.live.nav != nil } ?? false }
        if let id = s.vehicle.bike.id {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
                guard let self, self.live.link == .idle, !self.link.undetermined else { return }
                self.link.whenReady { self.link.connect(id, name: self.s.vehicle.bike.name) }
            }
        }
        syncComputers()
        // A ride or route cut short by closing the app: the Shell asks whether to carry on (sheet "ride-resume").
        // Swiped away mid-ride: keep it and leave a notification (iOS can't warn or stop the swipe).
        NotificationCenter.default.addObserver(forName: UIApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { RideKeeper.closing(self?.live.rec, route: self?.apple != nil) }
        }
    }

    func commit(_ f: (AppState) -> AppState) {
        s = f(s)
        crashCheck()
        if realState != nil { return } // previewing: nothing is saved
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 150_000_000)
            guard let self, !Task.isCancelled else { return }
            let data = Vault.encode(self.s)
            let url = self.file
            await Task.detached { try? data.write(to: url, options: .atomic) }.value
            self.schedulePush()
        }
    }

    /// [log] is what the troubleshooting log gets when the message holds a name, a place or the rider's own words.
    func toast(_ text: String, log: String? = nil, action: (label: String, run: () -> Void)? = nil) {
        live.toast = Toast(text: text, action: action); DiagLog.shared.note("Shown: \(log ?? text)")
    }

    /// Starts a troubleshooting log; after 20 minutes it stops by itself, saves the file and says where it is.
    func startDiagLog() {
        DiagLog.shared.start { [weak self] url in
            self?.toast("Log saved after 20 minutes in Files › Waylink › Logs.", action: ("Open", { DiagLog.openFolder(url) }))
        }
    }
    func clearToast() { live.toast = nil }
    private func buzz(_ ms: Int...) { Haptics.buzz(ms) }
    func fmt() -> Fmt { Fmt(s.country.locale) }

    // ---------- Developer ----------
    func showSplash() { live.splash += 1; sound.play(.engineStart) }
    func hideSplash() { live.splash = 0 }
    func showLoading(_ text: String = "Loading your garage") { live.loading = text }
    func hideLoading() { live.loading = nil }
    func showOnboarding(_ on: Bool) { sound.click(on); live.onbTest = on }
    func setScenario(_ k: String?) {
        let kind = (k == "empty" || k == "edge" || k == "demo") ? k : nil
        sound.click(true)
        if let kind {
            let real = realState ?? s
            realState = real
            s = scenarioState(kind, real)
        } else if let r = realState { s = r; realState = nil }
        live.scenario = kind
    }
    func logLink(_ text: String) {
        live.linkLog = Array((live.linkLog + [LinkLine(ts: nowMs(), text: text)]).suffix(200))
        DiagLog.shared.note("Link: \(text)")
    }

    // ---------- Onboarding ----------
    func onboardSample() {
        commit { _ in Sample.seed(freshState()) }
        toast("Sample data loaded. Erase it any time in Settings.")
        refreshWeather()
    }

    func saveBike(model: String, plate: String, odo: Double, country: String) {
        commit { s in
            let v = newVehicle(model: model, plate: plate.trimmed.uppercased().take(13), odo: odo.clamped(0, 9_999_999.9))
            var x = s; x.vehicles = [v]; x.active = v.id; x.profile.country = Catalog.country(country).code; return x
        }
    }

    func saveAboutYou(avatar: String, name: String, city: String, blood: String, iceName: String, icePhone: String) {
        commit { s in
            var x = s
            x.profile.avatar = avatar; x.profile.name = name.trimmed.take(30); x.profile.city = city.trimmed.take(24); x.profile.blood = blood
            x.profile.iceName = iceName.trimmed.take(30); x.profile.icePhone = icePhone.trimmed.take(20)
            return x
        }
        refreshWeather()
    }

    func finishOnboarding(simulated: Bool, pair: Bool = false) {
        commit { var x = $0; x.onboarded = true; return x }
        if simulated { simOn() }
        if pair { live.ask = "pick" }
    }

    func clearAsk() { live.ask = nil }
    func askFor(_ key: String) { live.ask = key }
    /// The ride mode hint "Auto-open · Settings › Riding": leave ride mode and show that section.
    func gotoRiding() { live.rideMode = false; live.focus = "riding" }
    func clearFocus() { live.focus = nil }

    // ---------- Garage ----------
    func switchVehicle(_ id: String) {
        buzz(10)
        if s.active == id || !s.vehicles.contains(where: { $0.id == id }) { return }
        commit { var x = $0; x.active = id; return x }
        toast("Now riding \(vehicleTitle(s)).", log: "Now riding another bike")
    }

    // ---------- Logbook ----------
    private func veh(_ f: (Vehicle) -> Vehicle) { commit { $0.updateVehicle(nil, f) } }
    private func item(_ id: String) -> ServiceItem? { s.vehicle.service.first { $0.id == id } }

    /// Marks a job done now, or back-dated to [at] (and [km], when known).
    func serviceDone(_ id: String, at: Int? = nil, km: Double? = nil) {
        buzz(12)
        guard let it0 = item(id) else { return }
        let now = nowMs()
        veh { v in
            var v = v
            v.service = v.service.map { x in
                guard x.id == id else { return x }
                var d = x.markDone(v.odo, now: now)
                d.lastDate = at ?? d.lastDate
                d.lastKm = max(km ?? d.lastKm, 0)
                return d
            }
            return v
        }
        if at == nil { toast("\(it0.name) · done at \(fmt().num(s.vehicle.odo)) km", log: "Service marked done") }
    }

    /// "Yesterday" and "Last week": back-dates the job and guesses the odometer from recent riding.
    func serviceEarlier(_ id: String, days: Int) {
        let v = s.vehicle
        let at = nowMs() - days * DAY_MS
        serviceDone(id, at: at, km: max((v.odo - kmPerDay(v) * Double(days)).rounded(), 0))
        if let it = item(id) { toast("\(it.name) · logged \(days == 1 ? "yesterday" : "last week")", log: "Service marked done") }
    }

    /// Adds a reminder (nil id) or saves an edited one. Returns an error to show, or nil.
    @discardableResult
    func saveService(_ id: String?, name: String, everyKm: Double, everyMonths: Double, targetKm: Double?, lastKm: Double, lastDate: Int,
                     icon: String? = nil, firstKm: Double? = nil, firstDate: Int? = nil) -> String? {
        let old = id.flatMap(item)
        let milestone = old?.milestone == true
        let every = Int((max(everyMonths, 0) * 30.4).rounded())
        if !milestone && everyKm <= 0 && every <= 0 { return "Set a distance or a time." }
        let base = old ?? ServiceItem(kind: "custom", name: "", icon: "wrench")
        var it = base
        it.name = name.trimmed.take(40).ifEmpty("Reminder")
        it.everyKm = milestone ? base.everyKm : max(everyKm, 0)
        it.everyDays = milestone ? base.everyDays : every
        it.targetKm = milestone ? max(targetKm ?? 0, 0) : base.targetKm
        it.lastKm = max(lastKm, 0); it.lastDate = lastDate
        it.icon = icon.flatMap { SERVICE_ICONS.contains($0) ? $0 : nil } ?? base.icon
        // A first service only makes sense ahead of where the bike is now.
        it.firstKm = milestone ? nil : firstKm.flatMap { $0 > max(lastKm, 0) && $0 < 10_000_000 ? $0 : nil }
        it.firstDate = milestone ? nil : firstDate.flatMap { $0 > lastDate ? $0 : nil }
        let fin = it
        veh { v in var v = v; v.service = old == nil ? v.service + [fin] : v.service.map { $0.id == fin.id ? fin : $0 }; return v }
        toast(old == nil ? "Reminder added." : "Saved.")
        return nil
    }

    func deleteService(_ id: String) { veh { var v = $0; v.service.removeAll { $0.id == id }; return v }; toast("Reminder removed.") }

    func saveRecord(_ id: String?, title: String, date: Int, odo: Double, workshop: String, cost: Double, notes: String) {
        let r = ServiceRecord(id: id ?? uid(), date: date, odo: max(odo, 0), title: title.trimmed.take(60), workshop: workshop.trimmed.take(40),
                              cost: max(cost, 0), notes: notes.trimmed.take(500))
        veh { v in var v = v; v.records = v.records.contains { $0.id == r.id } ? v.records.map { $0.id == r.id ? r : $0 } : v.records + [r]; return v }
    }

    func deleteRecord(_ id: String) { veh { var v = $0; v.records.removeAll { $0.id == id }; return v } }

    func addCheck(_ text: String) { let t = text.trimmed.take(80); if !t.isEmpty { veh { var v = $0; v.checklist.append(ChecklistItem(text: t)); return v } } }
    func toggleCheck(_ id: String) { veh { var v = $0; v.checklist = v.checklist.map { var c = $0; if c.id == id { c.done.toggle() }; return c }; return v } }
    func deleteCheck(_ id: String) { veh { var v = $0; v.checklist.removeAll { $0.id == id }; return v } }

    func setOdometer(_ km: Double) { if km >= 0 && km < 10_000_000 { veh { var v = $0; v.odo = (km * 10).rounded() / 10; return v } } }

    func resetTrip(_ which: String) {
        let t = TripMeter(km: 0, since: nowMs())
        veh { var v = $0; if which == "A" { v.tripA = t } else { v.tripB = t }; return v }
        toast("Trip \(which) reset.")
    }

    // ---------- Fuel ----------
    /// Logs or edits a fill-up. Returns an error to show, or nil.
    @discardableResult
    func saveFuel(_ id: String?, odo: Double?, litres: Double?, cost costIn: Double?, full: Bool, ts: Int, price: Double) -> String? {
        guard let odo, odo > 0, let litres, litres > 0 else { return "Odometer and litres, please." }
        let cost = (costIn ?? 0) > 0 ? costIn! : (litres * price * 100).rounded() / 100
        let e = FuelEntry(id: id ?? uid(), ts: ts, odo: odo, litres: litres, cost: cost, full: full)
        veh { v in
            var v = v
            v.fuel = v.fuel.contains { $0.id == e.id } ? v.fuel.map { $0.id == e.id ? e : $0 } : v.fuel + [e]
            if cost > 0 { v.fuelPrice = (cost / litres * 100).rounded() / 100 }
            if odo > v.odo { v.odo = (odo * 10).rounded() / 10 }
            return v
        }
        let t = fuelStats(s.vehicle).tanks.first { $0.id == e.id }
        toast(t != nil ? "\(fmt().num(t!.kmpl, 1)) km/L on that tank." : full ? "Logged. Next full tank gives you mileage." : "Top-up logged.")
        return nil
    }

    func deleteFuel(_ id: String) { veh { var v = $0; v.fuel.removeAll { $0.id == id }; return v }; toast("Fill-up removed.") }
    func setFuelPrice(_ n: Double) { if n > 0 && n < 100_000 { veh { var v = $0; v.fuelPrice = n; return v } } }
    func useFuelPrice(_ n: Double) {
        guard n > 0 else { return }
        commit { var x = $0; x.vehicles = x.vehicles.map { var v = $0; v.fuelPrice = n; return v }; return x }
        toast("Petrol set to \(s.country.cur)\(fmt().num(n, 2)) a litre.")
    }

    // ---------- Rides ----------
    private var lastFix: (Double, Double, Int)?
    private var simTask: Task<Void, Never>?
    private var sim = [12.9716, 77.5946, 0.6, 0.0, 0.0] // lat, lng, heading, speed, t

    var hasLocation: Bool { Location.shared.allowed }

    /// Starts or stops GPS (or the simulated bike's route) to match what needs it.
    private func ensureGeo() {
        // Waylink navigation follows the phone's real GPS, even with the simulated bike.
        let want = live.rec != nil || apple != nil
        if want && live.simulated && apple == nil {
            Location.shared.stop()
            if simTask == nil {
                simTask = Task { [weak self] in
                    while !Task.isCancelled { self?.simStep(); try? await Task.sleep(nanoseconds: 1_000_000_000) }
                }
            }
        } else if want {
            simTask?.cancel(); simTask = nil
            if !Location.shared.watching && hasLocation { Location.shared.start(); watchGps() }
        } else {
            gpsWatch?.cancel(); gpsWatch = nil
            Location.shared.stop(); simTask?.cancel(); simTask = nil
            live.speed = 0
        }
    }

    private var gpsWatch: Task<Void, Never>?
    /// When the last GPS fix came in.
    private var fixAt = Date()

    /// Turns can't move without GPS. When iOS goes quiet for 10 s on a ride, start it again and say so (on screen "No
    /// GPS", and in the log), rather than leave the last turn and distance standing.
    private func watchGps() {
        fixAt = Date()
        gpsWatch?.cancel()
        gpsWatch = Task { [weak self] in
            var tried = Date.distantPast
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                guard let self, !Task.isCancelled else { return }
                let age = Date().timeIntervalSince(self.fixAt)
                guard age >= 10, !self.demo, Location.shared.watching, Date().timeIntervalSince(tried) >= 15 else { continue }
                tried = Date()
                self.live.gpsErr = true
                self.logLink("No GPS for \(Int(age)) s, starting it again")
                Location.shared.restart()
            }
        }
    }

    private func simStep() {
        sim[4] += 1
        let t = sim[4]
        let target = max(0, 42 + 18 * sin(t / 23) + 8 * sin(t / 7) - (t.truncatingRemainder(dividingBy: 90) > 82 ? 60 : 0))
        sim[3] += (target - sim[3]) * 0.25
        sim[2] += sin(t / 11) * 0.12
        let m = sim[3] / 3.6
        sim[0] += cos(sim[2]) * m / 111320
        sim[1] += sin(sim[2]) * m / (111320 * cos(sim[0] * .pi / 180))
        live.engine = Int((80 + 6 * sin(t / 40) + sim[3] / 25).rounded())
        onFix(sim[0], sim[1], m, 5, nowMs())
    }

    private func onFix(_ lat: Double, _ lng: Double, _ speedMs: Double?, _ acc: Double, _ ts: Int) {
        var kmh = speedMs.flatMap { $0.isNaN ? nil : $0 * 3.6 }
        var rec = live.rec
        if let lf = lastFix {
            let d = haversine([lf.0, lf.1], [lat, lng])
            let dt = Double(ts - lf.2) / 1000
            if kmh == nil && dt > 0 { kmh = d / dt * 3.6 }
            if var r = rec, acc <= 40, dt > 0, d / dt * 3.6 < 220, d > 2 {
                if r.pts.last.map({ haversine($0, [lat, lng]) >= 12 }) ?? true { r.pts.append([r6(lat), r6(lng), Double(ts)]) }
                r.km += d / 1000
                rec = r
            }
        } else if var r = rec, r.pts.isEmpty { r.pts = [[r6(lat), r6(lng), Double(ts)]]; rec = r }
        lastFix = (lat, lng, ts)
        let speed = max(0, Int((kmh ?? 0).rounded()))
        if var r = rec { r.top = max(r.top, speed); rec = r }
        if !demo { live.speed = speed }
        live.rec = rec; live.gpsErr = false
        if let r = rec {
            RideKeeper.save(r)
            // 3 hours is the limit: the ride ends and is saved by itself (Krishna, 12-21).
            if Date().timeIntervalSince1970 - Double(r.start) / 1000 >= RideKeeper.limit { stopRecording(keep: true); toast("Ride saved after 3 hours.") }
        }
        checkSpeed(speed)
        crashWatcher.speed(kmh ?? 0)
        autoRideCheck(speed)
    }

    private func r6(_ x: Double) -> Double { (x * 1e6).rounded() / 1e6 }

    // Ride mode opens by itself when you pass 15 km/h, if that's switched on.
    private var wasSlow = true
    private func autoRideCheck(_ speed: Int) {
        let fast = speed > 15
        if fast && wasSlow && s.settings.autoRide && !live.rideMode { openRideMode(true) }
        wasSlow = !fast
    }

    func startRecording(auto: Bool = false) {
        if live.rec != nil { return }
        if !live.simulated && !hasLocation { if !auto { toast("Allow location to record rides, or use the simulated bike.") }; return }
        autoStopTask?.cancel()
        lastFix = nil
        sound.play(.revUp)
        live.rec = Rec(start: nowMs(), auto: auto)
        if let r = live.rec { RideKeeper.save(r, now: true); RideKeeper.started(at: r.start) }
        keepFuse()
        ensureGeo()
        crashCheck()
        if !auto { toast("Recording. Ride safe.") }
    }

    /// What was cut short when the app was last closed: a recording ride and/or a Waylink route. Nil when nothing.
    var keptRide: (rec: RideKeeper.Saved?, route: RideKeeper.Route?)? {
        guard live.rec == nil, live.nav == nil else { return nil }
        let r = RideKeeper.load(), n = RideKeeper.loadRoute()
        return r == nil && n == nil ? nil : (r, n)
    }

    /// Carry on (Krishna, 12-22): the ride keeps recording from where it was, and the route is planned again from here.
    /// A ride past the 3-hour limit is saved instead.
    func resumeKeptRide() {
        guard let k = keptRide else { return }
        if let s = k.rec {
            let r = Rec(start: s.start, km: s.km, top: s.top, pts: s.pts, auto: s.auto)
            live.rec = r
            if Date().timeIntervalSince1970 - Double(s.start) / 1000 >= RideKeeper.limit { stopRecording(keep: true) }
            else { lastFix = nil; ensureGeo(); crashCheck(); RideKeeper.started(at: s.start) }
        }
        if let n = k.route { rideWithWaylink(lat: n.lat, lng: n.lng, name: n.name) }
        keepFuse()
        toast(k.route != nil ? "Carrying on to \(k.route!.name)." : "Your ride carries on.", log: "Carrying on")
    }

    /// End what was cut short: the ride so far is saved, the route is dropped.
    func endKeptRide() {
        guard let k = keptRide else { return }
        RideKeeper.clearRoute()
        if let s = k.rec { live.rec = Rec(start: s.start, km: s.km, top: s.top, pts: s.pts, auto: s.auto); stopRecording(keep: true) }
        else { RideKeeper.clear() }
    }

    // ---------- What happens when the bike links or goes quiet ----------
    private var autoStopTask: Task<Void, Never>?

    /// Linked: with "Record rides by themselves" on, a ride starts recording.
    private func onLinked() {
        autoStopTask?.cancel(); autoStopTask = nil
        if s.settings.autoRecord && live.rec == nil { startRecording(auto: true) }
    }

    /// The link dropped: where the phone last was becomes the parking spot, and a ride that started by itself
    /// stops by itself, at once when the bike was switched off, or after 30 s if it only went quiet.
    private func onLinkLost(idle: Bool) {
        if let lf = lastFix { veh { var v = $0; v.parking = Parking(lat: self.r6(lf.0), lng: self.r6(lf.1), ts: nowMs()); return v } }
        if live.rec?.auto == true {
            autoStopTask?.cancel()
            autoStopTask = Task { [weak self] in
                if !idle { try? await Task.sleep(nanoseconds: 30_000_000_000) }
                guard let self, !Task.isCancelled, self.live.rec?.auto == true else { return }
                self.stopRecording(keep: true)
            }
        }
    }

    func stopRecording(keep: Bool) {
        guard let r = live.rec else { return }
        RideKeeper.stopped()
        autoStopTask?.cancel(); autoStopTask = nil
        live.rec = nil
        keepFuse()
        sound.play(.engineOff)
        if keep && r.km >= 0.1 {
            veh { $0.addRide(start: r.start, end: nowMs(), km: r.km, top: Double(r.top), pts: r.pts) }
            toast("Saved · \(fmt().num(r.km, 1)) km")
        } else { toast(keep ? "Too short to keep." : "Ride discarded.") }
        ensureGeo()
        crashCheck()
    }

    func renameTrip(_ id: String, _ title: String) {
        veh { var v = $0; v.trips = v.trips.map { var t = $0; if t.id == id { t.title = title.trimmed.take(60).ifEmpty(t.title) }; return t }; return v }
    }
    func deleteTrip(_ id: String) { veh { var v = $0; v.trips.removeAll { $0.id == id }; return v }; toast("Ride deleted. The odometer is unchanged.") }

    // ---------- Alerts ----------
    private func logAlert(_ a: Alerts, _ kind: String, _ name: String, count: Bool = true) -> Alerts {
        let connected = count && live.link == .connected
        var a = a
        a.log = Array(([LogEvent(kind: kind, name: name, ts: nowMs())] + a.log).prefix(50))
        a.sent += connected ? 1 : 0
        return a
    }

    /// Shows a sample call, missed call or chat on the bike, to see how the display looks.
    func relay(_ kind: String, _ nameIn: String) {
        let name = nameIn.trimmed.take(32).ifEmpty("Rohan")
        guard live.link == .connected else { toast("Link your bike first, then try again."); return }
        switch kind {
        case "ring": ring(name, test: true); buzz(30, 60, 30); toast("Test call from \(name). It stops on its own in 25 s.", log: "Test call")
        case "missed": pushFrame("Missed call (test)", ClusterProtocol.missedCall(name)); toast("Test missed call sent.")
        case "wa": pushFrame("WhatsApp (test)", ClusterProtocol.whatsAppAlert(name)); toast("\(name) on the display for 6 s.", log: "Test chat")
        default: break
        }
    }

    /// Is the rider riding, for auto-reply: a ride recording or the bike linked ("riding"), or only linked ("linked").
    func riding() -> Bool {
        let linked = live.link == .connected
        return s.settings.autoReplyWhen == "linked" ? linked : linked || live.rec != nil || live.nav != nil
    }

    func setAutoReply(text: String? = nil, when whenKey: String? = nil) {
        commit { var x = $0
            if let t = text?.trimmed.take(300), !t.isEmpty { x.settings.autoReplyText = t }
            if let w = whenKey { x.settings.autoReplyWhen = w }
            return x
        }
    }

    // ---------- Crash detection ----------
    private var crashTask: Task<Void, Never>?

    /// Crash detection listens only while it's on and a ride is under way (recording, or the bike linked).
    private func crashCheck() {
        let on = s.settings.crashDetect && (live.rec != nil || live.link == .connected)
        if on { crashWatcher.start() } else { crashWatcher.stop() }
    }

    /// A crash (or the try-out): buzzing, and help is called when the countdown runs out.
    func crashDetected(test: Bool) {
        if live.crash != nil { return }
        live.crash = nowMs(); live.crashTest = test; live.rideMode = false
        if !test { sound.play(.horn) }
        crashTask?.cancel()
        crashTask = Task { [weak self] in
            for _ in 0..<CrashLogic.COUNTDOWN_S {
                Haptics.buzz([400, 200, 400])
                if !test { self?.sound.play(.horn) }
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { return }
            }
            guard let self else { return }
            if test { self.live.crash = nil; self.toast("That’s what a crash looks like. Help would be called now.") } else { self.callForHelp() }
        }
    }

    /// "I'm OK": stops the alarm and the countdown.
    func crashOk() {
        crashTask?.cancel()
        let test = live.crashTest
        live.crash = nil
        if !test { toast("Glad you’re OK. Ride safe.") }
    }

    /// Calls the emergency contact (iOS always asks before dialling), and opens SOS.
    func callForHelp() {
        crashTask?.cancel()
        let p = s.profile
        NavApps.dial(p.icePhone.isBlank ? s.country.sos : p.icePhone)
        live.crash = nil; live.ask = "sos"
    }

    func clearMissed() { commit { var x = $0; x.alerts.missed = []; return x }; toast("Missed calls cleared.") }
    func clearWa() { commit { var x = $0; x.alerts.wa = []; return x }; toast("WhatsApp alerts cleared.") }

    func toggleAlert(_ key: String) {
        buzz(6)
        commit { var x = $0
            switch key {
            case "calls": x.settings.alerts.calls.toggle()
            case "waCalls": x.settings.alerts.waCalls.toggle()
            case "sms": x.settings.alerts.sms.toggle()
            default: x.settings.alerts.waMsgs.toggle()
            }
            return x
        }
        let a = s.settings.alerts
        sound.click(key == "calls" ? a.calls : key == "waCalls" ? a.waCalls : a.waMsgs)
    }

    private var ringTask: Task<Void, Never>?

    /// Shows an incoming call; unanswered after 25 s it becomes a missed call.
    private func ring(_ name: String, test: Bool = false) {
        live.call = Call(name: name, ringing: true, since: nowMs())
        beat = 0
        ringTask?.cancel()
        ringTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 25_000_000_000)
            guard let self, !Task.isCancelled, let c = self.live.call, c.ringing else { return }
            self.live.call = nil; self.beat = 0
            if !test { self.commit { var x = $0; x.alerts = self.logAlert(x.alerts, "missed", c.name); x.alerts.missed.append(NamedEvent(name: c.name, ts: nowMs())); return x } }
        }
    }

    private let calls = CallWatch()

    /// A real call on the phone: shown on the bike as "Phone call" (iOS keeps the caller's name private).
    private func phoneCall(_ ch: CallWatch.Change) {
        guard s.settings.alerts.calls, s.vehicle.display else { return }
        switch ch {
        case .ringing:
            ring("Phone call")
            commit { var x = $0; x.alerts = self.logAlert(x.alerts, "call", "Phone call"); return x }
        case .answered:
            if live.call?.ringing == true { answerCall() }
        case .ended(let missed):
            let was = live.call
            ringTask?.cancel(); live.call = nil; beat = 0
            if missed, was != nil {
                commit { var x = $0; x.alerts = self.logAlert(x.alerts, "missed", "Phone call"); x.alerts.missed.append(NamedEvent(name: "Phone call", ts: nowMs())); return x }
            }
        }
    }

    func answerCall() { ringTask?.cancel(); live.call?.ringing = false; live.call?.since = nowMs(); beat = 0 }
    func declineCall() { ringTask?.cancel(); live.call = nil; beat = 0 }
    func endCall() { ringTask?.cancel(); live.call = nil; beat = 0; toast("Call ended.") }

    func openRideMode(_ open: Bool) {
        if open { buzz(12) }
        live.rideMode = open
        UIApplication.shared.isIdleTimerDisabled = live.rec != nil || (open && s.settings.wakeLock)
    }

    /// A handlebar press: the M button on the bike (while a call shows), or the simulated bike.
    func press(_ kind: String) {
        if let call = live.call {
            if kind == "tap" && call.ringing { answerCall() } else if call.ringing { declineCall() } else { endCall() }
            commit { var x = $0; x.alerts = self.logAlert(x.alerts, "button", kind == "tap" ? "Tap · Answer" : "Long press · \(call.ringing ? "Decline" : "End call")", count: false); return x }
            return
        }
        let music = s.model.connect?.music == true && s.settings.handlebarMedia
        if !music { toast("No call right now. Mode (M) only changes the display’s screens."); return }
        let label = kind == "tap" ? "Play / pause" : "Next track"
        commit { var x = $0; x.alerts = self.logAlert(x.alerts, "button", "\(kind == "tap" ? "Tap" : "Long press") · \(label)", count: false); return x }
        let playing = PhoneStatus.musicActive()
        PhoneStatus.media(next: kind != "tap")
        buzz(10)
        toast(kind == "tap" ? (playing ? "Paused" : "Playing") : "Next track")
    }

    // ---------- Link ----------
    var btSupported: Bool { link.supported }
    var btEnabled: Bool { link.enabled }
    var btDenied: Bool { link.denied }

    private func onLinkState(_ st: LinkState) {
        guard !live.simulated else { return }
        let was = live.link
        live.link = st
        live.linkName = link.deviceName
        if st != .connected { live.engine = nil }
        if st == .connected && was != .connected { onRealLinked() }
        if was == .connected && st != .connected { onLinkLost(idle: st == .idle) }
        if was == .connected && st == .reconnecting { sound.click(false); toast("Bike went quiet. Retrying.") }
        crashCheck()
        // After the first link, ask once whether rides should start by themselves (web auto-ask).
        if st == .connected && !s.settings.autoAsked { autoAskPending = true }
    }

    /// Set when the first link happens, so the screens can ask about auto-ride once.
    @Published var autoAskPending = false

    /// Look for bikes (web pair()); [showAll] lists every device nearby, for clusters that don't advertise the service.
    func pair(_ showAll: Bool = false) {
        if !link.supported { toast("This phone has no Bluetooth LE. Try the simulated bike."); return }
        if link.denied { toast("Bluetooth is off for Waylink. Allow it in iPhone Settings › Waylink."); return }
        if live.simulated { quietSimOff() }
        link.whenReady { [weak self] in self?.link.scan(showAll) }
        if !link.enabled && !link.undetermined { toast("Turn on Bluetooth first.") }
    }

    func stopScan() { link.stopScan(); if live.link == .scanning { live.link = .idle } }

    /// The rider picked a bike from the list: remember it on this vehicle and link.
    func connectTo(_ b: FoundBike) {
        commit { $0.updateVehicle(nil) { var v = $0; v.bike = PairedBike(id: b.address, name: b.name); return v } }
        link.connect(b.address, name: b.name)
    }

    func reconnect() {
        let bike = s.vehicle.bike
        guard let id = bike.id else { pair(false); return }
        if !link.enabled { toast("Turn on Bluetooth first."); return }
        if live.simulated { quietSimOff() }
        link.connect(id, name: bike.name)
    }

    /// Cancel, Stop or Disconnect (web cancel-link / disconnect).
    func disconnect() {
        if live.simulated { simOff(); return }
        streamTask?.cancel()
        link.disconnect()
        sound.click(false)
        ensureGeo()
    }

    /// Forget this bike: unlink and drop its id from the vehicle.
    func forgetBike() {
        if live.simulated { quietSimOff() } else { link.forget() }
        streamTask?.cancel()
        commit { $0.updateVehicle(nil) { var v = $0; v.bike = PairedBike(); return v } }
        live.link = .idle; live.linkName = nil
        toast("Bike forgotten. Pair it again any time.")
    }

    private func onRealLinked() {
        buzz(15); sound.click(true)
        logLink("Linked. Status every 5 s, turns every 0.8 s")
        startStream()
        toast("Linked to \(link.deviceName).")
        onLinked()
        ensureGeo()
    }

    private func quietSimOff() { streamTask?.cancel(); live.link = .idle; live.simulated = false; live.engine = nil }

    func simOn() {
        if !live.simulated && live.link != .idle { link.disconnect() }
        if live.link != .connected { buzz(15); sound.click(true) }
        logLink("Simulated cluster: started"); logLink("Linked. Status every 5 s, turns every 0.8 s")
        live.link = .connected; live.simulated = true; live.engine = 83; live.speed = 0
        startStream()
        toast("Simulated cluster linked.")
        onLinked()
        ensureGeo()
        crashCheck()
        if !s.settings.autoAsked { autoAskPending = true }
    }

    // The frames the cluster would get, built by the real protocol code.
    private var streamTask: Task<Void, Never>?
    /// When the last status frame went out; zeroed to send one at once (a call started, was answered or ended).
    private var beat = 0

    private func pushFrame(_ label: String, _ bytes: [UInt8]) {
        let ch: String
        if label.hasPrefix("Turn") { ch = "tbt" } else if label.hasPrefix("Missed call") { ch = "missedCall" }
        else if label.hasPrefix("WhatsApp") || label.hasPrefix("SMS") { ch = "alerts" } else { ch = "general" }
        // Only the newest turn and status matter to the bike; alerts are all sent.
        let slot: String? = ch == "tbt" ? "tbt" : label == "Status" ? "status" : label.hasPrefix("Status") ? "legacy" : nil
        if !live.simulated { link.write(ch, bytes, slot: slot) }
        live.frames = Array((live.frames + ["\(label) · \(ClusterProtocol.hex(bytes))"]).suffix(6))
        live.lastFrame = LastFrame(name: label, bytes: bytes)
        live.frameCount += 1
    }

    private func startStream() {
        streamTask?.cancel()
        streamTask = Task { [weak self] in
            self?.beat = 0
            var guiding = false, batteryTold = -1
            while let self, self.live.link == .connected, !Task.isCancelled {
                let l = self.live
                let now = nowMs()
                if now - self.beat >= ClusterProtocol.HEARTBEAT_MS {
                    self.beat = now
                    let ph = PhoneStatus.read()
                    let cs = l.call == nil ? 0 : l.call!.ringing ? ClusterProtocol.Call.INCOMING : ClusterProtocol.Call.ACTIVE
                    let bat = ph.battery ?? l.battery ?? 80
                    self.pushFrame("Status", ClusterProtocol.generalV2(bat, callState: cs, callerName: l.call?.name, missedCallCount: self.s.alerts.missed.count,
                                                                       volumeLevel: ph.volume, signalBars: ph.bars ?? 4, phoneModel: ph.model,
                                                                       callAcceptAck: self.link.acceptAck, callRejectAck: self.link.rejectAck))
                    if let call = l.call {
                        self.pushFrame("Status (legacy)", ClusterProtocol.generalLegacy(bat, callState: cs, callerName: call.name, missedCallCount: self.s.alerts.missed.count,
                                                                                         volumeLevel: ph.volume, callAcceptAck: self.link.acceptAck, callRejectAck: self.link.rejectAck))
                    }
                    if let b = ph.battery { self.live.battery = b }
                    if bat / 10 != batteryTold { batteryTold = bat / 10; self.logLink("Phone battery \(ph.battery.map { "\($0) %" } ?? "unknown") sent to the bike") }
                }
                // Ended or arrived: clear the bike's turn screen, or it keeps showing the last turn and distance.
                if l.nav == nil && guiding { self.pushFrame("Turn off", ClusterProtocol.tbtStopFrame()) }
                guiding = l.nav != nil
                if let n = l.nav {
                    let (h, m) = clockOf(n.eta)
                    self.pushFrame("Turn", ClusterProtocol.tbtFrame(Maneuvers.of(n.maneuver).op, n.stepMeters, n.totalMeters,
                                                                    etaHour: (h + 11) % 12 + 1, etaMinute: m, isAm: h < 12, roundaboutExit: n.exit,
                                                                    streetText: self.s.settings.streetNames ? n.street : ""))
                }
                try? await Task.sleep(nanoseconds: UInt64(ClusterProtocol.TBT_STREAM_MS) * 1_000_000)
            }
        }
    }

    func simOff() {
        let was = live.link == .connected
        streamTask?.cancel(); sound.click(false); logLink("Disconnected")
        live.link = .idle; live.simulated = false; live.engine = nil
        if was { onLinkLost(idle: true) }
        ensureGeo()
        crashCheck()
    }

    // ---------- Route ----------
    private var navTask: Task<Void, Never>?

    /// Keeps the "Waylink stopped" fuse pushed back while a ride or route runs (see RideKeeper.armFuse).
    private var fuseTimer: Timer?
    func keepFuse() {
        fuseTick()
        guard fuseTimer == nil, live.rec != nil || apple != nil else { return }
        fuseTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.fuseTick() } }
    }
    private func fuseTick() {
        if live.rec == nil && apple == nil { RideKeeper.disarmFuse(); fuseTimer?.invalidate(); fuseTimer = nil }
        else { RideKeeper.armFuse(recording: live.rec != nil) }
    }

    private func etaFor(_ total: Double) -> Int {
        let sp = live.speed
        let v = sp > 5 ? Double(sp) / 3.6 : 11.1
        return nowMs() + Int(total / v * 1000)
    }

    func startRehearsal() {
        let st = Rehearsal.STEPS[0]
        let total = Rehearsal.totalMeters
        live.nav = Nav(mode: "rehearse", idx: 0, maneuver: st.maneuver, stepMeters: st.m, totalMeters: total, street: st.street, say: st.say, exit: st.exit, eta: etaFor(total))
        live.navSpeed = 1
        toast(live.link == .connected ? "Turns are streaming to your bike." : "Rehearsing on the phone. Link the bike to see it on the cluster.")
        navTask?.cancel()
        navTask = Task { [weak self] in
            var last = nowMs()
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 250_000_000)
                guard let self, let n = self.live.nav, n.mode == "rehearse" else { return }
                let now = nowMs()
                let dt = Double(now - last) / 1000; last = now
                let sp = self.live.speed
                let v = (sp > 5 ? Double(sp) / 3.6 : 11.1) * Double(self.live.navSpeed)
                let step = n.stepMeters - v * dt
                let total = max(0, n.totalMeters - v * dt)
                if step <= 0 { self.nextTurn() } else { var x = n; x.stepMeters = step; x.totalMeters = total; x.eta = self.etaFor(total); self.live.nav = x }
            }
        }
    }

    func nextTurn() {
        guard let n = live.nav else { return }
        buzz(10)
        guard n.mode == "rehearse" else { return }
        let steps = Rehearsal.STEPS
        let total = max(0, n.totalMeters - max(0, n.stepMeters))
        let i = n.idx + 1
        if i >= steps.count { endNav(); toast("You’ve arrived."); return }
        let st = steps[i]
        live.nav = Nav(mode: n.mode, idx: i, maneuver: st.maneuver, stepMeters: st.m, totalMeters: total, street: st.street, say: st.say, exit: st.exit, eta: etaFor(total))
    }

    func setNavSpeed(_ x: Int) { live.navSpeed = x.clamped(1, 16) }

    func setTurn(_ t: TurnTest) { var x = t; x.m = t.m.clamped(0, 3000); x.exit = t.exit.clamped(1, 7); x.street = t.street.take(31); live.turn = x }

    func sendTurn() {
        let t = live.turn
        let m = Maneuvers.of(t.maneuver)
        let street = t.street.trimmed
        navTask?.cancel()
        live.nav = Nav(mode: "single", idx: 0, maneuver: t.maneuver, stepMeters: Double(t.m), totalMeters: Double(t.m) + 1200, street: street,
                       say: street.isEmpty ? m.label : "\(m.label) · \(street)", exit: m.glyph.hasPrefix("roundabout") ? t.exit : 0, eta: nowMs() + 6 * 60_000)
        if live.link != .connected { toast("Showing on the phone. Link the bike to see it on the cluster.") }
    }

    /// Drags the single test turn's distance.
    func setNavDistance(_ m: Double) {
        guard var n = live.nav else { return }
        let d = m - n.stepMeters
        n.stepMeters = m; n.totalMeters = max(m, n.totalMeters + d)
        live.nav = n
    }

    func endNav() {
        DiagLog.shared.note("Navigation ended")
        RideKeeper.clearRoute()
        stopDemo()
        slowSince = nil; live.navPaused = false
        navTask?.cancel(); navTask = nil; live.nav = nil
        planTask?.cancel(); planTask = nil
        if apple != nil { apple = nil; others = []; routeOptions = []; placesTask?.cancel(); stepPlaces = [:]; ensureGeo() }
        keepFuse()
    }

    // ---------- Waylink navigation (Apple Maps routes) ----------
    private var apple: AppleNav?
    private var planTask: Task<Void, Never>?
    private var lastReroute = 0
    /// At least this long between new routes: short after riding the current one, longer when a new one didn't help.
    private var rerouteGap = 8_000
    private var replanning = false
    private var navNoted = 0
    /// A route is being worked out.
    @Published var planning = false

    /// Rides to a place with Waylink's own turn-by-turn: Apple Maps plans the route and each turn goes to the bike.
    func rideWithWaylink(lat: Double, lng: Double, name: String) {
        startApple(CLLocationCoordinate2D(latitude: lat, longitude: lng), name: name.trimmed.isEmpty ? "your destination" : name.trimmed)
    }

    /// The same, from what the rider typed: Apple's search finds the place near the phone first.
    func rideWithWaylink(query: String) {
        let q = query.trimmed.take(120)
        guard !q.isEmpty else { toast("Type where you’re riding to."); return }
        guard hasLocation else { Location.shared.request(); toast("Allow location so Waylink can find your route."); return }
        planning = true
        planTask?.cancel()
        planTask = Task { [weak self] in
            let near = Location.shared.lastLocation?.coordinate
            let hit = await AppleNav.find(q, near: near)
            guard let self, !Task.isCancelled else { return }
            guard let h = hit else { self.planning = false; self.toast("Couldn’t find “\(q)”. Try a fuller name.", log: "Couldn’t find that place"); return }
            self.startApple(h.0, name: h.1)
        }
    }

    /// Traffic keeps left here, so roundabout exits count clockwise.
    private var leftHand: Bool {
        ["IN", "GB", "AU", "NZ", "JP", "LK", "NP", "BD", "PK", "ZA", "MY", "SG", "ID", "TH", "KE", "IE", "HK", "BT", "MV", "UG", "TZ"].contains(s.country.code.uppercased())
    }

    /// Other ways there, quickest first, for the En route screen: where each goes and how it compares.
    struct RouteOption: Equatable, Identifiable { let id: Int; let via: String; let km: Double; let minutes: Int }
    @Published private(set) var routeOptions: [RouteOption] = []
    private var others: [AppleNav] = []
    private var lastFasterCheck = 0

    private func startApple(_ c: CLLocationCoordinate2D, name: String) {
        DiagLog.shared.note("Waylink navigation started")
        guard hasLocation else { Location.shared.request(); toast("Allow location so Waylink can find your route."); return }
        planning = true
        planTask?.cancel()
        let lh = leftHand
        planTask = Task { [weak self] in
            do {
                let all = try await AppleNav.plan(to: c, name: name, leftHand: lh)
                guard let self, !Task.isCancelled, let n = all.first else { return }
                self.planning = false
                self.navTask?.cancel(); self.navTask = nil
                self.use(n, others: Array(all.dropFirst()))
                // Kept on the phone, so closing the app mid-route can carry on later (Krishna, 12-22).
                RideKeeper.saveRoute(lat: c.latitude, lng: c.longitude, name: name)
                RideKeeper.addRecent(lat: c.latitude, lng: c.longitude, name: name)
                self.keepFuse()
                self.lastReroute = nowMs(); self.lastFasterCheck = nowMs(); self.rerouteGap = 8_000
                self.ensureGeo()
                self.toast(self.live.link == .connected ? "Turns are going to your bike." : "Navigating on the phone. Link the bike to see turns on the cluster.")
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.planning = false
                self.toast("Couldn’t find a route there. Check your connection and try again.")
            }
        }
    }

    private func use(_ n: AppleNav, others: [AppleNav]) {
        // A new ride (not a reroute): start the clock and the odometer for the arrival card.
        if apple == nil { navStart = nowMs(); navMeters = 0; navSeconds = 0; lastNavFix = nil; arrival = nil }
        apple = n
        self.others = others
        routeOptions = others.enumerated().map { i, o in RouteOption(id: i, via: o.via, km: o.total / 1000, minutes: Int((o.seconds / 60).rounded())) }
        showApple(step: 0, stepMeters: n.steps.first?.at ?? n.total, total: n.total)
        namePlaces(n)
    }

    /// Where each turn is (town, and the area within it), for grouping the En route list. Looked up one at a time in
    /// the background, gently, since Apple's geocoder allows about one a second.
    @Published private(set) var stepPlaces: [Int: (town: String, area: String)] = [:]
    private var placesTask: Task<Void, Never>?
    private func namePlaces(_ n: AppleNav) {
        placesTask?.cancel()
        stepPlaces = [:]
        let pts = n.steps.enumerated().map { ($0.offset, $0.element.lat, $0.element.lng) }
        placesTask = Task { [weak self] in
            let geo = CLGeocoder()
            var last: (Double, Double, String, String)? = nil
            for (i, lat, lng) in pts {
                if Task.isCancelled { return }
                guard lat != 0 || lng != 0 else { continue }
                // Turns close together share a place, which saves lookups in town.
                if let l = last, TurnShape.meters((l.0, l.1), (lat, lng)) < 700 {
                    self?.stepPlaces[i] = (l.2, l.3); continue
                }
                guard let pm = try? await geo.reverseGeocodeLocation(CLLocation(latitude: lat, longitude: lng)).first else {
                    try? await Task.sleep(nanoseconds: 2_000_000_000); continue
                }
                let town = pm.locality ?? pm.subAdministrativeArea ?? pm.administrativeArea ?? ""
                let area = pm.subLocality ?? pm.thoroughfare ?? town
                last = (lat, lng, town, area)
                self?.stepPlaces[i] = (town, area)
                try? await Task.sleep(nanoseconds: 1_200_000_000)
            }
        }
    }

    /// Rides the other route the rider picked on En route.
    func switchRoute(_ id: Int) {
        guard let cur = apple, others.indices.contains(id) else { return }
        let pick = others[id]
        var rest = others; rest.remove(at: id); rest.append(cur)
        use(pick, others: rest.sorted { $0.seconds < $1.seconds })
        toast(pick.via.isEmpty ? "Switched route." : "Switched to the route via \(pick.via).", log: "Switched route")
    }

    /// The route Waylink is following now: where it goes and its turns, for the En route timeline.
    var appleRoute: (via: String, steps: [AppleNav.Step])? { apple.map { ($0.via, $0.steps) } }

    private func showApple(step i: Int, stepMeters: Double, total: Double) {
        guard let n = apple, n.steps.indices.contains(i) else { return }
        let st = n.steps[i]
        if let old = live.nav, old.mode == "apple", old.idx != i { buzz(10) }
        let eta = n.total > 0 ? nowMs() + Int(n.seconds * total / n.total * 1000) : etaFor(total)
        live.nav = Nav(mode: "apple", idx: i, maneuver: st.maneuver, stepMeters: stepMeters, totalMeters: total,
                       street: st.street, say: st.say, exit: st.exit, eta: eta)
    }

    // ---------- Phone locked ----------
    private let liveTurns = LiveTurns()

    /// The lock screen's live turn follows the ride (Ride with Waylink and rehearsals).
    private func syncLiveTurn() {
        guard realState == nil, Launch.shot == nil else { return }
        let n = live.nav
        let dest = n?.mode == "rehearse" ? Rehearsal.NAME.components(separatedBy: " → ").last ?? Rehearsal.NAME : apple?.name ?? ""
        liveTurns.sync(n, dest: dest, bike: live.link == .connected && !live.simulated, paused: live.navPaused)
        if !liveTurns.note.isEmpty, liveTurns.note != lastLiveNote { lastLiveNote = liveTurns.note; logLink(liveTurns.note) }
    }
    private var lastLiveNote = ""

    /// What happened while the phone was locked, for the Connection log: if turns stall in a pocket, this says
    /// whether iOS stopped the GPS or the app ([Krishna, 12-19]: turns froze until the phone was opened).
    private var lockedSince: Date?
    private var lockedFixes = 0
    private var lockedFrames = 0
    private var lockedLastFix: Date?
    private var lockedGap: TimeInterval = 0

    private func watchLock() {
        let nc = NotificationCenter.default
        nc.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.onLocked(true) }
        }
        nc.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.onLocked(false) }
        }
    }

    private func onLocked(_ locked: Bool) {
        let riding = live.nav != nil || live.rec != nil
        if locked {
            guard riding else { lockedSince = nil; return }
            lockedSince = Date(); lockedFixes = 0; lockedFrames = live.frameCount; lockedLastFix = Date(); lockedGap = 0
            // Make sure the GPS keeps running with the screen off.
            if Location.shared.watching { Location.shared.keepAwake() }
            logLink("Phone locked or app in background: turns keep going")
        } else if let since = lockedSince {
            lockedSince = nil
            let mins = Int((Date().timeIntervalSince(since) / 60).rounded())
            let gap = max(lockedGap, lockedLastFix.map { Date().timeIntervalSince($0) } ?? 0)
            logLink("Back on screen after \(mins) min: \(lockedFixes) GPS fixes, \(live.frameCount - lockedFrames) frames sent, longest gap \(Int(gap)) s")
        }
    }

    private func lockedFix(_ l: CLLocation) {
        guard lockedSince != nil else { return }
        lockedFixes += 1
        if let p = lockedLastFix { lockedGap = max(lockedGap, Date().timeIntervalSince(p)) }
        lockedLastFix = Date()
    }

    // ---------- Pull to refresh ----------
    /// Pulled down on a tab: refresh what that tab shows from where the phone is now, never the whole ride.
    func pullRefresh(tab: String) {
        switch tab {
        case "today": refreshWeather(); refreshNav(quiet: true)
        case "route", "ride": refreshNav(quiet: false)
        default: break
        }
    }

    /// A fresh GPS fix through the usual path: the current turn, distances, arrival and the turns ahead catch up.
    /// The route itself stays; only a fix off the route asks for a new one, as it would anyway.
    func refreshNav(quiet: Bool) {
        guard let n = apple, live.nav?.mode == "apple", !demo else { return }
        Location.shared.one(fresh: true) { [weak self] l in
            guard let self else { return }
            guard let l else { if !quiet { self.toast("Couldn’t get your location. Try again in a moment.") }; return }
            self.slowSince = nil; self.live.navPaused = false
            self.appleFix(l)
            if self.stepPlaces.isEmpty { self.namePlaces(n) }
            if !quiet { self.toast("Updated from where you are.") }
        }
    }

    // ---------- Live demo: rides the planned route without moving ----------
    @Published private(set) var demo = false
    /// How fast the demo plays: 1×, 5× or 20× real time.
    @Published private(set) var demoRate = 20
    func cycleDemoRate() { demoRate = demoRate == 1 ? 5 : demoRate == 5 ? 20 : 1; buzz(8) }
    private var demoTask: Task<Void, Never>?

    /// The ride that just finished, for the arrival card on Route.
    struct Arrival: Equatable { let name: String; let meters: Double; let seconds: Double; let at: Int; let demo: Bool }
    @Published var arrival: Arrival?
    private var navStart = 0, navMeters = 0.0, navSeconds = 0.0
    private var lastNavFix: (Double, Double, Int)?
    private var slowSince: Int?

    /// Plays the route at about 50 km/h, slowing for turns, feeding the same path a real GPS fix takes.
    func toggleDemo() {
        if demo { stopDemo(); return }
        guard let n = apple else { return }
        demo = true
        openRideMode(true)
        toast("Fake ride playing. Stop it on En route.")
        var at = n.progress
        var held: Set<Int> = [], holdTicks = 0
        demoTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 500_000_000)
                guard let self, self.demo, let cur = self.apple, let nv = self.live.nav, nv.mode == "apple" else { return }
                // Slower into a turn, quicker on the open road; every other turn, a 10 s stop (a red light) to show the pause.
                if nv.stepMeters < 50, nv.idx % 3 == 1, !held.contains(nv.idx) { held.insert(nv.idx); holdTicks = 11 }
                let kmh: Double = holdTicks > 0 ? 0 : nv.stepMeters < 120 ? 22 : nv.stepMeters < 400 ? 38 : 52
                if holdTicks > 0 { holdTicks -= 1 }
                // Faster plays cover more road per tick; the speed shown stays a real riding speed.
                at += kmh / 3.6 * 0.5 * Double(self.demoRate)
                guard let p = cur.point(at: at) else { return }
                self.live.speed = Int(kmh.rounded())
                let dir = at + 3 < cur.total ? cur.point(at: at + 3).map { RouteFollower.direction(p, $0) } ?? -1 : -1
                self.appleFix(CLLocation(coordinate: CLLocationCoordinate2D(latitude: p.0, longitude: p.1), altitude: 0,
                                         horizontalAccuracy: 5, verticalAccuracy: -1, course: dir, speed: -1, timestamp: Date()), demo: true)
            }
        }
    }

    func stopDemo() {
        demoTask?.cancel(); demoTask = nil
        if demo { demo = false; live.speed = 0 }
    }

    private func appleFix(_ l: CLLocation, demo fromDemo: Bool = false) {
        // While the demo runs, the real GPS stays out of it.
        if demo && !fromDemo { return }
        guard let n = apple, live.nav?.mode == "apple", l.horizontalAccuracy >= 0, l.horizontalAccuracy < 200 else { return }
        // iOS first hands over the last place it knew, which can be minutes old.
        if l.timestamp.timeIntervalSinceNow < -10 { return }
        // Stopped for 4 s: "Paused", and the ride's own distance waits. The turn still follows the phone, so crawling up
        // to a turn in traffic keeps counting down; only a new route waits, as GPS drifts at a standstill.
        let kmh = fromDemo || l.speed < 0 ? Double(live.speed) : l.speed * 3.6
        let still = kmh < 4
        if still {
            if slowSince == nil { slowSince = nowMs() }
            if !live.navPaused, nowMs() - (slowSince ?? nowMs()) >= 4000 { live.navPaused = true }
        } else {
            slowSince = nil
            if live.navPaused { live.navPaused = false }
        }
        // The odometer and clock for the arrival card (a demo's time counts at its play speed).
        let here = (l.coordinate.latitude, l.coordinate.longitude), t = nowMs()
        if !live.navPaused {
            if let p = lastNavFix {
                let d = TurnShape.meters((p.0, p.1), here)
                if d < 2000 { navMeters += d }
                navSeconds += Double(t - p.2) / 1000 * (fromDemo ? Double(demoRate) : 1)
            }
            lastNavFix = (here.0, here.1, t)
        }
        // The phone's heading is only worth trusting while moving.
        let course = l.course >= 0 && (fromDemo || (kmh >= 7 && l.courseAccuracy <= 45)) ? l.course : nil
        var lost = false
        switch n.update(here, accuracy: l.horizontalAccuracy, course: course, still: still) {
        case let .on(step, m, total, reroute):
            showApple(step: step, stepMeters: m, total: total)
            lost = reroute
            if !lost { rerouteGap = 8_000 }
            if t - navNoted >= 10_000 || (lost && t - navNoted >= 3_000) {
                navNoted = t
                DiagLog.shared.note("Turn \(step + 1) of \(n.steps.count) in \(Int(m)) m, \(Int(kmh)) km/h, GPS ±\(Int(l.horizontalAccuracy)) m\(lost ? ", off the route" : "")\(still ? ", stopped" : "")")
            }
            // Off the route: a new one from here.
            if lost, !demo, !planning, !replanning, t - lastReroute > rerouteGap {
                lastReroute = t
                replan(n, from: l.coordinate, why: "New route from here.")
            }
        case .arrived:
            buzz(20)
            let done = Arrival(name: n.name, meters: navMeters, seconds: navSeconds, at: nowMs(), demo: demo)
            endNav()
            arrival = done
            openRideMode(false)
            toast("You’ve arrived at \(n.name).", log: "Arrived")
        }
        // Every 5 minutes, ask again with today's traffic; switch if another way now saves 3+ minutes.
        if !lost, !demo, nowMs() - lastFasterCheck > 300_000, !planning, !replanning, let cur = live.nav, cur.mode == "apple" {
            lastFasterCheck = nowMs()
            let leftSec = Double(cur.eta - nowMs()) / 1000
            replan(n, from: l.coordinate, why: nil, ifFasterThan: leftSec)
        }
    }

    /// Asks Apple for routes from where the phone is now. With [ifFasterThan], only switches when the quickest saves at
    /// least 3 minutes (and 5 %) on the seconds left; otherwise it always takes the new route (the rider left the line).
    private func replan(_ n: AppleNav, from: CLLocationCoordinate2D, why: String?, ifFasterThan left: Double? = nil) {
        let dest = n.dest, name = n.name, lh = leftHand
        replanning = true
        planTask = Task { [weak self] in
            let all = (try? await AppleNav.plan(to: dest, name: name, leftHand: lh, from: from)) ?? []
            guard let self else { return }
            self.replanning = false
            guard !Task.isCancelled, self.apple === n else { return }
            guard let best = all.first else { DiagLog.shared.note("New route: no answer, trying again"); return }
            if let left {
                let saves = left - best.seconds
                guard saves >= 180, saves >= left * 0.05 else { return }
                self.use(best, others: Array(all.dropFirst()))
                self.buzz(15)
                self.toast("Faster route found. Saves \(Int((saves / 60).rounded())) min.")
            } else {
                self.use(best, others: Array(all.dropFirst()))
                self.rerouteGap = 20_000 // if this one doesn't fit either, ask less often
                if let why { self.toast(why) }
            }
        }
    }

    func setTileLayout(_ key: String) {
        guard ["cards", "icons", "list", "pills"].contains(key) else { return }
        commit { var x = $0; x.settings.tileLayout = key; return x }
    }

    func setNavSource(_ key: String) {
        guard let k = NavSource.available().first(where: { $0.key == key })?.key else { return }
        sound.click(true)
        commit { var x = $0; x.settings.navSource = k; return x }
        if live.nav?.mode == "maps" { live.nav = nil }
    }

    // ---------- Speed alert ----------
    private var speeding = false
    private var lastSpeedAlert = 0

    func setSpeedAlert(_ kmh: Int) { commit { var x = $0; x.settings.speedAlert = SpeedAlert.clamp(kmh); return x }; speeding = false }

    /// Over the limit: a firm double buzz and a horn note, then quiet until back under (and at most every 20 s).
    private func checkSpeed(_ speed: Int) {
        let limit = s.settings.speedAlert
        if limit <= 0 || SpeedAlert.under(speed, limit) { speeding = false; return }
        if speeding || !SpeedAlert.over(speed, limit) { return }
        speeding = true
        let now = nowMs()
        if now - lastSpeedAlert < 20_000 { return }
        lastSpeedAlert = now
        buzz(120, 80, 120)
        sound.play(.horn)
        toast("Over \(limit) km/h")
    }

    // ---------- Saved places ----------
    @discardableResult
    func savePlace(_ id: String?, name: String, kind: String, address: String, lat: Double?, lng: Double?, label: String = "") -> String? {
        let n = name.trimmed.take(30)
        if n.isEmpty { return "Give it a name." }
        if address.isBlank && (lat == nil || lng == nil) { return "Add an address, or pin where you are." }
        let k = ["home", "work", "pin"].contains(kind) ? kind : "pin"
        // Only one Home and one Work. A new Home takes the old one's place instead of adding a second (Krishna, 12-19:
        // saving Home again stacked up three "Home" chips).
        let old = k == "pin" ? nil : s.places.first { $0.kind == k && $0.id != id }
        let target = id ?? old?.id ?? uid()
        commit { s in
            var list = s.places
            if let old, id != nil { list.removeAll { $0.id == old.id } } // an edited place became Home: the old Home goes
            let p = Place(id: target, name: n, kind: k, label: k == "pin" ? label.trimmed.take(20) : "", lat: lat.map(self.r6), lng: lng.map(self.r6),
                          address: address.trimmed.take(600), added: list.first { $0.id == target }?.added ?? nowMs())
            var x = s
            x.places = list.contains { $0.id == p.id } ? list.map { $0.id == p.id ? p : $0 } : list + [p]
            return x
        }
        toast(old != nil ? "\(k == "home" ? "Home" : "Work") updated." : id == nil ? "Place saved." : "Saved.")
        return nil
    }

    func deletePlace(_ id: String) { commit { var x = $0; x.places.removeAll { $0.id == id }; return x }; toast("Place removed.") }

    /// Petrol pumps or hospitals near the phone: within 5 km, else 15 km. [done] gets the list, or nil and why.
    func findNearby(_ kind: Nearby.Kind, _ done: @escaping ([Nearby.Spot]?, String?) -> Void) {
        // Straight to a fix and the search: no town lookup first, which made the list take its time (Krishna, 12-19).
        let go: (Double, Double) -> Void = { lat, lon in
            Task {
                do {
                    var r = try await Nearby.find(kind, lat, lon)
                    if r.isEmpty { r = try await Nearby.find(kind, lat, lon, radius: 15_000) }
                    done(r, nil)
                } catch { done(nil, "Couldn’t reach the map service. Check your connection and try again.") }
            }
        }
        if live.simulated { go(sim[0], sim[1]); return }
        guard hasLocation else { done(nil, "Location is off. Allow it in iOS Settings."); return }
        live.locating = true
        Location.shared.one { [weak self] l in
            self?.live.locating = false
            guard let l else { done(nil, "Couldn’t get a fix. Try again outdoors."); return }
            go(l.coordinate.latitude, l.coordinate.longitude)
        }
    }

    /// Low fuel: finds the nearest petrol pump and starts navigation to it in the rider's maps app.
    func goNearestPump() {
        toast("Finding the nearest pump…")
        findNearby(.fuel) { [weak self] list, why in
            guard let self else { return }
            guard let p = list?.min(by: { $0.meters < $1.meters }) else { self.toast(why ?? "No pumps found nearby. Try Pumps nearby."); return }
            if !NavApps.go(NavSource.of(self.s.settings.navSource), p.name, p.lat, p.lng) { self.toast("No app can open maps.") }
        }
    }

    /// Pins where the phone is now, for the place sheet.
    func placeHere(_ done: @escaping (Double, Double, String) -> Void) { locate({ lat, lon, place, _ in done(lat, lon, place) }, fail: { [weak self] in self?.toast($0) }) }

    // ---------- Parked bike ----------
    /// One location fix for the parking sheet: latitude, longitude and accuracy in metres (if known).
    func locateOnce(_ onFix: @escaping (Double, Double, Double?) -> Void) {
        if live.simulated { onFix(sim[0], sim[1], 8); return }
        guard hasLocation else { toast("Allow location to save where you parked."); return }
        Location.shared.one { [weak self] l in
            guard let l else { self?.toast("Couldn’t get a location fix. Try again outside."); return }
            onFix(l.coordinate.latitude, l.coordinate.longitude, l.horizontalAccuracy >= 0 ? l.horizontalAccuracy : nil)
        }
    }

    private func setParking(_ lat: Double, _ lng: Double, address: String? = nil, photo: String? = nil) {
        if let old = s.vehicle.parking?.photo, old != photo { Photos.delete(old) }
        veh { var v = $0; v.parking = Parking(lat: self.r6(lat), lng: self.r6(lng), ts: nowMs(), address: address?.take(120), photo: photo); return v }
        toast("Parking saved.")
    }

    func saveParking() { locateOnce { [weak self] lat, lng, _ in self?.setParking(lat, lng) } }
    func confirmParking(_ lat: Double, _ lng: Double, address: String?, photo: String?) { setParking(lat, lng, address: address, photo: photo) }

    func clearParking() {
        if let p = s.vehicle.parking?.photo { Photos.delete(p) }
        veh { var v = $0; v.parking = nil; return v }
        toast("Parking cleared.")
    }

    /// Saves a parking photo in the app's own files, out of the photo library and out of backups.
    func saveParkingPhoto(_ img: UIImage) -> String? { Photos.save(img, prefix: "p", max: 1280, quality: 0.85) }

    func discardParkingPhoto(_ path: String?) {
        if let path, path != s.vehicle.parking?.photo { Photos.delete(path) }
    }

    func streetOf(_ lat: Double, _ lng: Double, _ done: @escaping (String?) -> Void) { Task { done(await Location.streetOf(lat, lng)) } }

    // ---------- Glovebox ----------
    static var gloveDir: URL {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("glove", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }
    static func docFile(_ slot: String) -> URL { gloveDir.appendingPathComponent(slot.replacingOccurrences(of: "[^A-Za-z0-9_-]", with: "_", options: .regularExpression)) }

    /// Copies a picked photo or PDF into app storage. Up to 15 MB.
    func addDoc(_ slot: String, data: Data, name: String, type: String) {
        guard type.hasPrefix("image/") || type == "application/pdf" else { toast("Choose a photo or a PDF."); return }
        guard data.count <= 15 * 1024 * 1024 else { toast("That file is over 15 MB. Try a smaller photo."); return }
        do { try data.write(to: Self.docFile(slot), options: [.atomic, .completeFileProtection]) } catch { toast("Couldn’t save the file."); return }
        commit { s in
            var x = s
            let old = s.glove.first { $0.slot == slot }
            x.glove = s.glove.filter { $0.slot != slot } + [GloveDoc(slot: slot, name: name.take(80), type: type, added: nowMs(), expiry: old?.expiry)]
            return x
        }
        toast("Saved in your papers.")
    }

    func setDocExpiry(_ slot: String, _ ts: Int?) { commit { var x = $0; x.glove = x.glove.map { var d = $0; if d.slot == slot { d.expiry = ts }; return d }; return x } }

    func deleteDoc(_ slot: String) {
        try? FileManager.default.removeItem(at: Self.docFile(slot))
        commit { var x = $0; x.glove.removeAll { $0.slot == slot }; return x }
        toast("Removed from your papers.")
    }

    private func wipeGlove() { try? FileManager.default.removeItem(at: Self.gloveDir) }

    // ---------- Settings ----------
    /// Paper and Paper dark are for supporters: anyone else gets a toast and keeps their theme.
    func setTheme(_ key: String) {
        if PREMIUM_THEMES.contains(key) && !s.settings.supporter { toast(PAPER_LOCKED); return }
        commit { var x = $0; x.settings.theme = key; return x }
    }
    func setRideChart(_ i: Int) { sound.click(true); commit { var x = $0; x.settings.rideChart = i.clamped(0, 2); return x } }
    func setTabBar(_ k: String) { sound.click(true); commit { var x = $0; x.settings.tabBar = ["classic", "float"].contains(k) ? k : "pill"; return x } }
    func setProgress(_ k: String) { sound.click(true); commit { var x = $0; x.settings.progress = ["gauge", "road", "tread", "dipstick"].contains(k) ? k : "gauge"; return x } }
    func setIconLook(_ k: String) { sound.click(true); commit { var x = $0; x.settings.icons = (k == "duo" || k == "fill") ? k : "line"; return x } }
    func setAppIcon(_ k: String) {
        sound.click(true)
        commit { var x = $0; x.settings.iconStyle = k; return x }
        AppIcon.apply(k, accent: s.settings.accent)
    }
    func setFont(_ k: String) { sound.click(true); commit { var x = $0; x.settings.font = k; return x } }
    func setBodyFont(_ k: String) { sound.click(true); commit { var x = $0; x.settings.bodyFont = k; return x } }
    func uiClick(_ on: Bool = true) { sound.click(on) }
    func uiSwipe(_ dir: Int) { sound.swipe(dir) }
    func uiTick(_ p: Double) { sound.tick(p) }
    /// Remembers that the auto-ride question was asked; true if this is the first time.
    func takeAutoAsk() -> Bool {
        autoAskPending = false
        if s.settings.autoAsked { return false }
        commit { var x = $0; x.settings.autoAsked = true; return x }
        return true
    }
    func playSplashSound() { sound.play(.engineStart) }
    func setAccent(_ key: String) { commit { var x = $0; x.settings.accent = key; return x } }

    /// Riding and sound switches by their web key.
    func toggleSetting(_ key: String) {
        buzz(6)
        commit { var x = $0
            switch key {
            case "autoRide": x.settings.autoRide.toggle()
            case "autoRecord": x.settings.autoRecord.toggle()
            case "wakeLock": x.settings.wakeLock.toggle()
            case "streetNames": x.settings.streetNames.toggle()
            case "handlebarMedia": x.settings.handlebarMedia.toggle()
            case "autoReply": x.settings.autoReply.toggle()
            case "fuelNudge": x.settings.fuelNudge.toggle()
            case "crashDetect": x.settings.crashDetect.toggle()
            case "reminders": x.settings.reminders.toggle()
            case "sounds": x.settings.sounds.toggle()
            case "devFrames": x.settings.devFrames.toggle()
            case "devUnlocked": x.settings.devUnlocked.toggle()
            case "supporter": x.settings.supporter.toggle()
            case "adFree": x.settings.adFree.toggle()
            case "supporterPlus": x.settings.supporterPlus.toggle()
            case "adRides": x.settings.adRides.toggle()
            case "adTop": x.settings.adTop.toggle()
            case "hideAds": x.settings.hideAds.toggle()
            case "adLists": x.settings.adLists.toggle()
            default: break
            }
            return x
        }
        let st = s.settings
        sound.enabled = st.sounds
        let on: Bool
        switch key { case "autoRide": on = st.autoRide; case "autoRecord": on = st.autoRecord; case "wakeLock": on = st.wakeLock
        case "streetNames": on = st.streetNames; case "sounds": on = st.sounds; case "devFrames": on = st.devFrames; default: on = true }
        sound.click(on)
        if key == "reminders" && st.reminders { Reminders.ask { [weak self] ok in if ok, let s = self?.s { Reminders.check(s) } } }
        if key == "wakeLock" { UIApplication.shared.isIdleTimerDisabled = live.rec != nil || (live.rideMode && st.wakeLock) }
    }

    func setCountry(_ code: String) {
        let co = Catalog.country(code)
        commit { var x = $0; x.profile.country = co.code; return x }
        toast("Country set to \(co.name).")
    }

    // ---------- Profile ----------
    /// Profile photo: centre-cropped to a 320 px square JPEG in app storage. A new file name each time; the old file goes.
    func setPhoto(_ img: UIImage) {
        guard let sq = img.squareCropped(320), let out = Photos.save(sq, prefix: "profile", max: 320, quality: 0.86) else { toast("Couldn’t open that picture"); return }
        let old = s.profile.photo
        commit { var x = $0; x.profile.photo = out; return x }
        if let old, old != out { Photos.delete(old) }
    }

    /// A bike photo for the vehicle sheet: scaled to 960 px on its long side and kept as the original, then cut out
    /// into a sticker on the phone (Vision). [done] gets the original, and the sticker or nil when the bike couldn't be cut out.
    func importVehiclePhoto(_ img: UIImage, _ done: @escaping (String?, String?) -> Void) {
        guard let small = img.upright().scaled(maxSide: 960), let src = Photos.save(small, prefix: "bike", max: 960, quality: 0.88) else {
            toast("Couldn’t open that picture"); done(nil, nil); return
        }
        Task {
            let sticker = await StickerMaker.make(small)
            if sticker == nil { toast("Couldn’t find the bike in this photo, so it’s shown as it is.") }
            done(src, sticker)
        }
    }

    /// Makes a sticker from a kept original. Quiet: no toast if it fails.
    func makeVehicleSticker(_ src: String, quiet: Bool = false, _ done: @escaping (String?) -> Void) {
        guard let img = Photos.load(src) else { done(nil); return }
        Task {
            let sticker = await StickerMaker.make(img)
            if sticker == nil && !quiet { toast("Couldn’t find the bike in this photo, so it’s shown as it is.") }
            done(sticker)
        }
    }

    func setAvatar(_ key: String) {
        guard key.fullMatch("a([1-9]|1[01])") else { return }
        commit { var x = $0; x.profile.avatar = key; x.profile.photo = nil; return x }
    }

    func saveProfileAbout(name: String, phone: String, email: String, city: String) {
        let oldCity = s.profile.city
        commit { var x = $0
            x.profile.name = name.trimmed.take(30); x.profile.phone = phone.trimmed.take(20); x.profile.email = email.trimmed.take(60); x.profile.city = city.trimmed.take(24)
            return x
        }
        if city.trimmed != oldCity {
            commit { var x = $0; x.profile.weatherAt = nil; return x } // a new city wins over an old location fix
            refreshWeather()
        }
    }

    // ---------- "Use my location" (web wx-locate, fuel-locate) ----------
    /// One location fix, then the place it's in (town and state), or a reason. Asks for location the first time.
    private func locate(_ done: @escaping (Double, Double, String, String) -> Void, fail: @escaping (String) -> Void) {
        if Location.shared.undetermined {
            Location.shared.ask { [weak self] in
                if Location.shared.allowed { self?.locate(done, fail: fail) } else { fail("Location is off. Allow it in iOS Settings, or add your city in Profile.") }
            }
            return
        }
        guard hasLocation else { fail("Location is off. Allow it, or add your city in Profile."); return }
        live.locating = true
        Location.shared.one { [weak self] l in
            guard let self else { return }
            guard let l else { self.live.locating = false; fail("Couldn’t get a fix. Try again outdoors, or add your city in Profile."); return }
            Task {
                let (place, state) = await Location.placeOf(l.coordinate.latitude, l.coordinate.longitude)
                self.live.locating = false
                done(l.coordinate.latitude, l.coordinate.longitude, place, state)
            }
        }
    }

    /// Weather where the phone is: kept until the profile city changes.
    func weatherHere() {
        locate({ [weak self] lat, lon, place, _ in
            self?.commit { var x = $0; x.profile.weatherAt = WeatherAt(lat: (lat * 1000).rounded() / 1000, lon: (lon * 1000).rounded() / 1000, place: place); return x }
            self?.refreshWeather()
        }, fail: { [weak self] in self?.toast($0) })
    }

    /// The state petrol rate where the phone is (India), used for every bike.
    func fuelHere() {
        locate({ [weak self] _, _, place, state in
            guard let self else { return }
            guard let hit = FuelPrices.lookup(state, place) else { self.toast("Couldn’t match your area to a state rate. Enter your pump price."); return }
            self.commit { var x = $0; x.profile.fuelArea = FuelArea(state: hit.state, place: place.isBlank ? hit.state : place, ts: nowMs()); return x }
            if let p = hit.price {
                self.commit { var x = $0; x.vehicles = x.vehicles.map { var v = $0; v.fuelPrice = p; return v }; return x }
                self.toast("Petrol in \(hit.state): \(self.s.country.cur)\(self.fmt().num(p, 2)) a litre.", log: "Petrol price found")
            } else { self.toast("No rate for \(hit.state) yet. Enter your pump price.", log: "No petrol price here") }
        }, fail: { [weak self] in self?.toast($0) })
    }

    func saveLicence(_ no: String, expiry: Int?) { commit { var x = $0; x.profile.licenceNo = no.trimmed.uppercased().take(20); x.profile.licenceExpiry = expiry; return x } }

    func saveMedical(blood: String, medical: String, iceName: String, icePhone: String) {
        commit { var x = $0
            x.profile.blood = Catalog.BLOOD_GROUPS.contains(blood) ? blood : ""
            x.profile.medical = medical.trimmed.take(240)
            x.profile.iceName = iceName.trimmed.take(30); x.profile.icePhone = icePhone.trimmed.take(20)
            return x
        }
    }

    // ---------- Vehicles ----------
    /// The current bike's Bluetooth display on or off, from Settings › Riding.
    func setDisplay(_ on: Bool) {
        buzz(6)
        let id = s.vehicle.id
        commit { $0.updateVehicle(id) { var v = $0; v.display = on; return v } }
    }

    /// Adds a vehicle (nil id) or edits one. Returns an error to show, or nil.
    @discardableResult
    func saveVehicle(_ id: String?, model: String, nickname: String, plate: String, odo: Double?, colour: String, photo: String?, display: Bool = true, photoSrc: String?) -> String? {
        guard let odo, odo >= 0, odo < 10_000_000 else { return "Add the odometer reading." }
        let m = Catalog.model(model).id
        let col = Catalog.COLOURS.first { $0.hex == colour }?.hex ?? Catalog.COLOURS[0].hex
        let nick = nickname.trimmed.take(20)
        let pl = plate.trimmed.uppercased().take(13)
        let src = (photo != nil && photoSrc != photo) ? photoSrc : nil
        if id == nil {
            var v = newVehicle(model: m, nickname: nick, plate: pl, odo: odo, colour: col)
            v.photo = photo; v.photoSrc = src; v.display = display
            commit { var x = $0; x.vehicles.append(v); x.active = v.id; return x }
            toast("Added to your garage.")
        } else {
            let was = s.vehicles.first { $0.id == id }
            commit { $0.updateVehicle(id) { var v = $0; v.model = m; v.nickname = nick; v.plate = pl; v.odo = (odo * 10).rounded() / 10; v.colour = col
                v.photo = photo; v.photoSrc = src; v.display = display; return v } }
            // The photo, sticker or original this bike no longer uses goes.
            for p in [was?.photo, was?.photoSrc].compactMap({ $0 }) where p != photo && p != src { Photos.delete(p) }
            toast("Saved.")
        }
        return nil
    }

    func deleteVehicle(_ id: String) {
        guard s.vehicles.count >= 2, let gone = s.vehicles.first(where: { $0.id == id }) else { return }
        let papers = s.glove.filter { $0.slot.hasPrefix("\(id):") }
        commit { st in var x = st; let rest = st.vehicles.filter { $0.id != id }; x.vehicles = rest; if st.active == id { x.active = rest[0].id }; x.glove.removeAll { $0.slot.hasPrefix("\(id):") }; return x }
        // Its pictures and papers go with it.
        for p in [gone.photo, gone.photoSrc, gone.parking?.photo].compactMap({ $0 }) { Photos.delete(p) }
        for d in papers { try? FileManager.default.removeItem(at: Self.docFile(d.slot)) }
        toast("Removed from your garage.")
    }

    // ---------- Backup ----------
    func backupData() -> Data { Vault.export(s) }

    /// Replaces everything with a backup. Returns false (and says why) when it isn't one.
    @discardableResult
    func restore(_ data: Data) -> Bool {
        do {
            let r = try Vault.import(data)
            simOff()
            commit { cur in var x = r; x.glove = cur.glove; return x }
            toast("Restored \(plural(r.vehicles.count, "bike", "bikes")) from your backup.")
            refreshWeather()
            return true
        } catch let e as Vault.NotABackup { toast(e.errorDescription ?? "That isn’t a backup."); return false } catch { toast("That isn’t a backup."); return false }
    }

    /// Wipes everything on this phone and returns to onboarding.
    func eraseAll() {
        wipeTraces()
        commit { s in var x = freshState(); x.settings = s.settings; return x }
        toast("Erased. Waylink starts fresh.")
    }

    /// Like a fresh install: data and every setting go.
    func resetAll() {
        wipeTraces()
        commit { _ in freshState() }
    }

    /// What the rider's data left outside the saved state: a ride under way, linked computers, pictures, papers,
    /// recent places and searches, logs.
    private func wipeTraces() {
        if realState != nil { setScenario(nil) } // a developer preview must not shield the real data
        simOff()
        stopRecording(keep: false); endNav()
        computers.map(\.linkId).forEach(unlinkComputer)
        wipeGlove()
        Photos.deleteAll()
        Share.clear()
        RideKeeper.wipe()
        for k in ["recentSearches", "reminders-told"] { UserDefaults.standard.removeObject(forKey: k) }
        let c = UNUserNotificationCenter.current()
        c.removeAllDeliveredNotifications(); c.removeAllPendingNotificationRequests()
        DiagLog.shared.discard()
        if let logs = try? DiagLog.folder() { try? FileManager.default.removeItem(at: logs) }
        live.linkLog = []; live.frames = []; live.toast = nil
    }

    // ---------- Linked computers (Waylink for desktop, relay/PROTOCOL.md) ----------
    private let client = LinkClient()
    private var pushTask: Task<Void, Never>?
    private var pollTask: Task<Void, Never>?
    private var syncing = false
    private var deviceName: String { UIDevice.current.name }

    private func saveComputers(_ f: ([Computer]) -> [Computer]) { computers = f(computers); ComputerStore.save(computers) }

    private var scanned: LinkCrypto.Qr?

    /// Reads a QR code. True when it is Waylink's; nothing is sent until the rider says yes (linkComputer).
    func scanLink(_ text: String) -> Bool {
        scanned = LinkCrypto.parseQr(text.trimmed)
        if scanned == nil { toast("That isn’t a Waylink code. Open Waylink on your computer to show one.") }
        return scanned != nil
    }

    /// Answers the scanned code from the computer's screen, once the rider has agreed.
    func linkComputer() {
        guard !linking, let qr = scanned else { return }
        scanned = nil
        linking = true
        let state = realState ?? s, name = deviceName
        Task {
            defer { linking = false }
            do {
                let c = try await client.pair(qr, deviceName: name)
                try await client.push(c, LinkSync.vault(state, 0, name))
                var c2 = c; c2.syncedAt = nowMs()
                saveComputers { $0.filter { $0.linkId != c.linkId } + [c2] }
                buzz(12, 60, 12); toast("Linked. Your garage shows on the computer in a moment.")
            } catch LinkClient.Failure.expired {
                toast("That code has expired or was used. Show a new one on the computer.")
            } catch { toast("Couldn’t link. Check your internet and try again.") }
        }
    }

    /// Unlinks one computer: it forgets the phone the next time it checks.
    func unlinkComputer(_ linkId: String) {
        guard let c = computers.first(where: { $0.linkId == linkId }) else { return }
        saveComputers { $0.filter { $0.linkId != linkId } }
        Task { try? await client.unlink(c) }
        toast("Computer unlinked.")
    }

    /// Uploads a few seconds after the last change, once per linked computer.
    private func schedulePush() {
        guard !computers.isEmpty, realState == nil else { return }
        pushTask?.cancel()
        pushTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard let self, !Task.isCancelled else { return }
            await self.pushAll()
        }
    }

    private func pushAll() async {
        let st = s, name = deviceName
        for c in computers {
            do {
                try await client.push(c, LinkSync.vault(st, c.ackSeq, name))
                saveComputers { $0.map { var x = $0; if x.linkId == c.linkId { x.syncedAt = nowMs() }; return x } }
            } catch LinkClient.Failure.gone { dropGone(c) } catch { /* offline: the next change or check tries again */ }
        }
    }

    private func dropGone(_ c: Computer) {
        saveComputers { $0.filter { $0.linkId != c.linkId } }
        toast("A computer was unlinked from Waylink for desktop.")
    }

    /// Pulls the changes made on each computer, applies them in order, saves, and uploads the result.
    func syncComputers() {
        guard !computers.isEmpty, realState == nil, !syncing else { return }
        syncing = true
        Task {
            defer { syncing = false }
            var any = false
            for c in computers {
                do {
                    let (ops, last) = try await client.pull(c)
                    if last <= c.ackSeq { continue }
                    if !ops.isEmpty { commit { s in ops.reduce(s) { LinkSync.apply($0, $1) } }; any = true }
                    saveComputers { $0.map { var x = $0; if x.linkId == c.linkId { x.ackSeq = last }; return x } }
                    guard let now = computers.first(where: { $0.linkId == c.linkId }) else { continue }
                    try await client.push(now, LinkSync.vault(s, last, deviceName))
                    try await client.ack(now, last)
                } catch LinkClient.Failure.gone { dropGone(c) } catch {}
            }
            if any { pushTask?.cancel(); await pushAll() }
        }
    }

    /// While the app is on screen: check now, then every 2 minutes.
    func onForeground(_ visible: Bool) {
        DiagLog.shared.note(visible ? "App on screen" : "App in background")
        pollTask?.cancel()
        if visible {
            Reminders.check(s)
            pollTask = Task { [weak self] in
                while !Task.isCancelled { self?.syncComputers(); try? await Task.sleep(nanoseconds: 120_000_000_000) }
            }
        }
    }

    // ---------- Weather ----------
    func refreshWeather() {
        let city = s.profile.city, at = s.profile.weatherAt
        if city.isBlank && at == nil { live.weather = .need; return }
        let lastData: Weather.Data? = { if case .ready(let d) = live.weather { return d }; if case .loading(let d) = live.weather { return d }; return nil }()
        live.weather = .loading(lastData)
        Task {
            let r = at != nil ? await Weather.fetchAt(at!.lat, at!.lon, place: at!.place) : await Weather.fetch(city)
            live.weather = r
        }
    }
}
