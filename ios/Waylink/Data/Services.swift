import AVFoundation
import CoreLocation
import CoreMotion
import Foundation
import MediaPlayer
import UIKit
import UserNotifications
import WaylinkCore

/// Hospitals and petrol pumps near the phone, from OpenStreetMap through the free Overpass API (no key), as on Android.
/// One query per tap, a small radius and result count; a second public server is tried if the first is busy.
/// Only a rough position (3 decimals, about 100 m) leaves the phone.
enum Nearby {
    enum Kind: String, CaseIterable {
        case fuel, hospital
        var title: String { self == .fuel ? "Petrol pumps" : "Hospitals" }
        var one: String { self == .fuel ? "petrol pump" : "hospital" }
        var search: String { one }
        var icon: String { self == .fuel ? "fuel" : "hospital" }
        static func of(_ key: String) -> Kind? { Kind(rawValue: key) }
    }

    struct Spot: Equatable, Hashable {
        let name, detail: String
        let lat, lng, meters: Double
        var phone: String? = nil
        var emergency = false
        var open24 = false
    }

    private static let SERVERS = ["https://overpass-api.de/api/interpreter", "https://overpass.private.coffee/api/interpreter"]
    private static let UA = "Waylink/1.0 (iOS; github.com/krishnaar21/Waylink)"
    private static var cache: [String: (Int, [Spot])] = [:]

    static func query(_ kind: Kind, _ lat: Double, _ lng: Double, _ radius: Int) -> String {
        let at = String(format: "%.3f,%.3f", lat, lng)
        let tags = kind == .fuel ? ["nwr[\"amenity\"=\"fuel\"](around:\(radius),\(at));"]
            : ["nwr[\"amenity\"=\"hospital\"](around:\(radius),\(at));", "nwr[\"amenity\"=\"clinic\"][\"emergency\"=\"yes\"](around:\(radius),\(at));"]
        return "[out:json][timeout:10];(" + tags.joined() + ");out center tags 60;"
    }

