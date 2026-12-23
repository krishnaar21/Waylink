import SwiftUI
import WaylinkCore

/// The maps app this iPhone navigates in: Google Maps when it's installed, else Apple Maps.
/// iOS gap: an app can't read another app's turn cards, so the maps app guides on its own screen and
/// the bike gets turns from Rehearse and Test one turn.
enum MapsApp {
    static var source: NavSource { NavSource.of("gmaps") }
    static var name: String { NavApps.hasGoogleMaps ? "Google Maps" : "Apple Maps" }
    static var icon: String { NavApps.hasGoogleMaps ? "app-gmaps" : "route" }
}

struct RouteScreen: View {
    @EnvironmentObject var m: AppModel
    /// The Ride tab: your rides follow the planner on the same page (Krishna, 2026-12-12).
    var rides = false
    var body: some View {
        if let n = m.live.nav { EnRoute(n: n) } else { Planner(rides: rides) }
    }
}

private struct Planner: View {
    var rides = false
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    @State private var dest = ""
    // A picked suggestion: navigation goes straight to it. Typing again lets go of it.
    @State private var pickLat: Double? = nil
    @State private var pickLng: Double? = nil
    @State private var pickFor: String? = nil
    @State private var hits: [PlaceSearch.Hit] = []
    @State private var searching = false
    @State private var empty: String? = nil
    @State private var trying = false

    private var near: (Double, Double)? {
        let s = m.s
        if let w = s.profile.weatherAt { return (w.lat, w.lon) }
        if let p = s.vehicle.parking { return (p.lat, p.lng) }
        return nil
    }
    private var picked: Bool { pickLat != nil && pickLng != nil && pickFor == dest.trimmed }

    private func openMaps() {
        let d = dest.trimmed
        if d.isEmpty { m.toast("Where to?"); return }
        if picked && NavApps.alreadyThere(pickLat, pickLng) { m.toast("You’re already there."); return }
        if !NavApps.go(MapsApp.source, d, picked ? pickLat : nil, picked ? pickLng : nil, near: near) { m.toast("No app can open maps.") }
    }

    /// Waylink's own navigation: a picked place or a link goes straight there; typed words are looked up first.
    private func rideWaylink() {
        let d = dest.trimmed
        if d.isEmpty { m.toast("Where to?"); return }
        if picked && NavApps.alreadyThere(pickLat, pickLng) { m.toast("You’re already there."); return }
        if picked, let la = pickLat, let ln = pickLng { m.rideWithWaylink(lat: la, lng: ln, name: d); return }
        if GeoLink.isLink(d) {
            if let g = GeoLink.parse(d) { m.rideWithWaylink(lat: g.0, lng: g.1, name: "the pinned place") }
            else { m.toast("Can’t read that link. Pick a place instead.") }
            return
        }
        m.rideWithWaylink(query: d)
    }

