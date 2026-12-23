import Foundation

/// Sample data, clearly labelled in the app and erasable from Settings. Same garage as the web app's seedSample():
/// "Daily" (Pulsar NS200) and "Tourer" (Dominar 400), riding around Bengaluru.
public enum Sample {
    public static func seed(_ s: AppState, now: Int = nowMs(), zone: TimeZone = .current) -> AppState {
        func d(_ n: Int) -> Int { now - n * DAY_MS }
        let price = 102.9
        let blr = (12.9716, 77.5946)
        var profile = s.profile
        profile.name = s.profile.name.ifBlank("Arjun"); profile.phone = "+91 98450 12345"; profile.email = "arjun.rao@example.in"
        profile.city = "Bengaluru"; profile.country = "IN"; profile.licenceNo = "KA05 20190012345"
        profile.licenceExpiry = LocalDay.today(zone).withMonth(3).withDay(14).plusYears(9).startMs(zone)
        profile.blood = "B+"; profile.medical = "No known allergies"; profile.iceName = "Amma"; profile.icePhone = "+91 98860 55443"; profile.since = d(410)

        func fuel(_ rows: [(Int, Double, Double, Bool)]) -> [FuelEntry] {
            rows.map { dd, odo, l, full in FuelEntry(ts: now + dd * DAY_MS, odo: odo, litres: l, cost: Double((l * price).roundL), full: full) }
        }
        // Today at 19:02, relative to now, so rides land on sensible hours.
        let t0 = LocalDay.today(zone).atMs(19, 2, zone) - now
        func mk(_ n: Int, _ off: Int, _ km: Double, _ min: Int, _ top: Double, _ seed: Int, _ title: String? = nil, _ start: (Double, Double) = blr) -> Trip {
            let st = now + off
            return Trip(n: n, start: st, end: st + min * 60_000, km: km, sec: Double(min) * 60, top: top, avg: km / (Double(min) / 60),
                        title: title ?? tripTitle(st, zone), pts: squiggle(start, km, seed, st, min))
        }
        let m = 60_000, day = DAY_MS

        var a = newVehicle(model: "ns200", nickname: "Daily", plate: "KA 05 MX 2481", odo: 12261, colour: "#B3261E", now: now)
        a.addedAt = d(400)
        a.tripA = TripMeter(km: 84.6, since: d(5)); a.tripB = TripMeter(km: 462.3, since: d(24))
        a.fuel = fuel([(-63, 10474, 11.2, true), (-56, 10795, 11.18, true), (-49, 11113, 11.52, true), (-35, 11441, 11.12, true),
                       (-28, 11552, 3.0, false), (-21, 11764, 7.98, true), (-11, 11995, 7.8, true), (-5, 12176, 6.07, true)])
        a.fuelPrice = price
        a.service = [
            ServiceItem(kind: "chain", name: "Chain clean & lube", icon: "chain", everyKm: 500, everyDays: 0, lastKm: 11655, lastDate: d(19)),
            ServiceItem(kind: "brakes", name: "Brake pads check", icon: "brake", everyKm: 5000, everyDays: 182, lastKm: 8402, lastDate: d(166)),
            ServiceItem(kind: "oil", name: "Engine oil", icon: "drop", everyKm: 3000, everyDays: 182, lastKm: 9874, lastDate: d(102)),
            ServiceItem(kind: "tyres", name: "Tyre pressure", icon: "gauge", everyKm: 0, everyDays: 14, lastKm: 12010, lastDate: d(4)),
            ServiceItem(kind: "service", name: "Periodic service", icon: "wrench", everyKm: 5000, everyDays: 365, lastKm: 10020, lastDate: d(120), milestone: true, targetKm: 15000),
            ServiceItem(kind: "air", name: "Air filter", icon: "wind", everyKm: 10000, everyDays: 365, lastKm: 10020, lastDate: d(120)),
        ]
        a.records = [
            ServiceRecord(date: d(120), odo: 10020, title: "3rd paid service", workshop: "Sri Ganesh Bajaj, Jayanagar", cost: 2850, notes: "Oil and oil filter, air filter, chain adjusted"),
            ServiceRecord(date: d(300), odo: 5040, title: "2nd service", workshop: "Sri Ganesh Bajaj, Jayanagar", cost: 1980, notes: "Oil and filter, brake fluid top-up"),
        ]
        a.checklist = [
            ChecklistItem(text: "Horn sounds weak in the rain"),
            ChecklistItem(text: "Ask for the chain-sprocket kit price"),
            ChecklistItem(text: "Replace the left mirror boot", done: true),
        ]
        a.trips = [
            mk(16, t0 - 1 * day, 10.0, 24, 62, 1, "Office to home"), mk(15, t0 - 2 * day - 38 * m, 10.0, 26, 61, 1, "Office to home"),
            mk(14, t0 - 2 * day - 610 * m, 9.5, 31, 58, 2, "Home to office"), mk(13, t0 - 3 * day - 25 * m, 31.4, 52, 88, 3, "Kanakapura Road loop"),
            mk(12, t0 - 4 * day - 640 * m, 9.7, 29, 57, 2, "Home to office"), mk(11, t0 - 5 * day, 10.2, 25, 60, 1, "Office to home"),
            mk(10, t0 - 7 * day - 300 * m, 121.6, 168, 104, 4, "Nandi Hills sunrise"), mk(9, t0 - 10 * day, 9.9, 27, 59, 1, "Office to home"),
            mk(8, t0 - 12 * day - 610 * m, 9.4, 30, 55, 2, "Home to office"), mk(7, t0 - 14 * day, 48.0, 81, 96, 5, "Bannerghatta Road run"),
            mk(6, t0 - 17 * day, 10.1, 25, 61, 1, "Office to home"), mk(5, t0 - 19 * day - 610 * m, 9.6, 30, 57, 2, "Home to office"),
            mk(4, t0 - 21 * day, 22.3, 44, 79, 3), mk(3, t0 - 23 * day, 10.0, 24, 63, 1, "Office to home"),
            mk(2, t0 - 26 * day, 41.7, 70, 92, 5, "Hosur Road errands"), mk(1, t0 - 33 * day, 18.2, 40, 74, 3),
        ].sorted { $0.start > $1.start }
        a.rideNo = 16

        var b = newVehicle(model: "dominar400", nickname: "Tourer", plate: "KA 03 NB 7719", odo: 8420, colour: "#2F4F3E", now: now)
        b.addedAt = d(220)
        b.tripA = TripMeter(km: 268.4, since: d(12)); b.tripB = TripMeter(km: 1140.2, since: d(60))
        b.fuel = fuel([(-40, 7480, 12.6, true), (-26, 7840, 13.0, true), (-12, 8195, 12.4, true), (-4, 8395, 7.1, true)])
        b.fuelPrice = price
        b.service = defaultServiceItems(8420, now: now).map { it in
            var c = it
            c.lastKm = it.kind == "chain" ? 8120 : it.kind == "tyres" ? 8395 : 6050
            c.lastDate = it.kind == "tyres" ? d(9) : it.kind == "chain" ? d(10) : d(88)
            c.targetKm = it.milestone ? 10000 : it.targetKm
            return c
        }
        b.records = [ServiceRecord(date: d(88), odo: 6050, title: "2nd service", workshop: "Bajaj Probiking, Indiranagar", cost: 3420, notes: "Oil, coolant check, chain set")]
        b.trips = [
            mk(3, t0 - 12 * day - 700 * m, 268.4, 330, 118, 6, "Coorg weekend, day 1", (12.95, 77.4)),
            mk(2, t0 - 11 * day - 200 * m, 271.0, 345, 121, 7, "Coorg weekend, day 2", (12.4, 75.8)),
            mk(1, t0 - 30 * day - 500 * m, 64.2, 96, 102, 4, "Nandi Hills with the gang"),
        ]
        b.rideNo = 3

        var out = s
        out.sample = true; out.onboarded = true; out.profile = profile; out.vehicles = [a, b]; out.active = a.id
        out.alerts = Alerts(missed: [NamedEvent(name: "Rohan", ts: now - 3_600_000), NamedEvent(name: "Rohan", ts: now - 3_000_000)], sent: 6,
                            log: [LogEvent(kind: "missed", name: "Rohan", ts: now - 3_000_000), LogEvent(kind: "missed", name: "Rohan", ts: now - 3_600_000),
                                  LogEvent(kind: "wa", name: "Priya", ts: now - 2 * 3_600_000), LogEvent(kind: "call", name: "Amma", ts: now - DAY_MS)])
        return out
    }