    /// Nearest first, at most 25. Overpass first; when both its servers fail, OpenStreetMap's own search (Nominatim).
    static func find(_ kind: Kind, _ lat: Double, _ lng: Double, radius: Int = 5000) async throws -> [Spot] {
        let ck = "\(kind.rawValue)@\(String(format: "%.2f,%.2f", lat, lng))/\(radius)"
        if let c = cache[ck], nowMs() - c.0 < 600_000 { return c.1 }
        let body = "data=" + (query(kind, lat, lng, radius).addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")
        var out: [Spot]? = nil
        var last: Error? = nil
        for server in SERVERS {
            do { out = try parse(kind, try await http(server, post: body), lat, lng); break } catch { last = error }
        }
        if out == nil { out = try? await nominatim(kind, lat, lng, radius) }
        guard let res = out else { throw last ?? URLError(.cannotConnectToHost) }
        cache[ck] = (nowMs(), res)
        return res
    }

    static func http(_ url: String, post: String? = nil) async throws -> Data {
        guard let u = URL(string: url) else { throw URLError(.badURL) }
        var r = URLRequest(url: u, timeoutInterval: 14)
        r.setValue(UA, forHTTPHeaderField: "User-Agent"); r.setValue("application/json", forHTTPHeaderField: "Accept")
        if let post {
            r.httpMethod = "POST"
            r.setValue("application/x-www-form-urlencoded; charset=UTF-8", forHTTPHeaderField: "Content-Type")
            r.httpBody = post.data(using: .utf8)
        }
        let (d, resp) = try await URLSession.shared.data(for: r)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return d
    }

    private static func nominatim(_ kind: Kind, _ lat: Double, _ lng: Double, _ radius: Int) async throws -> [Spot] {
        let dLat = Double(radius) / 111_000.0
        let dLng = Double(radius) / (111_000.0 * max(cos(lat * .pi / 180), 0.2))
        let box = String(format: "%.4f,%.4f,%.4f,%.4f", lng - dLng, lat + dLat, lng + dLng, lat - dLat)
        let word = kind == .fuel ? "fuel" : "hospital"
        let d = try await http("https://nominatim.openstreetmap.org/search?format=jsonv2&extratags=1&namedetails=1&accept-language=en&limit=30&bounded=1&viewbox=\(box)&q=\(word)")
        guard let arr = try JSONSerialization.jsonObject(with: d) as? [[String: Any]] else { return [] }
        let want = kind == .fuel ? ["fuel"] : ["hospital", "clinic"]
        var els: [[String: Any]] = []
        for o in arr {
            guard o["category"] as? String == "amenity", want.contains(o["type"] as? String ?? "") else { continue }
            var tags = o["extratags"] as? [String: Any] ?? [:]
            let n = o["namedetails"] as? [String: Any]
            let name = ((n?["name:en"] as? String).flatMap { $0.isEmpty ? nil : $0 }) ?? ((n?["name"] as? String).flatMap { $0.isEmpty ? nil : $0 }) ?? (o["name"] as? String ?? "")
            if !name.isBlank { tags["name"] = name }
            guard let la = Double(o["lat"] as? String ?? ""), let ln = Double(o["lon"] as? String ?? "") else { continue }
            els.append(["lat": la, "lon": ln, "tags": tags])
        }
        let data = try JSONSerialization.data(withJSONObject: ["elements": els])
        return try parse(kind, data, lat, lng)
    }

    static func parse(_ kind: Kind, _ json: Data, _ lat: Double, _ lng: Double) throws -> [Spot] {
        guard let j = try JSONSerialization.jsonObject(with: json) as? [String: Any], let els = j["elements"] as? [[String: Any]] else { return [] }
        var out: [Spot] = []
        for e in els {
            let c = e["center"] as? [String: Any]
            guard let la = (c?["lat"] ?? e["lat"]) as? Double, let ln = (c?["lon"] ?? e["lon"]) as? Double else { continue }
            let t = e["tags"] as? [String: Any] ?? [:]
            func s(_ k: String) -> String? { let v = (t[k] as? String)?.trimmed ?? ""; return v.isEmpty ? nil : v }
            let brand = s("brand") ?? s("operator")
            let name = s("name:en") ?? s("name") ?? brand ?? (kind == .fuel ? "Petrol pump" : "Hospital")
            let open24 = s("opening_hours") == "24/7"
            let emergency = s("emergency") == "yes"
            let area = s("addr:suburb") ?? s("addr:street") ?? s("addr:city")
            let detail = [brand.flatMap { name.localizedCaseInsensitiveContains($0) ? nil : $0 }, open24 ? "Open 24 hours" : nil,
                          kind == .hospital && emergency ? "Emergency" : nil, area].compactMap { $0 }.joined(separator: " · ")
            let phone = (s("phone") ?? s("contact:phone")).map { String($0.split(separator: ";").first ?? "").trimmed.filter { $0.isNumber || $0 == "+" } }.flatMap { $0.count >= 6 ? $0 : nil }
            out.append(Spot(name: name.take(60), detail: detail.take(90), lat: la, lng: ln, meters: haversine([lat, lng], [la, ln]), phone: phone, emergency: emergency, open24: open24))
        }
        var seen = Set<String>()
        return out.sorted { $0.meters < $1.meters }.filter { seen.insert("\($0.name.lowercased())@\(($0.lat * 500).rounded()),\(($0.lng * 500).rounded())").inserted }.prefix(25).map { $0 }
    }
}

/// Place suggestions while typing an address: Photon (komoot's free OpenStreetMap search) and Apple's geocoder at once.
enum PlaceSearch {
    struct Hit: Equatable, Hashable {
        let title, detail: String
        let lat, lng: Double
        var label: String { detail.isEmpty ? title : "\(title), \(detail)" }
    }
    struct Result { let hits: [Hit]; let failed: Bool }