    var body: some View {
        let s = m.s, live = m.live, f = m.fmt()
        let q = dest.trimmed
        let mine = q.count >= 2 && !picked ? Array(s.places.filter { $0.name.localizedCaseInsensitiveContains(q) || $0.address.localizedCaseInsensitiveContains(q) }.prefix(3)) : []
        Page(bottom: TABBAR_H) {
            if rides {
                PageHead("Ride", sub: "Plan, ride, look back") { CircleBtn("sos", "Emergency SOS", tint: c.red) { nav.openSheet("sos") } }
            } else { PageHead("Route", sub: "Turns on your bike") }
            if let a = m.arrival { ArrivedCard(a: a) { withAnimation(Motion.spring(380)) { m.arrival = nil } }; Gap(16) }
            AttentionChip { nav.openKey($0) }
            Gap(attentionOf(m.s, m.live, m) == nil ? 0 : 12)  // only under a chip, so the title-to-card gap matches every page
            // The plan card (r35 Ride 2): search with Paste link, saved places as chips, then Ride with Waylink and a map button.
            VStack(alignment: .leading, spacing: 0) {
                // A header band like every other card (Krishna, 12-19).
                CardTitle("Plan a ride")
                HStack(spacing: 12) {
                    Magnifier(color: c.ink3)
                    TextField("", text: $dest, prompt: Text("Search or paste a Maps link").foregroundColor(c.ink3))
                        .font(.system(size: 16.5, weight: .medium)).foregroundStyle(c.ink)
                        .textInputAutocapitalization(.words).submitLabel(.go)
                        .onSubmit(rideWaylink)
                        .accessibilityLabel("Destination")
                    // No Paste button: the field takes a pasted link (Krishna, 12-13: too many touch points).
                    if !dest.isEmpty {
                        Ic("x", size: 23, tint: c.ink2).frame(width: 40, height: 40)
                            .pressable(label: "Clear", scale: 0.9) { dest = ""; hits = [] }
                    }
                }
                .padding(.leading, 16).padding(.trailing, 8).frame(height: 52)
                .background(c.inkA(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .onChange(of: dest) { _, x in
                    if let pf = pickFor, x.trimmed != pf { pickLat = nil; pickLng = nil; pickFor = nil }
                }
                // Saved places that match come first, then search results.
                if !mine.isEmpty || !hits.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(mine.enumerated()), id: \.element.id) { i, p in
                            if i > 0 { Hairline(start: 52) }
                            ListRow(p.name, desc: p.address.isBlank ? nil : p.address, icon: p.kind == "home" ? "home" : "pin", chevron: false, compact: true) {
                                dest = p.address.ifBlank(p.name); hits = []
                                if let la = p.lat, let ln = p.lng { pickLat = la; pickLng = ln; pickFor = dest.trimmed }
                            }
                        }
                        ForEach(Array(hits.enumerated()), id: \.offset) { i, h in
                            if i > 0 || !mine.isEmpty { Hairline(start: 52) }
                            ListRow(h.title, desc: h.detail.isEmpty ? nil : h.detail, icon: "pin", chevron: false, compact: true) {
                                pickFor = h.label; pickLat = h.lat; pickLng = h.lng; dest = h.label; hits = []
                            }
                        }
                    }
                    .padding(.top, 6).padding(.horizontal, -16)
                } else if searching {
                    Txt("Searching…", T.rowSub, c.ink3).padding(.top, 10).padding(.leading, 4)
                } else if let empty, !picked, q.count >= 3 {
                    Txt(empty, T.rowSub, c.ink3).padding(.top, 10).padding(.leading, 4)
                }
                // Saved places as chips: tap to fill, hold to edit; + adds one.
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(placesSorted(s.places), id: \.id) { p in
                            HStack(spacing: 6) {
                                Ic(p.kind == "home" ? "home" : p.kind == "work" ? "flag" : "pin", size: 15, tint: c.ink2)
                                Txt(p.name, T.rowSub.with(size: 13.5, weight: 550), c.ink2, maxLines: 1)
                            }
                            .padding(.horizontal, 12).frame(height: 36)
                            .background(c.inkA(0.05), in: Capsule())
                            .pressable(label: p.name, scale: 0.95) {
                                dest = p.address.ifBlank(p.name); hits = []
                                if let la = p.lat, let ln = p.lng { pickLat = la; pickLng = ln; pickFor = dest.trimmed }
                            }
                            .onLongPressGesture { nav.openSheet("place-open:\(p.id)") }
                        }
                        // The way to change, replace or delete a saved place (Krishna, 12-19): a quiet chip at the end.
                        if !s.places.isEmpty {
                            HStack(spacing: 6) {
                                Ic("edit", size: 14, tint: c.ink3)
                                Txt("Edit", T.rowSub.with(size: 13.5, weight: 550), c.ink3, maxLines: 1)
                            }
                            .padding(.horizontal, 12).frame(height: 36)
                            .overlay(Capsule().strokeBorder(c.inkA(0.10), lineWidth: 1))
                            .pressable(label: "Edit saved places", scale: 0.95) { nav.openSheet("places") }
                        }
                        // Only with no places yet; after that, places are added from a place's sheet or the search list.
                        if s.places.isEmpty {
                            HStack(spacing: 6) {
                                Ic("plus", size: 15, tint: c.ink2)
                                Txt("Save a place", T.rowSub.with(size: 13.5, weight: 550), c.ink2, maxLines: 1)
                            }
                            .padding(.horizontal, 12).frame(height: 36)
                            .background(c.inkA(0.05), in: Capsule())
                            .pressable(label: "Save a place", scale: 0.95) { nav.openSheet("place:new") }
                        }
                    }
                }
                .padding(.top, 14)
                // The ride buttons show once there's somewhere to go (Krishna, 12-13: too many touch points).
                if !dest.trimmed.isEmpty {
                    VStack(spacing: 10) {
                        Btn(m.planning ? "Finding your route…" : "Ride with Waylink", icon: "nav", fill: true, action: { if !m.planning { rideWaylink() } })
                            .opacity(m.planning ? 0.6 : 1)
                        // Two quiet buttons in a row, edge to edge with the main one (Krishna, 12-13: loose links looked off).
                        HStack(spacing: 10) {
                            Btn(MapsApp.name, kind: .soft, icon: "map", small: true, fill: true) { openMaps() }
                            if !s.places.isEmpty { Btn("Save place", kind: .soft, icon: "pin", small: true, fill: true) { nav.openSheet("place:new") } }
                        }
                    }
                    .padding(.top, 14)
                    .transition(.opacity)
                }
            }
            .padding(16)
            .card(20)
            Gap(20)
            if rides { RidesScreen(embedded: true) }
            // Turns on the bike: trying it at home (r35).
            Gap(20)
            VStack(alignment: .leading, spacing: 0) {
                CardTitle("Turns on the bike").padding(.horizontal, 16)
                // The chevron turns down while the rehearsal is open (Krishna, 12-22).
                ListRow("Rehearse a route", icon: "route", chevron: false, compact: true, onClick: { withAnimation(Motion.spring(400)) { trying.toggle() } }) {
                    Ic("chev", size: 15, tint: c.ink3).rotationEffect(.degrees(trying ? 90 : 0)).padding(.leading, 6)
                }
                .accessibilityValue(trying ? "Open" : "Closed")
                Hairline().padding(.horizontal, 16)
                ListRow("Test one turn", icon: "turnRight", compact: true) { nav.openSheet("turn-test") }
                Hairline().padding(.horizontal, 16)
                ListRow("How this works", icon: "info", compact: true) { nav.openSheet("route-howto") }
            }
            .padding(.top, 16).padding(.bottom, 4)
            .card(20)
            if trying {
                VStack(alignment: .leading, spacing: 0) {
                    Gap(20)
                    VStack(alignment: .leading, spacing: 0) {
                        CardTitle("Rehearse a route") { HeadNote(nil, icon: "info") { nav.help("rehearse") } }
                        Txt(Rehearsal.NAME, T.title.with(size: 22, lineHeight: 28), c.ink)
                        Gap(6)
                        Txt("\(f.num(Rehearsal.totalMeters / 1000, 1)) km · \(Rehearsal.STEPS.count) turns · NH 44", T.rowSub, c.ink3)
                        Gap(14)
                        HStack(spacing: 8) {
                            ForEach(Array(Rehearsal.STEPS.enumerated()), id: \.offset) { _, st in
                                TurnArrow(glyph: Maneuvers.of(st.maneuver).glyph, faint: 0.25, sw: 9).frame(width: 24, height: 30)
                            }
                        }
                        Gap(14)
                        Btn("Start rehearsal", kind: .accent, icon: "play", fill: true) { m.startRehearsal() }
                    }
                    .padding(16)
                    .card(20)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
            if s.settings.devFrames { FrameCard(live: live) }
        }
        .task(id: dest) { await suggest() }
    }

    /// Suggestions while typing, after a short pause, the same search as saved places use.
    private func suggest() async {
        let q = dest.trimmed
        if q.count < 3 || q == pickFor { hits = []; searching = false; empty = nil; return }
        try? await Task.sleep(nanoseconds: 450_000_000)
        if Task.isCancelled { return }
        searching = true
        // A pasted Maps link or coordinates goes straight to that spot.
        if GeoLink.isLink(q) || GeoLink.parse(q) != nil {
            hits = []
            if let spot = await PlaceSearch.spotFrom(q) {
                if Task.isCancelled { return }
                let label = String(format: "%.5f, %.5f", spot.0, spot.1)
                pickLat = spot.0; pickLng = spot.1; pickFor = label; dest = label; empty = nil
            } else {
                empty = GeoLink.isLink(q) ? "Opens this link in \(MapsApp.name). Tap Start there." : "Not a place Waylink can read."
            }
            searching = false
            return
        }
        let r = await PlaceSearch.search(q, near: near)
        if Task.isCancelled { return }
        hits = r.hits
        empty = !r.hits.isEmpty ? nil : r.failed ? "Can’t search right now. \(MapsApp.name) can still search it." : "No matches here. \(MapsApp.name) can search it."
        searching = false
    }
}

