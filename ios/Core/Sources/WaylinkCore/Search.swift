import Foundation

/// One result: `go` takes the same keys as Quick Actions ("tab:", "page:", a sheet key, or "place-go:<id>").
public struct Found: Sendable, Hashable { public let title: String; public let sub: String?; public let icon, go: String
    public init(_ title: String, _ sub: String?, _ icon: String, _ go: String) { self.title = title; self.sub = sub; self.icon = icon; self.go = go }
}
public struct FoundGroup: Sendable { public let name: String; public let hits: [Found] }

/// Search on Today. Everything stays on the phone. A query is read in plain language: filler words drop out,
/// words match loosely (plurals, a missing letter, one typo), and questions with a clear answer get it on top.
public enum Finder {
    /// Shown while the box is empty.
    public static let SUGGESTIONS: [(String, String)] = [
        ("When is my next service?", "wrench"), ("How far can I go on this tank?", "fuel"), ("Where did I park?", "parking"),
        ("When does my insurance expire?", "folder"), ("My last ride", "trips"), ("Petrol pumps nearby", "fuel"),
    ]

    /// Settings worth one tap, shown under the questions while the box is empty.
    public static func settingsShortcuts(_ s: AppState) -> [Found] {
        var out = [Found("Speed alert", s.settings.speedAlert > 0 ? "Buzz above \(s.settings.speedAlert) km/h" : "Off", "alert", "speed"),
                   Found("Phone reminders", s.settings.reminders ? "On · fuel, service, papers" : "Off", "bell", "tab:settings")]
        if Platform.caps.readNavApps { out.append(Found("Live turns from", NavSource.of(s.settings.navSource).name, "nav", "nav-source")) }
        out += [Found("What the bike shows", "Sample display", "bike", "cluster:all"), Found("Permissions", "What Waylink can use", "shield", "perms"),
                Found("Backup & restore", "Save or move your data", "down", "backup")]
        return out
    }

    /// Shown when nothing matches.
    public static let TRY = ["service", "fuel left", "papers", "last ride", "parked", "settings"]

    static let GROUPS = ["Service", "Fuel", "Rides", "Papers", "Places", "Workshop visits", "Safety", "Settings & tools"]

    static let STOP: Set<String> = [
        "a", "an", "the", "is", "are", "am", "was", "were", "be", "been", "my", "me", "i", "im", "to", "of", "for", "on", "in", "at",
        "do", "does", "did", "can", "could", "how", "what", "whats", "when", "where", "which", "who", "show", "find", "open", "see",
        "get", "please", "there", "any", "some", "much", "many", "it", "its", "this", "that", "with", "and", "or", "you", "your",
        "have", "has", "need", "want", "tell", "about", "should", "will", "would", "go", "next", "last", "far", "long", "from", "by",
        "up", "ill", "till", "until", "left",
    ]
    static let MONTHS = ["january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december"]
    static let DAYS = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"]
    static let DOC_NAMES = ["rc": "Registration (RC)", "insurance": "Insurance", "puc": "Pollution (PUC)", "licence": "Driving licence", "other": "Other paper"]
    static let DOC_WORDS = [
        "rc": "rc registration certificate papers document", "insurance": "insurance policy cover papers document",
        "puc": "puc pollution emission certificate papers document", "licence": "licence license driving dl papers document", "other": "papers document",
    ]

    struct Item { let group: String; let hit: Found; let titleToks: [String]; let hay: [String]
        init(_ group: String, _ hit: Found, _ words: String) { self.group = group; self.hit = hit; titleToks = toks(hit.title); hay = titleToks + toks(words) }
    }

    public static func tokens(_ q: String) -> [String] {
        q.lowercased().replacingOccurrences(of: "km/l", with: "kmpl").replacingOccurrences(of: "’", with: "'").replacingOccurrences(of: "'", with: "")
            .components(separatedBy: CharacterSet.letters.union(.decimalDigits).inverted).filter { !$0.isBlank }
    }