    static func search(_ query: String, near: (Double, Double)? = nil) async -> Result {
        let q = query.trimmed.take(100)
        guard q.count >= 3 else { return Result(hits: [], failed: false) }
        let here = near ?? Location.shared.lastFix
        async let a: [Hit]? = try? photon(q, here)
        async let b: [Hit]? = try? geocoder(q)
        let pa = await a, pb = await b
        var all: [Hit] = []
        var keys = Set<String>()
        for h in (pa ?? []) + (pb ?? []) {
            let dupe = all.contains { $0.title.caseInsensitiveCompare(h.title) == .orderedSame && abs($0.lat - h.lat) < 0.0015 && abs($0.lng - h.lng) < 0.0015 }
            if !dupe && keys.insert("\(h.title)|\(h.detail)".lowercased()).inserted { all.append(h) }
        }
        return Result(hits: Array(all.prefix(6)), failed: all.isEmpty && pa == nil && pb == nil)
    }

    /// The spot in a pasted link or coordinates. A short Maps link is followed to the full one, which carries the coordinates.
    static func spotFrom(_ text: String) async -> (Double, Double)? {
        if let p = GeoLink.parse(text) { return p }
        guard GeoLink.isShortLink(text), let u = URL(string: text.trimmed) else { return nil }
        var r = URLRequest(url: u, timeoutInterval: 6)
        r.setValue("Waylink-iOS", forHTTPHeaderField: "User-Agent")
        guard let (d, resp) = try? await URLSession.shared.data(for: r) else { return nil }
        if let final = resp.url?.absoluteString, let p = GeoLink.parse(final.removingPercentEncoding ?? final) { return p }
        let page = String(decoding: d.prefix(300_000), as: UTF8.self)
        if let m = page.range(of: "!3d-?\\d+\\.\\d+!4d-?\\d+\\.\\d+|@-?\\d+\\.\\d+,-?\\d+\\.\\d+", options: .regularExpression) { return GeoLink.parse(String(page[m])) }
        return nil
    }

    private static func photon(_ q: String, _ here: (Double, Double)?) async throws -> [Hit] {
        let near = here.map { String(format: "&lat=%.3f&lon=%.3f", $0.0, $0.1) } ?? ""
        let d = try await Nearby.http("https://photon.komoot.io/api/?limit=6&lang=en&q=" + (q.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "") + near)
        return parsePhoton(d)
    }

    static func parsePhoton(_ json: Data) -> [Hit] {
        guard let j = try? JSONSerialization.jsonObject(with: json) as? [String: Any], let feats = j["features"] as? [[String: Any]] else { return [] }
        var out: [Hit] = []
        var keys = Set<String>()
        for f in feats {
            guard let xy = (f["geometry"] as? [String: Any])?["coordinates"] as? [Double], xy.count >= 2 else { continue }
            let lng = xy[0], lat = xy[1]
            guard (-90...90).contains(lat), (-180...180).contains(lng), let p = f["properties"] as? [String: Any] else { continue }
            func s(_ k: String) -> String? { let v = ((p[k] as? String) ?? (p[k] as? NSNumber)?.stringValue ?? "").trimmed; return v.isEmpty || v == "null" ? nil : v }
            let street = [s("street"), s("housenumber")].compactMap { $0 }.joined(separator: " ")
            guard let title = s("name") ?? (street.isEmpty ? nil : street) else { continue }
            var parts: [String] = []
            for x in [s("name") != nil && !street.isEmpty ? street : nil, s("district"), s("city") ?? s("county"), s("state")].compactMap({ $0 }) where x != title && !parts.contains(x) { parts.append(x) }
            let detail = parts.joined(separator: ", ")
            if keys.insert("\(title)|\(detail)".lowercased()).inserted { out.append(Hit(title: title.take(60), detail: detail.take(90), lat: lat, lng: lng)) }
        }
        return Array(out.prefix(5))
    }