private func placesSorted(_ ps: [Place]) -> [Place] {
    let order = ["home": 0, "work": 1]
    return ps.sorted { a, b in
        let oa = order[a.kind] ?? 2, ob = order[b.kind] ?? 2
        return oa != ob ? oa < ob : a.added > b.added
    }
}

/// Developer: the last Bluetooth message in hex, the arrow id and checksum in bold (web frameCard).
private struct FrameCard: View {
    let live: Live
    @Environment(\.w) private var c
    var body: some View {
        if let fr = live.lastFrame {
            let b = fr.bytes
            let hex = ClusterProtocol.hex(b).split(separator: " ").map(String.init)
            let text = hex.enumerated().reduce(Text("")) { acc, e in
                let (i, h) = e
                let bold = (i == 1 && b.count == 48) || i == b.count - 1
                let piece = bold ? Text(h).bold().foregroundColor(c.ink) : Text(h)
                return i == 0 ? piece : acc + Text(" ") + piece
            }
            VStack(alignment: .leading, spacing: 0) {
                SectionGap()
                SectionHead("Last Bluetooth message · \(b.count) bytes") { Txt(fr.name, T.eyebrow, c.ink3) }
                VStack(alignment: .leading, spacing: 0) {
                    text.tstyle(TStyle(face: .mono, size: 12, lineHeight: 19)).foregroundColor(c.ink2)
                    Hint(live.link == .connected ? "\(live.frameCount) frames sent this session." : "Not linked. Frames are built, not sent.")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(18)
                .card(20)
            }
        }
    }
}

private struct EnRoute: View {
    let n: Nav
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    @State private var dim = false
    @State private var showOthers = false

