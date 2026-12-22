import SwiftUI
import UIKit
import WaylinkCore

/// Route and riding sheets: "place:<id|new>", "place-open:<id>", "speed", "autoreply", "crash", "perms", "handlebar",
/// "route-howto", "cluster[:kind]", "nearby:<fuel|hospital>". Android's live-turns sheets (nav-source, navaccess,
/// navlog) have no iPhone version, since iOS doesn't let apps read other apps' notifications.
@MainActor
func navSheet(_ key: String, _ x: SheetCtx) -> SheetSpec? {
    let arg = key.substringAfter(":", "")
    let s = x.s
    switch key.substringBefore(":") {
    case "place":
        let p = s.places.first { $0.id == arg }
        if arg != "new" && p == nil { return nil }
        return SheetSpec(p?.name ?? "New place", "Saved places", minHeight: SheetSpec.listHeight) { PlaceBody(place: p) }
    case "places":
        // Every saved place in one list: tap one to change or delete it (Krishna, 12-19: no way to fix a wrong Home).
        return SheetSpec("Saved places", plural(s.places.count, "place", "places")) { PlacesListBody() }
    case "place-delete":
        guard let p = s.places.first(where: { $0.id == arg }) else { return nil }
        return SheetSpec("Delete \(p.name)?", "Saved places") {
            Gap(12)
            Lead("It goes from your saved places. Rides you took there stay.")
            Gap(24)
            Btn("Delete place", kind: .danger, fill: true) {
                x.m.deletePlace(p.id)
                // Back to the list when it's open under this, else close.
                x.nav.backTo("places")
            }
            Gap(8)
            Btn("Keep it", kind: .soft, fill: true) { x.nav.back() }
        }
    case "place-open":
        guard let p = s.places.first(where: { $0.id == arg }) else { return nil }
        return SheetSpec(p.name, "Saved places") { PlaceOpenBody(place: p) }
    case "speed": return SheetSpec("Speed alert", "Riding") { SpeedBody() }
    case "autoreply":
        guard Platform.caps.readMessages else { return nil }
        return SheetSpec("Auto-reply", "Riding") { AutoReplyBody() }
    case "crash": return SheetSpec("Crash detection", "Riding") { CrashBody() }
    case "perms": return SheetSpec("Permissions", nil) { PermsBody() }
    case "handlebar": return SheetSpec("Handlebar button", nil) { HandlebarBody(model: s.model) }
    case "route-howto":
        return SheetSpec("How this works", "Route") {
            Gap(20)
            HowToSteps(srcName: MapsApp.name)
            Gap(20)
            SheetEyebrow("On your bike")
            ClusterSample(kind: "turn", street: s.settings.streetNames)
            Hint("A sample. The exact look differs by model.")
        }
    case "cluster":
        // The Street names switch lives here, beside the sample it changes.
        return SheetSpec("On your bike", "Sample display") { ClusterSheetBody(kind: arg.ifEmpty("all")) }
    case "wa-pick": return SheetSpec("Open which WhatsApp?", "Alerts") { WhatsAppPickBody(thenOpen: arg != "set") }
    case "ios-focus": return SheetSpec("Auto-reply on iPhone", "Riding") { IosGuide.focus }
    case "ios-answer": return SheetSpec("Answer from the handlebar", "Calls") { IosGuide.answer }
    case "ios-callers": return SheetSpec("Caller names", "Calls") { IosGuide.callers }
    case "nearby":
        guard let k = Nearby.Kind.of(arg) else { return nil }
        return SheetSpec("\(k.title) nearby", "Nearest first", minHeight: SheetSpec.listHeight) { NearbyBody(kind: k) }
    default: return nil
    }
}

/// A small grey label over a sample, inset 4.
struct SheetEyebrow: View {
    let text: String
    @Environment(\.w) private var c
    init(_ text: String) { self.text = text }
    var body: some View { Txt(text, T.eyebrow, c.ink3).padding(.leading, 16).padding(.bottom, 8) }
}

/// A coloured dot and a line of status.
struct StatusLine: View {
    let ok: Bool
    let text: String
    @Environment(\.w) private var c
    var body: some View {
        HStack(spacing: 10) {
            Circle().fill(ok ? c.sage : c.amber).frame(width: 8, height: 8)
            Txt(text, T.row.with(size: 13, lineHeight: 19), c.ink2)
        }
    }
}