    private static func geocoder(_ q: String) async throws -> [Hit] {
        let marks = try await CLGeocoder().geocodeAddressString(q)
        return marks.prefix(5).compactMap { m in
            guard let loc = m.location else { return nil }
            let title = m.name.flatMap { $0.allSatisfy(\.isNumber) ? nil : $0 } ?? m.thoroughfare ?? m.locality ?? q
            var parts: [String] = []
            for x in [m.subLocality, m.locality, m.administrativeArea].compactMap({ $0 }) where x != title && !parts.contains(x) { parts.append(x) }
            return Hit(title: title.take(60), detail: parts.joined(separator: ", ").take(90), lat: loc.coordinate.latitude, lng: loc.coordinate.longitude)
        }
    }
}

/// GPS: continuous fixes while a ride records, and one-off fixes for parking, weather and fuel rates.
final class Location: NSObject, CLLocationManagerDelegate {
    static let shared = Location()
    private let lm = CLLocationManager()
    var onFix: ((CLLocation) -> Void)?
    /// Everyone waiting for iOS's answer on location. A list, so the weather card, pumps nearby and the rest can all
    /// wait at once without one taking the others' place.
    private var waiters: [() -> Void] = []
    private var once: [(CLLocation?) -> Void] = []
    private(set) var watching = false

    override init() {
        super.init()
        lm.delegate = self
        lm.desiredAccuracy = kCLLocationAccuracyBest
        lm.activityType = .automotiveNavigation
        // Swiping Waylink away ends its location use: no blue arrow in the Dynamic Island after the app is closed
        // (Krishna, 12-21). A background session left open would keep it there, and taps on it reopen the app.
        NotificationCenter.default.addObserver(forName: UIApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            self?.shutDown()
        }
    }

    /// Everything off, whatever state it was in: updates, background permission and the background session.
    func shutDown() {
        lm.stopUpdatingLocation()
        lm.allowsBackgroundLocationUpdates = false
        lm.showsBackgroundLocationIndicator = false
        (session as? CLBackgroundActivitySession)?.invalidate(); session = nil
        watching = false
    }

    var status: CLAuthorizationStatus { lm.authorizationStatus }
    var allowed: Bool { status == .authorizedWhenInUse || status == .authorizedAlways }
    var undetermined: Bool { status == .notDetermined }
    var lastFix: (Double, Double)? { lm.location.map { ($0.coordinate.latitude, $0.coordinate.longitude) } }
    var lastLocation: CLLocation? { lm.location }

    func request() { lm.requestWhenInUseAuthorization() }

    /// Runs [then] once iOS has an answer, allowed or not, asking first if the rider hasn't been asked yet.
    func ask(_ then: @escaping () -> Void) {
        if !undetermined { then(); return }
        waiters.append(then)
        lm.requestWhenInUseAuthorization()
    }

    /// Tells iOS a ride is on, so the GPS (and with it the turns to the bike) keeps going with the phone locked in a
    /// pocket, on "While using the app" permission too. Shows the blue location pill.
    private var session: AnyObject?

    func start() {
        guard allowed else { return }
        keepAwake()
        if watching { return }
        lm.startUpdatingLocation()
        watching = true
    }

    /// The GPS went quiet on a ride: stop and start it, keeping the background session.
    func restart() {
        guard watching else { return }
        lm.stopUpdatingLocation()
        keepAwake()
    }

    /// Sets everything the screen-off GPS needs again; safe to call while it already runs.
    func keepAwake() {
        lm.allowsBackgroundLocationUpdates = true
        lm.showsBackgroundLocationIndicator = true
        lm.pausesLocationUpdatesAutomatically = false
        lm.distanceFilter = kCLDistanceFilterNone
        lm.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        if session == nil { session = CLBackgroundActivitySession() }
        if watching { lm.startUpdatingLocation() }
    }

    func stop() {
        guard watching else { return }
        lm.stopUpdatingLocation()
        lm.allowsBackgroundLocationUpdates = false
        (session as? CLBackgroundActivitySession)?.invalidate(); session = nil
        lm.desiredAccuracy = kCLLocationAccuracyBest
        watching = false
    }