    var body: some View {
        let s = m.s, live = m.live, f = m.fmt()
        let man = Maneuvers.of(n.maneuver)
        let (dv, du) = distText(n.stepMeters, f)
        let (tv, tu) = distText(n.totalMeters, f)
        let linked = live.link == .connected
        // Under 100 m the bike blinks the arrow; the phone does the same.
        let blink = n.stepMeters < 100 && !Motion.still
        Page(bottom: TABBAR_H) {
            // Title row: what's running on the left, End on the right, always in reach.
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Txt("En route", T.title, c.ink).accessibilityAddTraits(.isHeader)
                    Txt(n.mode == "rehearse" ? "Rehearsing a route" : n.mode == "maps" ? "Following \(MapsApp.name)" : n.mode == "apple" ? (m.appleRoute.map { $0.via.isEmpty ? "Waylink navigation" : "Via \($0.via)" } ?? "Waylink navigation") : "Testing one turn",
                        T.subtitle, c.ink3, maxLines: 1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if n.mode == "apple" && SHOW_FAKE_RIDE {
                    // A fake ride along this route, to see the riding view without moving. Tap the speed to change it.
                    if m.demo { Btn("\(m.demoRate)×", kind: .line, small: true) { m.cycleDemoRate() } }
                    Btn(m.demo ? "Stop" : "Fake", kind: m.demo ? .accent : .line, icon: m.demo ? "stop" : "play", small: true) { m.toggleDemo() }
                }
                // End lives in the bottom right corner while riding (Krishna, 12-21).
            }
            // Title, card text and the speed pills all start where the card's corner ends, 16 in (Krishna, 12-19).
            .padding(.leading, 16).padding(.trailing, 6)
            .padding(.top, 7).padding(.bottom, 24)
            VStack(alignment: .leading, spacing: 0) {
                // The arrow takes the top-right corner; the bike status and the distance stack on the left.
                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            let paused = live.navPaused && n.mode == "apple"
                            Circle().fill(paused ? c.amber : linked ? c.sage : c.ink4).frame(width: 7, height: 7)
                            Txt(paused ? "Paused · moves on when you do" : linked ? "On the bike" : "Phone only · link the bike", T.rowSub.with(weight: 500), paused ? c.amber : linked ? c.sageInk : c.ink3, maxLines: 1)
                        }
                        HStack(alignment: .lastTextBaseline, spacing: 0) {
                            Txt(dv, T.big(76), c.ink, maxLines: 1).minimumScaleFactor(0.6)
                            Txt(" \(du)", T.serif.with(size: 26), c.ink2)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    TurnArrow(glyph: man.glyph, exit: n.exit)
                        .frame(width: 84, height: 104)
                        .opacity(blink && dim ? 0.25 : 1)
                }
                TurnSay(say: n.say.ifEmpty(man.label), maneuver: n.maneuver, exit: n.exit, style: T.body.with(size: 22, lineHeight: 28))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 10).padding(.bottom, 24)
                Hairline()
                // Close to a turn that needs care, what to do takes the place of the figures.
                if let att = n.mode == "apple" ? ShortTurn.attention(maneuver: n.maneuver, exit: n.exit, name: ShortTurn.parts(n.say, maneuver: n.maneuver, exit: n.exit).name, meters: n.stepMeters, say: n.say) : nil {
                    AttentionRow(a: att, done: n.maneuver == "DESTINATION_REACHED").padding(.top, 18)
                        .transition(.opacity.combined(with: .offset(y: 6)))
                } else {
                    HStack(spacing: 0) {
                        EnStat(k: "Arrive", v: tShort(n.eta))
                        EnStat(k: "Left", v: "\(tv) \(tu)")
                        if n.mode == "apple" { EnStat(k: "Time", v: mins(Double(n.eta - nowMs()) / 1000)) }
                    }
                    .padding(.top, 22)
                    .transition(.opacity)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 22)
            .card(20)
            .onAppear { if blink { withAnimation(.easeInOut(duration: 0.45).repeatForever(autoreverses: true)) { dim = true } } }
            .onChange(of: blink) { _, b in
                if b { withAnimation(.easeInOut(duration: 0.45).repeatForever(autoreverses: true)) { dim = true } }
                else { withAnimation(.linear(duration: 0.1)) { dim = false } }
            }
            Gap(20)
            if n.mode == "rehearse" {
                HStack(spacing: 8) {
                    ForEach([1, 4, 16], id: \.self) { x in Chip("×\(x)", on: live.navSpeed == x) { m.setNavSpeed(x) } }
                    Spacer(minLength: 0)
                    Chip("Next turn", icon: "chev") { m.nextTurn() }
                }
                .padding(.horizontal, 16)
            } else if n.mode != "apple" {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Txt("Distance to turn", T.eyebrow, c.ink3).frame(maxWidth: .infinity, alignment: .leading)
                        Txt("\(f.num(n.stepMeters.rounded())) m", T.plate.with(size: 13), c.ink2)
                    }
                    Gap(12)
                    WSlider(value: n.stepMeters / 3000, label: "Distance to turn") { v in m.uiTick(v); m.setNavDistance((v * 300).rounded() * 10) }
                    RangeScale()
                    Hint("Under 100 m, the bike blinks the arrow.")
                }
                .padding(18)
                .card(20)
            }
            if n.mode == "apple", let r = m.appleRoute {
                Gap(8)
                // Next turns first; other routes wait behind a small chip in the heading.
                SectionHead("Next turns") {
                    if !m.routeOptions.isEmpty {
                        Chip("\(m.routeOptions.count) other route\(m.routeOptions.count == 1 ? "" : "s")", icon: "route", on: showOthers) {
                            withAnimation(Motion.spring(380)) { showOthers.toggle() }
                        }
                    }
                }
                if showOthers && !m.routeOptions.isEmpty {
                    ListCard {
                        ForEach(Array(m.routeOptions.enumerated()), id: \.element.id) { i, o in
                            if i > 0 { Hairline(start: 66) }
                            let diff = o.minutes - Int((Double(n.eta - nowMs()) / 60000).rounded())
                            ListRow(o.via.isEmpty ? "Another way" : "Via \(o.via)", desc: "\(f.num(o.km, 0)) km · \(diff > 0 ? "+\(diff) min" : diff < 0 ? "\(diff) min" : "same time")", icon: "route") {
                                showOthers = false
                                m.switchRoute(o.id)
                            }
                        }
                    }
                    .transition(.opacity.combined(with: .offset(y: -6)))
                    Gap(12)
                }
                TurnTimeline(steps: r.steps, idx: n.idx, stepMeters: n.stepMeters, f: f, places: m.stepPlaces, eta: n.eta)
                Gap(20)
                Btn("End ride", kind: .line, icon: "x", fill: true) { m.endNav(); m.toast("Navigation ended.") }
            }
            if n.mode == "rehearse" {
                SectionGap()
                SectionHead("Turns")
                ListCard {
                    ForEach(Array(Rehearsal.STEPS.enumerated()), id: \.offset) { i, st in
                        if i > 0 { Hairline(start: 66) }
                        let done = i < n.idx, now = i == n.idx
                        let (v, u) = distText(st.m, f)
                        HStack(spacing: 14) {
                            TurnArrow(glyph: Maneuvers.of(st.maneuver).glyph, faint: 0.25, sw: 10).frame(width: 22, height: 28)
                                .frame(width: 36, height: 36)
                                .background(now ? c.accent.opacity(0.12) : c.bg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            VStack(alignment: .leading, spacing: 0) {
                                Txt(st.say, T.body.with(size: 15, weight: now ? 600 : 400), c.ink, maxLines: 2)
                                Txt("\(v) \(u)", T.row, c.ink3)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.horizontal, 16).padding(.vertical, 12)
                        .opacity(done ? 0.45 : 1)
                    }
                }
            }
            if s.settings.devFrames { FrameCard(live: live) }
        }
    }
}