private func coords(_ lat: Double, _ lng: Double) -> String { String(format: "%.5f, %.5f", lat, lng) }

private struct PlaceBody: View {
    let place: Place?
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    @State private var loaded = false
    @State private var name = ""
    @State private var kind = "pin"
    @State private var label = ""
    @State private var address = ""
    @State private var lat: Double? = nil
    @State private var lng: Double? = nil
    // The address text the saved spot belongs to; typing something else lets go of it.
    @State private var spotFor: String? = nil
    @State private var busy = false
    @State private var hits: [PlaceSearch.Hit] = []
    @State private var searching = false
    // The last search found nothing (or couldn't reach anything): say so instead of showing a blank.
    @State private var empty: String? = nil

    var body: some View {
        let pinned = lat != nil && lng != nil
        VStack(alignment: .leading, spacing: 0) {
            FormField("Name") { Input($name, placeholder: "Chai stop", label: "Name", caps: .words, maxLength: 30) }
            FormField("Kind") {
                // Pills hug their words; Other opens a box for the rider's own kind.
                HStack(spacing: 8) {
                    ForEach([("home", "Home"), ("work", "Work"), ("pin", "Other")], id: \.0) { k, t in
                        Chip(t, on: kind == k) {
                            withAnimation(Motion.spring(400)) { kind = k }
                            if name.isBlank || name == "Home" || name == "Work" { name = k == "pin" ? "" : t }
                        }
                    }
                }
                if kind != "pin", let old = m.s.places.first(where: { $0.kind == kind && $0.id != place?.id }) {
                    Txt("Replaces your saved \(kind == "home" ? "Home" : "Work")\(old.address.isBlank || GeoLink.isLink(old.address) ? "" : ": " + old.address.take(40)).",
                        T.row.with(size: 13.5, lineHeight: 20), c.ink3, maxLines: 2).noteInset().padding(.top, 10)
                }
                if kind == "pin" {
                    Input($label, placeholder: "Cafe, garage, friend’s place", label: "Kind of place", maxLength: 20)
                        .padding(.top, 10)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            FormField("Address") {
                Input($address, placeholder: "Search, or paste a Maps link", label: "Address", caps: .words, maxLength: 600)
                    .onChange(of: address) { _, x in if let sf = spotFor, x.trimmed != sf { lat = nil; lng = nil; spotFor = nil } }
            }
            if !hits.isEmpty {
                Gap(8)
                ListCard(flat: true) {
                    ForEach(Array(hits.enumerated()), id: \.offset) { i, h in
                        if i > 0 { Hairline(start: 66) }
                        ListRow(h.title, desc: h.detail.isEmpty ? nil : h.detail, icon: "pin", chevron: false) {
                            spotFor = h.label; address = h.label; lat = h.lat; lng = h.lng; hits = []
                            if name.isBlank { name = h.title.take(30) }
                        }
                    }
                }
            } else if searching {
                Txt("Searching…", T.rowSub, c.ink3).padding(.top, 8).padding(.leading, 4)
            } else if let empty, address.trimmed != spotFor {
                Txt(empty, T.rowSub, c.ink3).padding(.top, 8).padding(.leading, 4)
            }
            Gap(12)
            if let la = lat, let ln = lng {
                HStack(spacing: 10) {
                    Ic("check", size: 18, tint: c.sageInk)
                    VStack(alignment: .leading, spacing: 0) {
                        Txt("Exact spot saved", T.rowTitle.with(size: 14), c.ink)
                        Txt(coords(la, ln), T.plate.with(size: 11.5), c.ink3)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    LinkText("Clear", color: c.ink2) { lat = nil; lng = nil; spotFor = nil }
                }
                .padding(.horizontal, 14).padding(.vertical, 12)
                .card(16)
            } else {
                Btn(busy ? "Finding you…" : "Use my current location", kind: .line, icon: "pin", fill: true) {
                    guard !busy else { return }
                    nav.needLocation {
                        busy = true
                        m.placeHere { la, ln, where_ in
                            busy = false; lat = la; lng = ln
                            if address.isBlank && !where_.isBlank { address = where_ }
                            spotFor = address.trimmed
                        }
                    }
                }
            }
            Hint(pinned ? "Navigation goes straight to this spot." : "Pick a suggestion, paste a Maps link or coordinates, or use your location.")
            Gap(24)
            Btn("Save", fill: true) {
                if let err = m.savePlace(place?.id, name: name, kind: kind, address: address, lat: lat, lng: lng, label: label) { m.toast(err) } else { nav.backTo("places") }
            }
            if let p = place {
                Gap(8)
                Btn("Delete place", kind: .danger, fill: true) { nav.open("place-delete:\(p.id)") } // asks first
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            if let p = place {
                name = p.name; kind = p.kind; label = p.label; address = p.address; lat = p.lat; lng = p.lng
                spotFor = p.lat != nil ? p.address : nil
            }
        }
        .task(id: address) { await suggest() }
        .task(id: busy) { if busy { try? await Task.sleep(nanoseconds: 20_000_000_000); busy = false } }
    }

    /// Suggestions while typing: a short pause first, so a search goes out per word, not per letter.
    private func suggest() async {
        let q = address.trimmed
        if q.count < 3 || q == spotFor { hits = []; searching = false; empty = nil; return }
        try? await Task.sleep(nanoseconds: 450_000_000)
        if Task.isCancelled { return }
        searching = true
        // A pasted Maps link or coordinates: that exact spot, no search.
        if GeoLink.isLink(q) || GeoLink.parse(q) != nil {
            hits = []
            if let spot = await PlaceSearch.spotFrom(q) {
                if Task.isCancelled { return }
                lat = spot.0; lng = spot.1
                if GeoLink.isLink(q) { address = coords(spot.0, spot.1) }
                spotFor = address.trimmed; empty = nil
            } else {
                empty = GeoLink.isLink(q) ? "Saved as a link. It opens in Google Maps." : nil
            }
            searching = false
            return
        }
        let s = m.s
        let near: (Double, Double)? = s.profile.weatherAt.map { ($0.lat, $0.lon) } ?? s.vehicle.parking.map { ($0.lat, $0.lng) }
        let r = await PlaceSearch.search(q, near: near)
        if Task.isCancelled { return }
        hits = r.hits
        empty = !r.hits.isEmpty ? nil : r.failed ? "Can’t search right now. Check your connection." : "No matches. Try a nearby landmark or area."
        searching = false
    }
}

private struct SpeedBody: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.w) private var c
    var body: some View {
        let limit = m.s.settings.speedAlert
        VStack(alignment: .leading, spacing: 0) {
            Gap(8)
            Txt("Buzzes once when you pass it during a ride.", T.sheetLead, c.ink2).noteInset()
            Gap(20)
            HStack(spacing: 0) {
                SpeedStep(plus: false, label: "Lower", enabled: limit > 0) { m.setSpeedAlert(limit <= 30 ? 0 : limit - 5) }
                VStack(spacing: 0) {
                    Txt(limit == 0 ? "Off" : "\(limit)", T.big(40), c.ink, maxLines: 1)
                    Txt(limit == 0 ? "No alert" : "km/h", T.rowSub, c.ink3)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
                SpeedStep(plus: true, label: "Higher", enabled: limit < 200) { m.setSpeedAlert(limit == 0 ? 60 : limit + 5) }
            }
            .padding(.horizontal, 14).padding(.vertical, 16)
            .card(20)
            Gap(14)
            HStack(spacing: 8) {
                ForEach(SpeedAlert.PRESETS, id: \.self) { k in
                    Txt(k == 0 ? "Off" : "\(k)", T.row.with(size: 14.5), limit == k ? c.bg : c.ink, maxLines: 1)
                        .frame(maxWidth: .infinity).frame(height: 38)
                        .background(limit == k ? c.ink : c.raised, in: Capsule())
                        .overlay { if limit != k { Capsule().strokeBorder(c.line, lineWidth: 1) } }
                        .pressable(label: k == 0 ? "Off" : "\(k) km/h", scale: 0.95) { m.setSpeedAlert(k) }
                }
            }
        }
    }
}

private struct SpeedStep: View {
    let plus: Bool
    let label: String
    let enabled: Bool
    let action: () -> Void
    @Environment(\.w) private var c
    var body: some View {
        let tint = enabled ? c.ink : c.ink4
        ZStack {
            Circle().fill(c.raised)
            if plus { Ic("plus", size: 18, tint: tint) } else { RoundedRectangle(cornerRadius: 1).fill(tint).frame(width: 14, height: 2) }
        }
        .frame(width: 48, height: 48)
        .pressable(label: label, scale: 0.9, enabled: enabled, action: action)
    }
}

private struct PermsBody: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.w) private var c
    @Environment(\.scenePhase) private var phase
    @State private var tick = 0

    var body: some View {
        let _ = tick
        let perms = Perms.list(m.s, m)
        VStack(alignment: .leading, spacing: 0) {
            Gap(8)
            ListCard(flat: true) {
                ForEach(Array(perms.enumerated()), id: \.element.key) { i, p in
                    if i > 0 { Hairline(start: 66) }
                    ListRow(p.title, desc: p.desc, icon: p.icon, chevron: false, compact: true) {
                        WSwitch(on: p.ok, label: p.title) { ask(p) }
                    }
                }
            }
        }
        .onChange(of: phase) { _, ph in if ph == .active { Perms.refresh { tick += 1 } } }
        .onAppear { Perms.refresh { tick += 1 } }
    }

    private func ask(_ p: Perm) {
        // iOS asks once; after that, a permission changes only in Settings.
        if p.ok { Perms.openAppSettings(); return }
        switch p.key {
        case "location":
            let loc = Location.shared
            if loc.undetermined { loc.ask { tick += 1 } } else { Perms.openAppSettings() }
        case "notify":
            if Perms.notify == .notDetermined { Reminders.ask { _ in Perms.refresh { tick += 1 } } } else { Perms.openAppSettings() }
        default:
            Perms.openAppSettings()
        }
    }
}

/// Saved places on the Route tab: tap one to navigate there or edit it.
struct PlacesCard: View {
    /// Rows that join the same card after "Add a place" (How this works, Try it without riding).
    var extra: AnyView? = nil
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    var body: some View {
        let order = ["home": 0, "work": 1]
        let places = m.s.places.sorted { a, b in
            let oa = order[a.kind] ?? 2, ob = order[b.kind] ?? 2
            return oa != ob ? oa < ob : a.added > b.added
        }
        ListCard {
            ForEach(Array(places.enumerated()), id: \.element.id) { i, p in
                if i > 0 { Hairline(start: 66) }
                ListRow(p.name, desc: placeLine(p), icon: placeIcon(p), chevron: false, onClick: { nav.openSheet("place-open:\(p.id)") }) {
                    // One tap to go; the row itself opens Navigate / Edit.
                    Ic("nav", size: 18, tint: c.ink)
                        .frame(width: 40, height: 40)
                        .background(c.inkA(0.06), in: Circle())
                        .pressable(label: "Navigate to \(p.name)", scale: 0.9) {
                            if !NavApps.go(MapsApp.source, p.address.ifBlank(p.name), p.lat, p.lng) { m.toast("No app can open maps.") }
                        }
                }
            }
            if !places.isEmpty { Hairline(start: 66) }
            ListRow(places.isEmpty ? "Add a place" : "Add another", desc: places.isEmpty ? "Home, work, or a pasted Maps link" : nil, icon: "plus") { nav.openSheet("place:new") }
            if let extra { extra }
        }
    }
}

/// The "places" sheet: every saved place, tap to edit or delete, then Add a place.
private struct PlacesListBody: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    var body: some View {
        let order = ["home": 0, "work": 1]
        let places = m.s.places.sorted { a, b in
            let oa = order[a.kind] ?? 2, ob = order[b.kind] ?? 2
            return oa != ob ? oa < ob : a.added > b.added
        }
        VStack(alignment: .leading, spacing: 0) {
            Gap(8)
            ListCard(flat: true, rows: true) {
                ForEach(Array(places.enumerated()), id: \.element.id) { i, p in
                    if i > 0 { Hairline() }
                    ListRow(p.name, desc: placeLine(p), icon: placeIcon(p), end: "Edit") { nav.open("place:\(p.id)") }
                }
                if !places.isEmpty { Hairline() }
                ListRow("Add a place", desc: places.isEmpty ? "Home, work, or a pasted Maps link" : nil, icon: "plus") { nav.open("place:new") }
            }
        }
    }
}