    /// One fix; nil after 12 s without one. [fresh] asks iOS for a new one rather than taking one up to 10 minutes old.
    func one(fresh: Bool = false, _ done: @escaping (CLLocation?) -> Void) {
        if let l = lm.location, -l.timestamp.timeIntervalSinceNow < (fresh ? 5 : 600) { done(l); return }
        once.append(done)
        lm.requestLocation()
        DispatchQueue.main.asyncAfter(deadline: .now() + 12) { [weak self] in self?.finishOnce(nil) }
    }

    private func finishOnce(_ l: CLLocation?) {
        let list = once; once = []
        list.forEach { $0(l ?? self.lm.location) }
    }

    func locationManager(_ m: CLLocationManager, didUpdateLocations ls: [CLLocation]) {
        guard let l = ls.last else { return }
        if !once.isEmpty { finishOnce(l) }
        if watching { onFix?(l) }
    }

    func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in DiagLog.shared.note("Location error: \(error.localizedDescription)") }
        if !once.isEmpty, (error as? CLError)?.code != .locationUnknown { finishOnce(nil) }
    }

    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        // iOS also calls this as the manager starts, before any answer; keep waiting then.
        guard !undetermined else { return }
        let w = waiters; waiters = []
        w.forEach { $0() }
        NotificationCenter.default.post(name: .waylinkLocationAuth, object: nil)
    }

    /// Town and state for a fix, from Apple's geocoder, else OpenStreetMap as on the web (coordinates rounded to ~100 m).
    static func placeOf(_ lat: Double, _ lon: Double) async -> (String, String) {
        if let m = try? await CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: lat, longitude: lon)).first {
            return (m.locality ?? m.subAdministrativeArea ?? m.administrativeArea ?? "", m.administrativeArea ?? "")
        }
        let url = String(format: "https://nominatim.openstreetmap.org/reverse?format=jsonv2&zoom=10&accept-language=en&lat=%.3f&lon=%.3f", lat, lon)
        guard let d = try? await Nearby.http(url), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let a = j["address"] as? [String: Any] else { return ("", "") }
        let place = ["city", "town", "village", "state_district", "county"].lazy.compactMap { (a[$0] as? String).flatMap { $0.isBlank ? nil : $0 } }.first ?? ""
        return (place, a["state"] as? String ?? "")
    }

    /// The street for a spot ("12th Main, Indiranagar"), or nil offline.
    static func streetOf(_ lat: Double, _ lng: Double) async -> String? {
        guard let m = try? await CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: lat, longitude: lng)).first else { return nil }
        var parts: [String] = []
        for x in [m.thoroughfare ?? m.name, m.subLocality ?? m.locality].compactMap({ $0 }) where !parts.contains(x) { parts.append(x) }
        let s = parts.joined(separator: ", ")
        return s.isBlank ? nil : s
    }
}

/// Phone reminders for reserve fuel, service due and papers expiring, checked each time the app opens.
/// Each piece of news is told once: its key is kept until the news changes. Nothing leaves the phone.
enum Reminders {
    static func check(_ s: AppState) {
        guard s.onboarded, !s.sample, s.settings.reminders else { return }
        let due = dueReminders(s)
        let d = UserDefaults.standard
        let told = Set(d.stringArray(forKey: "reminders-told") ?? [])
        let now = Set(due.map(\.key))
        UNUserNotificationCenter.current().getNotificationSettings { st in
            guard st.authorizationStatus == .authorized || st.authorizationStatus == .provisional else {
                d.set(Array(told.intersection(now)), forKey: "reminders-told"); return
            }
            for r in due where !told.contains(r.key) {
                let c = UNMutableNotificationContent()
                c.title = r.title; c.body = r.text; c.sound = .default
                // One slot per kind and item, so a newer piece of news replaces the older one.
                let slot = r.key.components(separatedBy: ":").dropLast().joined(separator: ":")
                UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: slot.isEmpty ? r.key : slot, content: c, trigger: nil))
            }
            d.set(Array(now), forKey: "reminders-told")
        }
    }

    static func ask(_ done: @escaping (Bool) -> Void) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { ok, _ in DispatchQueue.main.async { done(ok) } }
    }
}