/// Minutes as "1 h 14 min" or "35 min".
private func mins(_ sec: Double) -> String {
    let m = max(0, Int((sec / 60).rounded()))
    return m >= 60 ? "\(m / 60) h \(m % 60) min" : "\(m) min"
}

/// One figure under the turn: a small grey label over a big value.
private struct EnStat: View {
    let k, v: String
    @Environment(\.w) private var c
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Txt(k, T.rowSub, c.ink3, maxLines: 1)
            Txt(v, T.big(22), c.ink, maxLines: 1).monospacedDigit().minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Every turn still ahead, grouped by the place it's in (the town on a long ride, the area within a city), so the
/// route reads as a few stops rather than one long list. The group you're in is open; tap the others to open them.
private struct TurnTimeline: View {
    let steps: [AppleNav.Step]
    let idx: Int
    let stepMeters: Double
    let f: Fmt
    let places: [Int: (town: String, area: String)]
    let eta: Int
    @Environment(\.w) private var c
    @State private var open: Set<String> = []

    private struct Item: Identifiable { let id: Int; let st: AppleNav.Step }
    private struct Group: Identifiable { let id: String; let name: String; var items: [Item] }

    private func groups(_ ahead: [(Int, AppleNav.Step)]) -> [Group] {
        // A ride that stays in one town groups by area; otherwise by town.
        let towns = Set(ahead.compactMap { places[$0.0]?.town }.filter { !$0.isEmpty })
        let byArea = towns.count <= 1
        var out: [Group] = []
        for (i, st) in ahead {
            let p = places[i]
            let name = (byArea ? p?.area : p?.town).flatMap { $0.isEmpty ? nil : $0 } ?? (out.last?.name ?? "Ahead")
            if out.last?.name == name { out[out.count - 1].items.append(Item(id: i, st: st)) }
            else { out.append(Group(id: "\(i)-\(name)", name: name, items: [Item(id: i, st: st)])) }
        }
        return out
    }