private func placeIcon(_ p: Place) -> String { p.kind == "home" ? "home" : p.kind == "work" ? "flag" : "pin" }

/// The address, or the coordinates when that's all there is.
private func placeLine(_ p: Place) -> String {
    let line: String
    if GeoLink.isLink(p.address) { line = "Google Maps link" }
    else if !p.address.isBlank { line = p.address }
    else if let la = p.lat, let ln = p.lng { line = coords(la, ln) }
    else { line = "Pinned spot" }
    return p.kind == "pin" && !p.label.isBlank ? "\(p.label) · \(line)" : line
}

/// A saved place, tapped: navigate there (the main action), or edit it.
private struct PlaceOpenBody: View {
    let place: Place
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    var body: some View {
        let p = place
        let exact = p.lat != nil && p.lng != nil
        let link = GeoLink.isLink(p.address)
        VStack(alignment: .leading, spacing: 0) {
            Gap(8)
            HStack(spacing: 12) {
                IconTile(placeIcon(p), size: Tile.size, radius: Tile.radius, iconSize: Tile.icon)
                VStack(alignment: .leading, spacing: 0) {
                    Txt(placeLine(p), T.rowTitle.with(size: 14), c.ink, maxLines: 2)
                    Txt(exact ? "Exact spot · goes straight there" : link ? "Map link · goes to its pin" : "Address · Waylink looks it up", T.rowSub, c.ink3, maxLines: 1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
            .card(16)
            Gap(18)
            Btn("Ride with Waylink", kind: .accent, icon: "nav", fill: true) {
                if NavApps.alreadyThere(p.lat, p.lng) { m.toast("You’re already at \(p.name).", log: "Already there"); return }
                if let la = p.lat, let ln = p.lng { m.rideWithWaylink(lat: la, lng: ln, name: p.name) }
                else if let g = GeoLink.parse(p.address) { m.rideWithWaylink(lat: g.0, lng: g.1, name: p.name) }
                else { m.rideWithWaylink(query: p.address.ifBlank(p.name)) }
                nav.close(); nav.goTab(.ride)
            }
            Gap(8)
            Btn("Edit place", kind: .line, icon: "edit", fill: true) { nav.open("place:\(p.id)") }
        }
    }
}

private struct NearbyBody: View {
    let kind: Nearby.Kind
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    @Environment(\.scenePhase) private var phase
    @State private var spots: [Nearby.Spot]? = nil
    @State private var err: String? = nil
    @State private var busy = false
    @State private var started = false
    /// Bumped when iOS's location answer changes, so the sheet redraws.
    @State private var tick = 0

    /// Asks for location right here (Krishna, 12-19: it went to Maps instead), then searches.
    private func load() {
        guard !busy else { return }
        err = nil
        let loc = Location.shared
        if !m.live.simulated && loc.undetermined {
            loc.ask { tick += 1; if loc.allowed { load() } }
            return
        }
        if !m.live.simulated && !loc.allowed { tick += 1; return }
        busy = true
        m.findNearby(kind) { list, why in spots = list; err = why; busy = false }
    }

    var body: some View {
        let _ = tick
        let loc = Location.shared
        let blocked = !m.live.simulated && !loc.allowed && !loc.undetermined
        let failed = err != nil || (spots?.isEmpty ?? false) || blocked
        VStack(alignment: .leading, spacing: 0) {
            Gap(8)
            if blocked && spots == nil {
                // Location is off for Waylink: say so and give the way to turn it on, not a silent wait.
                Lead("Location is off for Waylink, so it can’t see what’s near you.")
                Gap(16)
                Btn("Allow in Settings", kind: .ink, icon: "pin", fill: true) { Perms.openAppSettings() }
            } else if spots == nil && err == nil {
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small).tint(c.ink3)
                    Txt(m.live.locating ? "Finding where you are…" : "Looking for \(kind.one)s near you…", T.sheetLead, c.ink2)
                }
                .noteInset()
            } else if let err {
                Lead(err)
                Gap(14)
                Btn("Try again", kind: .line, icon: "refresh", fill: true) { load() }
            } else if let list = spots, list.isEmpty {
                Lead("No \(kind.one)s within 15 km. Try your maps app.")
            } else if let list = spots {
                ListCard(flat: true) {
                    ForEach(Array(list.enumerated()), id: \.offset) { i, p in
                        if i > 0 { Hairline(start: 66) }
                        let d = p.meters < 1000 ? "\(Int((p.meters / 10).rounded()) * 10) m" : String(format: "%.1f km", p.meters / 1000)
                        ListRow(p.name, desc: [d, p.detail].filter { !$0.isEmpty }.joined(separator: " · "), icon: kind.icon, chevron: false,
                                onClick: { if !NavApps.go(MapsApp.source, p.name, p.lat, p.lng) { m.toast("No app can open maps.") } }) {
                            if let ph = p.phone {
                                Ic("phone", size: 17, tint: c.ink)
                                    .frame(width: 38, height: 38)
                                    .background(c.raised, in: Circle())
                                    .pressable(label: "Call \(p.name)", scale: 0.9) { NavApps.dial(ph) }
                            }
                        }
                    }
                }
            }
            Gap(16)
            // When the list can't help, the maps app's own search is the main way on; while it loads, a quiet way out.
            Btn("Search in \(MapsApp.name)", kind: failed ? .ink : .line, icon: MapsApp.icon, fill: true) {
                if !NavApps.search(MapsApp.source, kind.search) { m.toast("No app can open maps.") }
            }
            Hint("Tap one to go there\(kind == .hospital ? ". Emergency? Call 112 first" : "").")
        }
        .onAppear { guard !started else { return }; started = true; load() }
        // Back from Settings with location on: search straight away.
        .onChange(of: phase) { _, p in if p == .active { tick += 1; if spots == nil && !busy && Location.shared.allowed { load() } } }
        .onReceive(NotificationCenter.default.publisher(for: .waylinkLocationAuth)) { _ in tick += 1 }
        // A stuck search ends in a message and Try again, never in a blank wait.
        .task(id: busy) { if busy { try? await Task.sleep(nanoseconds: 40_000_000_000); if busy { busy = false; err = "This is taking too long. Try again, or use \(MapsApp.name)." } } }
    }
}

/// Guides for what iPhone keeps to itself. iOS doesn't let apps read or answer messages and calls, so these show how
/// to get the same result with the iPhone's own settings.
@MainActor
enum IosGuide {
    private static func open(_ s: String) { if let u = URL(string: s) { UIApplication.shared.open(u) } }