    /// A wandering GPS track, the same pseudo-random walk as the web app.
    static func squiggle(_ start: (Double, Double), _ km: Double, _ seed: Int, _ startTs: Int, _ min: Int) -> [[Double]] {
        var r = seed * 9301 + 49297
        func rnd() -> Double { r = (r * 9301 + 49297) % 233280; return Double(r) / 233280.0 }
        let n = 40
        var pts: [[Double]] = []
        var a = rnd() * .pi * 2
        var lat = start.0, lng = start.1
        let step = km / Double(n) / 111
        for i in 0...n {
            pts.append([round6(lat), round6(lng), Double((Double(startTs) + Double(i) / Double(n) * Double(min) * 60_000).roundL)])
            a += (rnd() - 0.5) * 0.9
            lat += cos(a) * step
            lng += sin(a) * step
        }
        return pts
    }

    private static func round6(_ x: Double) -> Double { Double((x * 1e6).roundL) / 1e6 }
}

/// Developer preview states: "empty" is a brand-new rider; "edge" has long names, huge and tiny numbers and
/// everything due at once. Built fresh each time and never saved.
public func scenarioState(_ kind: String, _ base: AppState, now: Int = nowMs()) -> AppState {
    let day = DAY_MS
    var f = freshState(now: now); f.onboarded = true; f.settings = base.settings
    if kind == "empty" { f.profile.name = ""; return f }
    if kind == "demo" { return demoState(f, now: now) }
    var profile = f.profile
    profile.name = "Venkataraghavan Subramaniam"; profile.city = "Thiruvananthapuram"; profile.blood = "AB−"
    profile.medical = "Allergic to penicillin, sulfa drugs and bee stings. Carries an EpiPen in the left jacket pocket."
    profile.iceName = "Lakshmi Narayanan (Amma)"; profile.icePhone = "+91 98450 00000"; profile.licenceNo = "KA05 20190012345"; profile.licenceExpiry = now - 3 * day
    var v = newVehicle(model: "dominar400", nickname: "Long-distance tourer", plate: "22 BH 1234 AA", odo: 199999.9, colour: "#E9E6DF", now: now)
    v.tripA = TripMeter(km: 9999.9, since: now - 400 * day); v.tripB = TripMeter(km: 0, since: now)
    v.fuel = edgeFuel(now) + [
        FuelEntry(ts: now - 40 * day, odo: 199400, litres: 13.0, cost: 1338, full: true),
        FuelEntry(ts: now - 30 * day, odo: 199402, litres: 0.4, cost: 41, full: false),
        FuelEntry(ts: now - 20 * day, odo: 199760, litres: 12.6, cost: 99999, full: true),
        FuelEntry(ts: now - 2 * day, odo: 199995, litres: 1.1, cost: 113, full: false),
    ]
    v.service = defaultServiceItems(150000, now: now - 900 * day) + [ServiceItem(kind: "custom", name: "Steering bearings and swingarm re-grease", icon: "wrench", everyKm: 1, everyDays: 1, lastKm: 0, lastDate: now - 999 * day)]
    var recs: [ServiceRecord] = [ServiceRecord(date: now - 10 * day, odo: 199900, title: "Engine rebuild after a long Western Ghats road trip", workshop: "Sri Venkateshwara Motorcycle Works", cost: 1234567)]
    for i in 0..<24 {
        let date: Int = now - (40 + i * 30) * day
        let odo: Double = 199000 - Double(i) * 6000
        let title: String = i % 5 == 0 ? "Full service, chain-sprocket kit, brake pads front and rear, coolant flush" : "Service \(24 - i)"
        let shop: String = i % 3 == 0 ? "Sri Venkateshwara Motorcycle Works and Spares, Kunnumpuram" : "Bajaj Probiking"
        let cost: Double = 1850 + Double(i) * 1375
        recs.append(ServiceRecord(date: date, odo: odo, title: title, workshop: shop, cost: cost))
    }
    v.records = recs
    v.checklist = (0..<6).map { i in ChecklistItem(text: i == 0 ? "A very long mechanic note that keeps going to check how the list wraps on small screens without breaking the layout" : "Item \(i + 1)", done: i % 2 == 0) }
    v.trips = edgeTrips(now)
    v.rideNo = 9999; v.parking = Parking(lat: 34.1526, lng: 77.5771, ts: now - 40 * day)
    var v2 = newVehicle(model: "ns200", nickname: "Grandfather's old commuter that still starts first kick", plate: "TN 09 BZ 9999", odo: 1_234_567.8, colour: "#B3261E", now: now)
    v2.trips = edgeTrips(now, 120, 3); v2.rideNo = 120; v2.tripA = TripMeter(km: 12345.6, since: now - 90 * day)
    let v3 = newVehicle(model: "dominar400", nickname: "", plate: "", odo: 0, now: now)
    f.profile = profile; f.vehicles = [v, v2, v3]; f.active = v.id
    f.alerts = Alerts(missed: (0..<128).map { i in NamedEvent(name: i == 127 ? "Dr. Venkataraghavan Subramaniam" : "Rohan", ts: now - i * 60_000) },
                      wa: (0..<12).map { _ in NamedEvent(name: "Priya 🌸", ts: now) }, sent: 99999)
    return f
}