    var body: some View {
        let ahead = steps.enumerated().filter { $0.offset > idx }.map { ($0.offset, $0.element) }
        let base = steps.indices.contains(idx) ? steps[idx].at : 0
        let away: (AppleNav.Step) -> Double = { max(0, $0.at - base + stepMeters) }
        let gs = groups(ahead)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(gs.enumerated()), id: \.element.id) { gi, g in
                let isOpen = gi == 0 || open.contains(g.name)
                let (fv, fu) = distText(away(g.items.first!.st), f)
                // The place, how far until it starts, and how many turns it holds.
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Txt(g.name, T.rowTitle.with(size: 16), c.ink, maxLines: 1)
                        Txt(gi == 0 ? "Now · \(g.items.count) turn\(g.items.count == 1 ? "" : "s")" : "In \(fv) \(fu) · \(g.items.count) turn\(g.items.count == 1 ? "" : "s")", T.rowSub, c.ink3, maxLines: 1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if gi > 0 { Ic("chev", size: 15, tint: c.ink3).rotationEffect(.degrees(isOpen ? 90 : 0)) }
                }
                .padding(.top, gi == 0 ? 2 : 18).padding(.bottom, 6)
                .contentShape(Rectangle())
                .onTapGesture {
                    guard gi > 0 else { return }
                    withAnimation(Motion.spring(380)) { if open.contains(g.name) { open.remove(g.name) } else { open.insert(g.name) } }
                }
                .accessibilityAddTraits(gi > 0 ? .isButton : [])
                if isOpen {
                    ForEach(Array(g.items.enumerated()), id: \.element.id) { k, e in
                        let (v, u) = distText(away(e.st), f)
                        let last = e.st.maneuver == "DESTINATION_REACHED"
                        VStack(spacing: 0) {
                            if k > 0 { Hairline(start: 74) }
                            if last {
                                // The finish, in green: the place big, then how far, when, and how long from here.
                                VStack(alignment: .leading, spacing: 16) {
                                    HStack(alignment: .center, spacing: 16) {
                                        TurnArrow(glyph: "destination", faint: 0.25, sw: 9)
                                            .frame(width: 40, height: 50)
                                            .frame(width: 68, height: 68)
                                            .background(c.sage.opacity(0.2), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                                        VStack(alignment: .leading, spacing: 2) {
                                            Txt("Destination", T.rowSub.with(weight: 600), c.sageInk, maxLines: 1)
                                            Txt(ShortTurn.parts(e.st.say, maneuver: e.st.maneuver).name, T.rowTitle.with(size: 20, lineHeight: 25), c.ink, maxLines: 2)
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                    HStack(spacing: 0) {
                                        EnStat(k: "Arrive", v: tShort(eta))
                                        EnStat(k: "Distance", v: "\(v) \(u)")
                                        EnStat(k: "Time", v: mins(Double(eta - nowMs()) / 1000))
                                    }
                                }
                                .padding(18)
                                .background(c.sage.opacity(0.10), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(c.sage.opacity(0.35), lineWidth: 1))
                                .padding(.top, 10)
                            } else {
                            HStack(alignment: .center, spacing: 16) {
                                TurnArrow(glyph: Maneuvers.of(e.st.maneuver).glyph, exit: e.st.exit, faint: 0.25, sw: 9)
                                    .frame(width: 34, height: 42)
                                    .frame(width: 58, height: 58)
                                    .background(c.raised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(alignment: .lastTextBaseline, spacing: 3) {
                                        Txt(v, T.big(22), c.ink, maxLines: 1).monospacedDigit()
                                        Txt(u, T.rowSub, c.ink3)
                                    }
                                    TurnSay(say: e.st.say, maneuver: e.st.maneuver, exit: e.st.exit, style: T.body.with(size: 16, lineHeight: 22))
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.vertical, 12)
                            }
                        }
                        // A passed turn slides up and out; the rest move up smoothly.
                        .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 16)), removal: .opacity.combined(with: .offset(y: -24))))
                    }
                }
                if gi < gs.count - 1 { Hairline() .padding(.top, 6) }
            }
            if ahead.isEmpty { Txt("Nothing after this. You’re nearly there.", T.row, c.ink3) }
        }
        // Same left edge as the "Next turns" heading above, now the list sits on the page rather than in a card.
        .padding(.horizontal, 14)
        .animation(Motion.spring(450), value: idx)
    }
}

private struct RouteKv: View {
    let k, v: String
    @Environment(\.w) private var c
    var body: some View {
        HStack {
            Txt(k, T.row.with(size: 15), c.ink3).frame(maxWidth: .infinity, alignment: .leading)
            Txt(v, T.row.with(size: 15, weight: 500), c.ink)
        }
        .padding(.vertical, 8)
    }
}

/// .range-scale: a ruler (major ticks every sixth, minor every thirtieth) over 0 · 1.5 km · 3 km in 10 pt mono.
struct RangeScale: View {
    @Environment(\.w) private var c
    var body: some View {
        let minor = c.ink4, major = c.ink3
        VStack(spacing: 4) {
            Canvas { ctx, size in
                for i in 0...30 {
                    let x = (size.width - 1) * CGFloat(i) / 30
                    ctx.fill(Path(CGRect(x: x, y: 2, width: 1, height: 6)), with: .color(minor))
                }
                for i in 0...6 {
                    let x = (size.width - 1.5) * CGFloat(i) / 6
                    ctx.fill(Path(CGRect(x: x, y: 0, width: 1.5, height: 10)), with: .color(major))
                }
            }
            .frame(height: 10)
            let st = T.plate.with(size: 10, lineHeight: 14, tracking: 0)
            HStack {
                Txt("0", st, c.ink3)
                Spacer()
                Txt("1.5 km", st, c.ink3)
                Spacer()
                Txt("3 km", st, c.ink3)
            }
        }
        .padding(.top, 2)
        .accessibilityHidden(true)
    }
}