    /// Plurals and -ing forms fold to one word: "services" → "service", "riding" → "rid".
    public static func stem(_ w: String) -> String {
        if w.count > 5 && w.hasSuffix("ing") { return String(w.dropLast(3)) }
        if w.count > 4 && w.hasSuffix("ies") { return String(w.dropLast(3)) + "y" }
        if w.count > 4 && (w.hasSuffix("ches") || w.hasSuffix("shes") || w.hasSuffix("xes")) { return String(w.dropLast(2)) }
        if w.count > 3 && w.hasSuffix("s") && !w.hasSuffix("ss") { return String(w.dropLast(1)) }
        return w
    }
    static func toks(_ t: String) -> [String] { tokens(t).map(stem) }

    static func match(_ q: String, _ h: String) -> Bool {
        if h.hasPrefix(q) { return true }
        if q.count >= 5 && h.hasPrefix(String(q.dropLast())) { return true }
        return q.count >= 5 && abs(q.count - h.count) <= 1 && near(Array(q), Array(h))
    }

    /// Edit distance of at most one.
    static func near(_ a: [Character], _ b: [Character]) -> Bool {
        var i = 0, j = 0, edits = 0
        while i < a.count && j < b.count {
            if a[i] == b[j] { i += 1; j += 1; continue }
            edits += 1
            if edits > 1 { return false }
            if a.count > b.count { i += 1 } else if a.count < b.count { j += 1 } else { i += 1; j += 1 }
        }
        return edits + (a.count - i) + (b.count - j) <= 1
    }

    public static func search(_ s: AppState, _ q: String, now: Int = nowMs(), zone: TimeZone = .current) -> [FoundGroup] {
        let f = Fmt(s.country.locale)
        let plain = tokens(q)
        if plain.isEmpty { return [] }
        let answers = self.answers(s, Set(plain + plain.map(stem)), f, now, zone)
        let items = index(s, f, now, zone)
        var words = (plain.filter { !STOP.contains($0) }.isEmpty ? plain : plain.filter { !STOP.contains($0) }).map(stem)
        words = words.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        let known = words.filter { w in items.contains { $0.hay.contains { match(w, $0) } } }
        if !known.isEmpty { words = known }
        func score(_ it: Item, _ need: Bool) -> Int {
            var sc = 0, hits = 0
            for w in words {
                let inTitle = it.titleToks.contains { match(w, $0) }
                let inHay = inTitle || it.hay.contains { match(w, $0) }
                if inHay { hits += 1 }
                sc += (it.titleToks.first?.hasPrefix(w) == true) ? 4 : inTitle ? 3 : inHay ? 1 : 0
            }
            return (hits == 0 || (need && hits < words.count)) ? 0 : sc + hits * 2
        }
        var scored = items.map { ($0, score($0, true)) }.filter { $0.1 > 0 }
        if scored.isEmpty { scored = items.map { ($0, score($0, false)) }.filter { $0.1 > 0 } }
        let answered = Set(answers.map(\.go))
        var seen = Set<String>()
        let ordered = scored.enumerated().sorted { $0.element.1 != $1.element.1 ? $0.element.1 > $1.element.1 : $0.offset < $1.offset }.map(\.element)
            .filter { !answered.contains($0.0.hit.go) && seen.insert($0.0.hit.go + "|" + $0.0.hit.title).inserted }
        var groups: [String: [(Item, Int)]] = [:]
        for e in ordered { groups[e.0.group, default: []].append(e) }
        let rest = GROUPS.compactMap { g -> (String, Int, [(Item, Int)])? in groups[g].map { (g, $0.first!.1, $0) } }
            .enumerated().sorted { $0.element.1 != $1.element.1 ? $0.element.1 > $1.element.1 : $0.offset < $1.offset }.map(\.element)
            .map { FoundGroup(name: $0.0, hits: $0.2.prefix(4).map(\.0.hit)) }
        return (answers.isEmpty ? [] : [FoundGroup(name: "Answer", hits: Array(answers.prefix(2)))]) + rest
    }