private func edgeTrips(_ now: Int, _ count: Int = 420, _ seed: Int = 1) -> [Trip] {
    let day = DAY_MS
    var r = seed * 7919 + 104729
    func rnd() -> Double { r = (r * 9301 + 49297) % 233280; return Double(r) / 233280.0 }
    let titles = ["Office to home", "Home to office", "Bengaluru to Leh in one go, a ride with a title long enough to wrap twice",
                  "Nandi Hills sunrise", "Western Ghats loop via Agumbe, Sringeri and Kudremukh", "A", "Chai run"]
    var out: [Trip] = []
    var t = now - 3_600_000
    for i in 0..<count {
        let x = rnd()
        let km: Double = i == 0 ? 0.1 : x < 0.55 ? 2 + rnd() * 20 : x < 0.85 ? 25 + rnd() * 180 : x < 0.97 ? 250 + rnd() * 900 : 1500 + rnd() * 2600
        let avg = 18 + rnd() * 60
        let sec = max(km / avg * 3600, 60)
        let title = i < titles.count ? titles[i] : titles[Int(rnd() * Double(titles.count))]
        out.append(Trip(n: count - i + (seed == 1 ? 9579 : 0), start: t, end: t + Int(sec * 1000), km: Double((km * 10).roundL) / 10, sec: sec,
                        top: Double((avg * (1.3 + rnd() * 0.9)).roundL), avg: avg, title: title,
                        pts: i < 40 ? Sample.squiggle((12.97, 77.59), min(km, 400), i + 1, t, max(Int(sec / 60), 1)) : []))
        t -= Int((0.2 + rnd() * 2.6) * Double(day)) + (rnd() < 0.03 ? 30 * day : 0)
    }
    return out
}