/// .range: a 6 pt track, ink up to the value and seg-off after it, under a 28 × 22 pill thumb (soft vertical
/// gradient, two grip lines, inset highlight, layered shadow) that swells to 1.1 × 1.14 while held. Drag or tap anywhere.
struct WSlider: View {
    let value: Double
    let label: String
    let onChange: (Double) -> Void
    @State private var held = false
    @Environment(\.w) private var c

    init(value: Double, label: String, onChange: @escaping (Double) -> Void) { self.value = value; self.label = label; self.onChange = onChange }

    var body: some View {
        let v = min(max(value, 0), 1)
        let dark = c.dark
        GeometryReader { g in
            let w = g.size.width
            let track = w - 28
            ZStack(alignment: .leading) {
                Capsule().fill(c.segOff).frame(height: 6)
                Capsule().fill(c.ink).frame(width: 14 + track * CGFloat(v), height: 6)
                Thumb(dark: dark)
                    .frame(width: 28, height: 22)
                    .scaleEffect(x: held ? 1.1 : 1, y: held ? 1.14 : 1)
                    .animation(Motion.spring(200), value: held)
                    .offset(x: track * CGFloat(v))
            }
            .frame(width: w, height: 32)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { d in held = true; onChange(Double(min(max((d.location.x - 14) / max(track, 1), 0), 1))) }
                    .onEnded { _ in held = false }
            )
        }
        .frame(height: 32)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue("\(Int((v * 100).rounded())) percent")
        .accessibilityAdjustableAction { dir in
            switch dir {
            case .increment: onChange(min(1, v + 1.0 / 30))
            case .decrement: onChange(max(0, v - 1.0 / 30))
            @unknown default: break
            }
        }
    }
}

private struct Thumb: View {
    let dark: Bool
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        let mid = dark ? Color(argb: 0xFFEDEAE4) : Color(argb: 0xFFF7F5F1)
        let end = dark ? Color(argb: 0xFFD2CEC6) : Color(argb: 0xFFE4E0D9)
        shape
            .fill(LinearGradient(stops: [.init(color: .white, location: 0), .init(color: mid, location: 0.55), .init(color: end, location: 1)], startPoint: .top, endPoint: .bottom))
            .overlay(shape.strokeBorder(Color.black.opacity(0.14), lineWidth: 0.5))
            .overlay(
                Canvas { ctx, size in
                    let px = size.width / 28
                    let h = 13 * px, top = (size.height - h) / 2
                    // the inset top highlight, then the two grips, each a dark line with a bright edge
                    ctx.fill(Path(CGRect(x: 9 * px, y: 0, width: 10 * px, height: px)), with: .color(.white.opacity(0.9)))
                    for x0 in [10.0, 15.2] {
                        let x = CGFloat(x0) * px
                        ctx.fill(Path(CGRect(x: x, y: top, width: 2 * px, height: h)), with: .color(.black.opacity(0.34)))
                        ctx.fill(Path(CGRect(x: x + 2 * px, y: top, width: 0.8 * px, height: h)), with: .color(.white.opacity(0.95)))
                    }
                }
            )
            .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
    }
}

/// "turn-test": pick a turn, slide its distance, add a street, send it.
@MainActor
func routeSheet(_ key: String, _ x: SheetCtx) -> SheetSpec? {
    guard key == "turn-test" else { return nil }
    return SheetSpec("Test one turn", "Route") { TurnTestBody() }
}

private struct TurnTestBody: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    @State private var street = ""
    @State private var loaded = false

    var body: some View {
        let f = m.fmt()
        let t = m.live.turn
        let sel = Maneuvers.of(t.maneuver)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(Maneuvers.GROUPS.enumerated()), id: \.offset) { _, g in
                Txt(g.0, T.rowTitle, c.ink).padding(.top, 20).padding(.bottom, 8)
                let all = g.1.map { Maneuvers.of($0) }
                let rows = stride(from: 0, to: all.count, by: 4).map { Array(all[$0..<min($0 + 4, all.count)]) }
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    HStack(spacing: 8) {
                        ForEach(row, id: \.key) { mv in ManeuverCell(mv: mv, on: mv.key == sel.key) { var x = t; x.maneuver = mv.key; m.setTurn(x) } }
                        ForEach(0..<(4 - row.count), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                    }
                    .padding(.bottom, 8)
                }
            }
            Gap(20)
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Txt("Distance", T.eyebrow, c.ink3).frame(maxWidth: .infinity, alignment: .leading)
                    Txt("\(f.num(t.m)) m", T.plate.with(size: 13), c.ink2)
                }
                Gap(12)
                WSlider(value: Double(t.m) / 3000, label: "Distance") { v in m.uiTick(v); var x = m.live.turn; x.m = Int((v * 300).rounded()) * 10; m.setTurn(x) }
                RangeScale()
                if sel.glyph.hasPrefix("roundabout") {
                    Txt("Roundabout exit", T.eyebrow, c.ink3).padding(.top, 16).padding(.bottom, 8)
                    HStack(spacing: 6) {
                        ForEach(1...7, id: \.self) { e in Chip("\(e)", on: t.exit == e) { var x = t; x.exit = e; m.setTurn(x) } }
                    }
                }
                FormField("Street · \(street.count)/31") {
                    Input($street, placeholder: "Outer Ring Road", label: "Street", caps: .words, maxLength: 31)
                        .onChange(of: street) { _, v in var x = m.live.turn; x.street = v; m.setTurn(x) }
                }
            }
            .padding(18)
            .card(20, color: c.raised)
            Gap(20)
            Btn("Send to bike", kind: .accent, fill: true) { nav.close(); m.sendTurn() }
        }
        .onAppear { guard !loaded else { return }; loaded = true; street = m.live.turn.street }
    }
}