    static func answers(_ s: AppState, _ t: Set<String>, _ f: Fmt, _ now: Int, _ zone: TimeZone) -> [Found] {
        var out: [Found] = []
        let v = s.vehicle
        func has(_ w: String...) -> Bool { w.contains { t.contains($0) } }
        let cur = s.country.cur
        let wantsPumps = has("pump", "station", "bunk", "nearby", "near", "nearest")
        if has("service", "servic", "maintenance", "due", "overdue", "oil", "chain", "brake", "tyre", "tire", "filter", "coolant", "spark") {
            let rows = sortedService(v, now: now)
            let named = rows.first { r in toks(r.item.name).contains { t.contains($0) && $0 != "service" && $0 != "servic" } }
            if let r = named ?? rows.first {
                out.append(Found(named != nil ? r.item.name : "Next up: \(r.item.name)", dueSentence(r.st, f, zone), r.item.icon, "svc:\(r.item.id)"))
            }
        }
        let fs = fuelStats(v, now: now)
        if !wantsPumps && has("range", "tank", "empty", "reserve", "fuel", "petrol", "gas", "litre", "liter") {
            if let range = fs.range {
                let sub = [fs.litresLeft.map { "≈\(f.num($0, 1)) L left" }, fs.onReserve ? "On reserve" : nil, fs.avg.map { "\(f.num($0, 1)) km/L" }].compactMap { $0 }.joined(separator: " · ")
                out.append(Found("About \(f.num(range)) km on this tank", sub.isBlank ? nil : sub, "fuel", "page:fuel"))
            } else { out.append(Found("No full tank logged yet", "Log a fill-up to see the range", "fuel", "fuel:new")) }
        }
        if has("mileage", "kmpl", "efficiency", "economy", "average", "avg"), let a = fs.avg { out.append(Found("\(f.num(a, 1)) km/L", "Average over your last full tanks", "fuel", "page:fuel")) }
        if has("spend", "spent", "cost", "money", "expense", "expens", "price", "paid", "pay") {
            out.append(Found("\(cur)\(f.num(fs.last30.cost)) on fuel in 30 days", "\(plural(fs.last30.count, "fill-up", "fill-ups")) · \(cur)\(f.num(fs.totalSpent)) all time", "fuel", "page:fuel"))
        }
        if has("fill", "filled", "refuel", "refueled", "refuelled", "topped"), let e = v.fuel.max(by: { $0.ts < $1.ts }) {
            out.append(Found("Last fill-up, \(dMed(e.ts, zone))", "\(f.num(e.litres, 2)) L · \(cur)\(f.num(e.cost)) · at \(f.num(e.odo)) km", "fuel", "fuel:\(e.id)"))
        }
        if has("park", "parked", "parking") || (has("bike") && t.contains("where")) {
            out.append(v.parking.map { Found("Parked \(f.ago($0.ts, now))", "Get walking directions back", "parking", "parking") } ?? Found("No parking spot saved", "Save it when you stop", "parking", "parking"))
        }
        if has("odo", "odometer", "reading", "kilometre", "kilometer", "km") && !has("ride", "rode", "trip", "week", "month") {
            out.append(Found("\(f.num(Double(v.odo.roundL))) km on the odometer", "Tap to fix the reading", "gauge", "odo"))
        }
        if has("ride", "rode", "trip", "ridden", "rid") {
            if has("week") { let p = periodStats(v.trips, from: weekStart(now, zone)); out.append(Found("\(f.num(p.km, 1)) km this week", plural(p.rides, "ride", "rides"), "trips", "tab:trips")) }
            else if has("month") { let p = periodStats(v.trips, from: now - 30 * DAY_MS); out.append(Found("\(f.num(p.km, 1)) km in 30 days", plural(p.rides, "ride", "rides"), "trips", "tab:trips")) }
            else if let tr = v.trips.max(by: { $0.start < $1.start }) { out.append(Found("Last ride: \(tr.title)", "\(f.num(tr.km, 1)) km · \(f.ago(tr.end, now))", "trips", "trip-detail:\(tr.id)")) }
        }
        var kinds: [String] = []
        if has("insurance", "policy") { kinds.append("insurance") }
        if has("puc", "pollution", "emission") { kinds.append("puc") }
        if has("rc", "registration") { kinds.append("rc") }
        if has("licence", "license", "dl") { kinds.append("licence") }
        let expiry = has("expire", "expir", "expiry", "renew", "renewal", "valid", "validity")
        let docs = s.glove.filter { $0.slot.hasPrefix(v.id + ":") || $0.slot.hasPrefix("rider:") }
        for k in kinds {
            let d = docs.first { $0.slot.substringAfter(":") == k }
            let name = DOC_NAMES[k] ?? "Paper"
            if d == nil, k == "licence", let le = s.profile.licenceExpiry { out.append(Found("Driving licence", expiryText(le, now, zone), "folder", "page:profile")) }
            else if let d { out.append(Found(name, d.expiry.map { expiryText($0, now, zone) } ?? "Saved, no expiry date", "folder", "doc:\(d.slot)")) }
            else { out.append(Found("No \(name) saved", "Add a photo to your papers", "folder", "glovebox")) }
        }
        if kinds.isEmpty && expiry, let d = docs.filter({ $0.expiry != nil }).min(by: { $0.expiry! < $1.expiry! }) {
            out.append(Found(DOC_NAMES[d.slot.substringAfter(":")] ?? d.name, expiryText(d.expiry!, now, zone), "folder", "doc:\(d.slot)"))
        }
        if has("blood") {
            out.append(!s.profile.blood.isBlank ? Found("Blood group \(s.profile.blood)", "From your rider profile", "user", "page:profile") : Found("No blood group saved", "Add it to your rider profile", "user", "page:profile"))
        }
        var seen = Set<String>()
        return out.filter { seen.insert($0.go).inserted }
    }