private func edgeFuel(_ now: Int) -> [FuelEntry] {
    let day = DAY_MS
    return (0..<60).map { i in
        let litres = [13.0, 12.62, 0.4, 9.87, 11.5][i % 5]
        return FuelEntry(ts: now - (45 + i * 6) * day, odo: 199300 - Double(i) * 330, litres: litres, cost: Double((litres * (98.4 + Double(i) * 0.35)).roundL), full: i % 5 != 2)
    }
}

/// Demo data for trying every screen: the sample garage plus saved places, papers (insurance ending soon), parking,
/// WhatsApp alerts and a richer alert log. Preview only, never saved.
public func demoState(_ base: AppState, now: Int = nowMs()) -> AppState {
    var s = Sample.seed(base, now: now)
    s.sample = false
    let day = DAY_MS
    s.places = [
        Place(name: "Home", kind: "home", lat: 12.9784, lng: 77.6408, address: "12th Main, Indiranagar", added: now - 300 * day),
        Place(name: "Work", kind: "work", lat: 12.9352, lng: 77.6245, address: "Koramangala 5th Block", added: now - 290 * day),
        Place(name: "Chai stop", kind: "pin", lat: 13.3702, lng: 77.6835, address: "Nandi Hills Road", added: now - 40 * day),
    ]
    if var v = s.vehicles.first {
        v.parking = Parking(lat: 12.9719, lng: 77.6412, ts: now - 2 * 3_600_000, address: "100 Feet Road, Indiranagar")
        s.vehicles[0] = v
        s.glove = [
            GloveDoc(slot: "\(v.id):rc", name: "rc.jpg", type: "image/jpeg", added: now - 300 * day, expiry: now + 2600 * day),
            GloveDoc(slot: "\(v.id):insurance", name: "insurance.pdf", type: "application/pdf", added: now - 350 * day, expiry: now + 12 * day),
            GloveDoc(slot: "\(v.id):puc", name: "puc.jpg", type: "image/jpeg", added: now - 100 * day, expiry: now + 520 * day),
            GloveDoc(slot: "rider:licence", name: "licence.jpg", type: "image/jpeg", added: now - 300 * day, expiry: now + 2000 * day),
        ]
    }
    s.alerts.wa = [NamedEvent(name: "Priya", ts: now - 2 * 3_600_000), NamedEvent(name: "Rohan", ts: now - 50 * 60_000)]
    return s
}