private struct ManeuverCell: View {
    let mv: Maneuver
    let on: Bool
    let action: () -> Void
    @Environment(\.w) private var c
    var body: some View {
        VStack(spacing: 6) {
            TurnArrow(glyph: mv.glyph, faint: 0.3, sw: 9).frame(width: 28, height: 34)
            Txt(mv.label, T.rowSub.with(size: 11.5, weight: on ? 600 : 400, lineHeight: 14), on ? c.ink : c.ink2, maxLines: 2)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 10).padding(.horizontal, 4)
        .frame(maxWidth: .infinity)
        .background(on ? c.ink.opacity(0.08) : c.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .background(on ? c.accent.opacity(0.06) : .clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .pressable(label: mv.label, action: action)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The three steps behind "How this works" on the Route tab.
struct HowToSteps: View {
    let srcName: String
    var body: some View {
        NumberedSteps([
            ("Ride with Waylink:", " pick a place and turns go to your bike."),
            ("Rehearse a route", " to see how turns look on your bike’s display before you ride."),
            ("Test one turn", " to check a single arrow and distance on the display."),
        ])
    }
}

/// Numbered steps in a card: a bold lead and the rest in grey, as the route how-to.
struct NumberedSteps: View {
    let steps: [(String, String)]
    @Environment(\.w) private var c
    init(_ steps: [(String, String)]) { self.steps = steps }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(steps.enumerated()), id: \.offset) { i, st in
                HStack(alignment: .top, spacing: 12) {
                    Txt("\(i + 1)", T.chip.with(size: 12.5, lineHeight: 12.5), c.bg)
                        .frame(width: 24, height: 24)
                        .background(c.ink, in: Circle())
                        .padding(.top, 1)
                    (Text(st.0).bold().foregroundColor(c.ink) + Text(st.1).foregroundColor(c.ink2))
                        .tstyle(T.row.with(size: 15, lineHeight: 22.5))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 18)
        .card(20)
    }
}

/// Set false to hide the Fake ride button (it can move to developer settings later).
/// Fake ride shows on En route only when Settings › Developer turns it on (Krishna, 12-21).
var SHOW_FAKE_RIDE: Bool { UserDefaults.standard.bool(forKey: "devFakeRide") }

/// The guidance that replaces the arrival figures near a turn that needs care: amber, or green for the finish.
struct AttentionRow: View {
    let a: ShortTurn.Parts
    var done = false
    var big = false
    @Environment(\.w) private var c
    var body: some View {
        let tint = done ? c.sage : c.amber
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 2, style: .continuous).fill(tint).frame(width: 4)
            VStack(alignment: .leading, spacing: 3) {
                Txt(a.lead, T.big(big ? 30 : 26), done ? c.sageInk : c.ink, maxLines: 1).minimumScaleFactor(0.7)
                if !a.name.isEmpty { Txt(a.name, T.body.with(size: big ? 18 : 16, lineHeight: big ? 23 : 21), c.ink2, maxLines: 2) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 12).padding(.horizontal, 12)
        .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// After the finish: where you got to and how the ride went, until you close it.
private struct ArrivedCard: View {
    let a: AppModel.Arrival
    let onClose: () -> Void
    @EnvironmentObject var m: AppModel
    @Environment(\.w) private var c
    var body: some View {
        let f = m.fmt()
        let (dv, du) = distText(a.meters, f)
        let avg = a.seconds > 30 ? a.meters / a.seconds * 3.6 : 0
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 16) {
                TurnArrow(glyph: "destination", sw: 9).frame(width: 40, height: 50)
                    .frame(width: 72, height: 72)
                    .background(c.sage.opacity(0.2), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Txt(a.demo ? "Fake ride finished" : "You’ve arrived", T.rowSub.with(weight: 600), c.sageInk, maxLines: 1)
                    Txt(a.name, T.big(26), c.ink, maxLines: 2).minimumScaleFactor(0.7)
                    Txt("at \(tShort(a.at))", T.row, c.ink3, maxLines: 1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Ic("x", size: 16, tint: c.ink3).frame(width: 36, height: 36).pressable(label: "Close", action: onClose)
            }
            Hairline()
            HStack(spacing: 0) {
                EnStat(k: "Ridden", v: "\(dv) \(du)")
                EnStat(k: "Ride time", v: mins(a.seconds))
                EnStat(k: "Average", v: avg > 0 ? "\(Int(avg.rounded())) km/h" : "–")
            }
        }
        .padding(20)
        .background(c.sage.opacity(0.10), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(c.sage.opacity(0.35), lineWidth: 1))
        .transition(.opacity.combined(with: .scale(scale: 0.97)))
    }
}