    static func expiryText(_ ts: Int, _ now: Int, _ zone: TimeZone) -> String {
        let days = Int((Double(ts - now) / Double(DAY_MS)).rounded(.down))
        if days < 0 { return "Expired on \(dFull(ts, zone))" }
        if days == 0 { return "Expires today" }
        if days <= 45 { return "Expires in \(plural(days, "day", "days")), \(dShort(ts, zone))" }
        return "Valid till \(dFull(ts, zone))"
    }

    static func index(_ s: AppState, _ f: Fmt, _ now: Int, _ zone: TimeZone) -> [Item] {
        var out: [Item] = []
        let v = s.vehicle
        func add(_ g: String, _ title: String, _ sub: String?, _ icon: String, _ go: String, _ words: String) { out.append(Item(g, Found(title, sub, icon, go), words)) }
        add("Fuel", "Log fuel", "Add a fill-up", "fuel", "fuel:new", "petrol gas fill refuel tank litres add new")
        add("Fuel", "Fuel", "Range, mileage, cost", "fuel", "page:fuel", "petrol gas range mileage kmpl cost spend economy average tank history")
        add("Fuel", "Petrol pumps nearby", "Nearest first", "fuel", "nearby:fuel", "petrol pump bunk station gas nearest near fuel")
        add("Fuel", "Petrol price", "The rate you pay", "fuel", "fuelprice", "petrol price rate cost litre")
        add("Safety", "Hospitals nearby", "Nearest first", "hospital", "nearby:hospital", "hospital doctor emergency clinic nearest near medical")
        add("Safety", "SOS", "Emergency numbers", "sos", "sos", "emergency police ambulance help accident crash call")
        add("Safety", "Rider profile", "Blood group, contacts", "user", "page:profile", "profile blood group emergency contact medical allergy me")
        add("Rides", "Parking", "Save or find the spot", "parking", "parking", "park parking where spot")
        add("Service", "Service", "Jobs and workshop visits", "wrench", "page:logbook", "service logbook maintenance due oil chain history jobs")
        add("Service", "Add a service item", "Custom reminder", "plus", "svc-edit:new", "new reminder job item custom service add")
        add("Service", "Log a workshop visit", "What was done, the bill", "doc", "rec:new", "workshop mechanic garage bill repair visit service add")
        add("Papers", "Papers", "RC, insurance, PUC, licence", "folder", "glovebox", "documents glovebox rc insurance puc pollution licence license papers expiry")
        add("Settings & tools", "Weather", "Next hours", "wxPart", "weather", "rain forecast temperature")
        add("Places", "Route", "Plan a ride, live turns", "route", "tab:route", "navigation directions maps turns plan")
        add("Places", "Saved places", "Home, work and more", "home", "tab:route", "places home work address saved")
        add("Places", "Add a place", "Home, work, a favourite", "plus", "place:new", "new place save address home work favourite")
        add("Rides", "Rides", "Your recorded trips", "trips", "tab:trips", "trips history rides recorded log")
        add("Rides", "Record a ride", "Start logging now", "play", "record", "record start track gps log")
        add("Rides", "Ride mode", "Big, glanceable screen", "speed", "ride", "ride mode dashboard")
        add("Settings & tools", "Alerts", "Calls and messages", "alerts", "tab:alerts", "calls missed whatsapp messages notifications")
        add("Settings & tools", "Speed alert", "Buzz above a speed", "alert", "speed", "speed limit overspeed alert warning")
        add("Settings & tools", "Phone reminders", "Fuel, service, papers", "bell", "tab:settings", "notifications reminders")
        add("Settings & tools", "Permissions", "What Waylink can use", "shield", "perms", "permission location bluetooth notification access allow")
        if Platform.caps.bluetooth { add("Settings & tools", "Bike link", "Pair or connect", "bt", "pair", "bluetooth pair connect cluster link") }
        add("Settings & tools", "What the bike shows", "Sample display", "bike", "cluster:all", "cluster display screen dash sample lcd")
        add("Settings & tools", "Garage", "Your vehicles", "garage", "garage", "vehicles bikes switch add")
        add("Settings & tools", "Odometer", "Fix the reading", "gauge", "odo", "odo odometer km reading")
        add("Settings & tools", "Trip A", "Reset or check", "progress", "trip:A", "trip meter reset")
        add("Settings & tools", "Settings", "Look, sound, data", "settings", "tab:settings", "theme dark light colour color sound settings")
        add("Settings & tools", "Backup & restore", "Save or move your data", "down", "backup", "backup restore export import data")
        if Platform.caps.readNavApps { add("Settings & tools", "Live turns from", "Which maps app", "nav", "nav-source", "google maps waze osmand organic source") }
        add("Settings & tools", "Test a turn", "Check the arrow", "turnRight", "turn-test", "test arrow turn")
        add("Settings & tools", "Help", "Questions and answers", "info", "faq", "help faq questions how")
        for r in sortedService(v, now: now) {
            let rv = rowValue(r.st, f)
            add("Service", r.item.name, rv.red ? "\(rv.v) \(rv.u)" : "Due in \(rv.v) \(rv.u)", r.item.icon, "svc:\(r.item.id)", "service due job \(r.item.kind)")
        }
        for r in v.records.sorted(by: { $0.date > $1.date }).prefix(30) {
            let sub = [dShort(r.date, zone), r.workshop.isBlank ? nil : r.workshop, r.cost > 0 ? "\(s.country.cur)\(f.num(r.cost))" : nil].compactMap { $0 }.joined(separator: " · ")
            add("Workshop visits", r.title, sub, "doc", "rec:\(r.id)", "visit workshop bill repair \(r.workshop) \(r.notes) \(monthWords(r.date, zone))")
        }
        for t in v.trips.sorted(by: { $0.start > $1.start }).prefix(40) {
            add("Rides", t.title, "\(dMed(t.start, zone)) · \(f.num(t.km, 1)) km", "trips", "trip-detail:\(t.id)", "ride trip \(monthWords(t.start, zone))")
        }
        for d in s.glove where d.slot.hasPrefix(v.id + ":") || d.slot.hasPrefix("rider:") {
            let k = d.slot.substringAfter(":")
            add("Papers", DOC_NAMES[k] ?? d.name, d.expiry.map { expiryText($0, now, zone) } ?? "Saved", "folder", "doc:\(d.slot)", "\(DOC_WORDS[k] ?? "") \(d.name) expiry expire renew")
        }
        for p in s.places {
            add("Places", p.name, p.address.isBlank ? "Saved place" : p.address, p.kind == "home" ? "home" : "pin", "place-go:\(p.id)", "place go navigate directions \(p.kind) \(p.address)")
        }
        return out
    }

    static func monthWords(_ ts: Int, _ zone: TimeZone) -> String {
        let d = LocalDay.of(ts, zone)
        return "\(MONTHS[d.month - 1]) \(DAYS[d.dayOfWeek - 1]) \(d.year)"
    }
}