    static var focus: some View {
        GuideBody(lead: "Driving Focus silences chats and replies while you ride.",
                  steps: [
                    ("Open Settings, then Focus,", " then add Driving."),
                    ("Turn on Auto-Reply,", " and pick who gets it."),
                    ("Write a message,", " like “Riding, call later.”"),
                    ("Set it to turn on by itself:", " pick While Driving."),
                  ],
                  hint: "“Urgent” still gets through.",
                  button: "Open Settings", go: { open(UIApplication.openSettingsURLString) })
    }

    static var answer: some View {
        GuideBody(lead: "iPhone won’t let apps answer calls.",
                  steps: [
                    ("Pair a helmet headset", " and answer with its button."),
                    ("Or turn on Auto-Answer Calls:", " in Accessibility › Touch › Call Audio Routing."),
                    ("Set Call Audio Routing to Bluetooth Headset", " on the same screen."),
                  ],
                  hint: "",
                  button: "Open Settings", go: { open(UIApplication.openSettingsURLString) })
    }

    static var callers: some View {
        GuideBody(lead: "iPhone hides caller names from apps.",
                  steps: [
                    ("Check who’s calling", " on your headset."),
                    ("Or glance at the phone", " once you’ve stopped."),
                  ],
                  hint: "",
                  button: nil, go: nil)
    }
}

private struct GuideBody: View {
    let lead: String
    let steps: [(String, String)]
    let hint: String
    let button: String?
    let go: (() -> Void)?
    @Environment(\.w) private var c
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Gap(8)
            Txt(hint.isEmpty ? lead : lead + " " + hint, T.body.with(size: 15.5, lineHeight: 23), c.ink2).noteInset()
            Gap(20)
            NumberedSteps(steps)
            if let button, let go {
                Gap(16)
                Btn(button, kind: .accent, icon: "settings", fill: true, action: go)
            }
        }
    }
}