/// Listens to the accelerometer while a ride is on and crash detection is switched on, and calls [onCrash] when
/// CrashLogic confirms one. GPS speed comes in through speed(). Nothing is recorded or sent anywhere.
final class CrashWatch {
    private let mm = CMMotionManager()
    private let logic = CrashLogic()
    private let onCrash: () -> Void
    private(set) var running = false

    init(onCrash: @escaping () -> Void) { self.onCrash = onCrash }

    func start() {
        guard !running, mm.isAccelerometerAvailable else { return }
        mm.accelerometerUpdateInterval = 0.05 // about 20 readings a second
        logic.reset()
        mm.startAccelerometerUpdates(to: .main) { [weak self] d, _ in
            guard let self, let a = d?.acceleration else { return }
            let g = (a.x * a.x + a.y * a.y + a.z * a.z).squareRoot()
            if self.logic.accel(nowMs(), g) { self.onCrash() }
        }
        running = true
    }

    func stop() { if running { mm.stopAccelerometerUpdates(); running = false } }
    func speed(_ kmh: Double) { logic.speed(nowMs(), kmh) }
}

/// The phone's own state for the cluster's status line. iOS gives no signal strength to apps, so it reads full.
enum PhoneStatus {
    struct Now { let battery: Int?; let bars: Int?; let volume: Int; let model: String }

    /// The last level iOS gave. It answers -1 for a moment after monitoring starts, which showed as no battery.
    nonisolated(unsafe) private static var known: Int?

    /// Call once at launch, so the level is ready before the first screen or bike asks.
    static func start() { UIDevice.current.isBatteryMonitoringEnabled = true; _ = read() }

    static func read() -> Now {
        if !UIDevice.current.isBatteryMonitoringEnabled { UIDevice.current.isBatteryMonitoringEnabled = true }
        let lvl = UIDevice.current.batteryLevel
        if lvl >= 0 { known = Int((lvl * 100).rounded()) }
        let battery = known
        let volume = Int((AVAudioSessionVolume.output * 15).rounded())
        return Now(battery: battery, bars: nil, volume: volume, model: "iPhone")
    }

    /// Play/pause or next track. iOS lets apps drive only the Music app's player, so that is what the handlebar controls.
    static func media(next: Bool) {
        let p = MPMusicPlayerController.systemMusicPlayer
        if next { p.skipToNextItem() } else if p.playbackState == .playing { p.pause() } else { p.play() }
    }

    static func musicActive() -> Bool { MPMusicPlayerController.systemMusicPlayer.playbackState == .playing }
}

enum AVAudioSessionVolume { static var output: Float { AVAudioSession.sharedInstance().outputVolume } }

/// A short vibration on toggles and events, like the web app's buzz().
enum Haptics {
    static func buzz(_ ms: [Int] = []) {
        let total = ms.isEmpty ? 8 : ms.enumerated().filter { $0.offset % 2 == 0 }.map(\.element).reduce(0, +)
        if ms.count > 1 {
            // A pattern (on, off, on…): play each "on" as a firm tap after its gap.
            var t = 0.0
            for (i, v) in ms.enumerated() {
                if i % 2 == 0 { DispatchQueue.main.asyncAfter(deadline: .now() + t) { UIImpactFeedbackGenerator(style: v >= 100 ? .heavy : .medium).impactOccurred() } }
                t += Double(v) / 1000
            }
        } else {
            UIImpactFeedbackGenerator(style: total >= 15 ? .medium : .light).impactOccurred()
        }
    }
}

extension Notification.Name { static let waylinkLocationAuth = Notification.Name("waylink-location-auth") }
