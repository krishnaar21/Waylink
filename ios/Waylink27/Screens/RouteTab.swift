import SwiftUI
import WaylinkCore

func minutes27(_ sec: Double) -> String {
    let m = max(0, Int((sec / 60).rounded()))
    return m >= 60 ? "\(m / 60) h \(m % 60) min" : "\(m) min"
}

/// Route: plan a ride, or the turn you're on while one runs.
struct RouteTab: View {
    @EnvironmentObject var m: AppModel
    var body: some View {
        if let n = m.live.nav { EnRoute27(n: n) } else { Planner27() }
    }
}

private struct Planner27: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @State private var dest = ""
    @State private var pickLat: Double? = nil
    @State private var pickLng: Double? = nil
    @State private var pickFor: String? = nil
    @State private var hits: [PlaceSearch.Hit] = []
    @State private var searching = false
    @State private var empty: String? = nil
    @State private var trying = false
    @FocusState private var focused: Bool

    private var near: (Double, Double)? {
        let s = m.s
        if let w = s.profile.weatherAt { return (w.lat, w.lon) }
        if let p = s.vehicle.parking { return (p.lat, p.lng) }
        return nil
    }
    private var picked: Bool { pickLat != nil && pickLng != nil && pickFor == dest.trimmed }

    private func rideWaylink() {
        let d = dest.trimmed
        if d.isEmpty { m.toast("Where to?"); focused = true; return }
        focused = false
        if picked && NavApps.alreadyThere(pickLat, pickLng) { m.toast("You’re already there."); return }
        if picked, let la = pickLat, let ln = pickLng { m.rideWithWaylink(lat: la, lng: ln, name: d); return }
        if GeoLink.isLink(d) {
            if let g = GeoLink.parse(d) { m.rideWithWaylink(lat: g.0, lng: g.1, name: "the pinned place") }
            else { m.toast("Waylink can’t read that link. Pick a place from the search, or open it in \(MapsApp.name).") }
            return
        }
        m.rideWithWaylink(query: d)
    }

    private func pick(_ label: String, _ lat: Double?, _ lng: Double?) {
        dest = label; hits = []
        if let lat, let lng { pickLat = lat; pickLng = lng; pickFor = label.trimmed }
        focused = false
    }

    var body: some View {
        let s = m.s, live = m.live, f = m.fmt()
        let q = dest.trimmed
        let mine = q.count >= 2 && !picked ? Array(s.places.filter { $0.name.localizedCaseInsensitiveContains(q) || $0.address.localizedCaseInsensitiveContains(q) }.prefix(3)) : []
        GScreen("Route", subtitle: "Turns on your bike", refresh: { m.pullRefresh(tab: "route") }) {
            GCircle(icon: "plus", label: "Add a place") { nav.openSheet("place:new") }
        } content: {
            Attention27()
            if let a = m.arrival {
                Arrived27(a: a) { withAnimation(.spring(duration: 0.4)) { m.arrival = nil } }
                    .padding(16).card27(GK.radius, tint: .green)
            }
            GTitle("Where to?")
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").font(.body.weight(.semibold)).foregroundStyle(.secondary)
                    TextField("Search, or paste a Maps link", text: $dest)
                        .textInputAutocapitalization(.words)
                        .submitLabel(.go)
                        .focused($focused)
                        .onSubmit(rideWaylink)
                        .onChange(of: dest) { _, x in
                            if let pf = pickFor, x.trimmed != pf { pickLat = nil; pickLng = nil; pickFor = nil }
                        }
                    if searching { ProgressView().controlSize(.small) }
                    if !dest.isEmpty {
                        Button("Clear", systemImage: "xmark.circle.fill") { dest = ""; hits = [] }
                            .labelStyle(.iconOnly).foregroundStyle(.tertiary).buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16).frame(minHeight: 52)
                .glassEffect(.regular.interactive(), in: Capsule())
                .overlay(Capsule().strokeBorder(Color.accentColor.opacity(focused ? 0.6 : 0), lineWidth: 1.5))
                .animation(.easeOut(duration: 0.2), value: focused)

                if !mine.isEmpty || !hits.isEmpty {
                    GGroup(inset: 52) {
                        ForEach(mine, id: \.id) { p in
                            Button { pick(p.address.ifBlank(p.name), p.lat, p.lng) } label: {
                                PlaceLabel(title: p.name, sub: p.address.isBlank ? nil : p.address, icon: p.kind == "home" ? "house.fill" : "mappin")
                            }
                            .buttonStyle(GPress())
                        }
                        ForEach(Array(hits.enumerated()), id: \.offset) { _, h in
                            Button { pick(h.label, h.lat, h.lng) } label: {
                                PlaceLabel(title: h.title, sub: h.detail.isEmpty ? nil : h.detail, icon: "mappin.and.ellipse")
                            }
                            .buttonStyle(GPress())
                        }
                    }
                }
                if let empty, !picked, q.count >= 3, hits.isEmpty, mine.isEmpty, !searching {
                    Text(empty).font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 6)
                }
                GButton(title: m.planning ? "Finding your route…" : "Ride with Waylink", icon: "location.north.line.fill", full: true) {
                    if !m.planning { rideWaylink() }
                }
                .disabled(m.planning)
                Text("Waylink plans the route with Apple Maps and sends each turn to your bike.")
                    .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 6)
            }

            GTitle("Saved places")
            GGroup { Places27() }

            GTitle("Try it")
            VStack(spacing: 0) {
                NavRow(title: "How this works", sub: "Plan, rehearse, then ride", icon: "info", tint: .blue) { nav.openSheet("route-howto") }
                Rectangle().fill(Color.primary.opacity(0.09)).frame(height: 0.5).padding(.leading, 60)
                Button { withAnimation(GK.spring) { trying.toggle() } } label: {
                    GRowBody(title: "Try it without riding", sub: "Rehearse a route or test one turn", icon: "play", tint: .green) {
                        Image(systemName: "chevron.down").font(.footnote.weight(.bold)).foregroundStyle(.tertiary)
                            .rotationEffect(.degrees(trying ? 180 : 0))
                    }
                }
                .buttonStyle(GPress())
                .accessibilityValue(trying ? "Expanded" : "Collapsed")
                if trying {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(Rehearsal.NAME).font(.headline)
                        Text("\(f.num(Rehearsal.totalMeters / 1000, 1)) km · \(Rehearsal.STEPS.count) turns · NH 44").font(.subheadline).foregroundStyle(.secondary)
                        HStack(spacing: 8) {
                            ForEach(Array(Rehearsal.STEPS.enumerated()), id: \.offset) { _, st in
                                TurnArrow(glyph: Maneuvers.of(st.maneuver).glyph, faint: 0.25, sw: 9).frame(width: 22, height: 28)
                            }
                        }
                        .accessibilityHidden(true)
                        GButton(title: "Start rehearsal", icon: "play.fill", small: true) { m.startRehearsal() }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .padding(.horizontal, 10)
                    let t = live.turn
                    let sel = Maneuvers.of(t.maneuver)
                    let rb = sel.glyph.hasPrefix("roundabout")
                    VStack(alignment: .leading, spacing: 12) {
                        Button { nav.openSheet("turn-test") } label: {
                            HStack(spacing: 12) {
                                TurnArrow(glyph: sel.glyph, exit: rb ? t.exit : 0, faint: 0.3, sw: 9).frame(width: 26, height: 30)
                                    .frame(width: 44, height: 44)
                                    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("Test one turn: \(sel.label)").font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                                    Text("\(f.num(t.m)) m" + (rb ? " · exit \(t.exit)" : "") + (t.street.isBlank ? "" : " · \(t.street)"))
                                        .font(.footnote).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text("Change").font(.subheadline.weight(.semibold)).foregroundStyle(.tint)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        GButton(title: "Send to bike", icon: "paperplane.fill", kind: .secondary, small: true) { m.sendTurn() }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .padding(.horizontal, 10).padding(.vertical, 10)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .padding(.vertical, 4)
            .card27(GK.rowRadius)
        }
        .scrollDismissesKeyboard(.interactively)
        .task(id: dest) { await suggest() }
    }

    private func suggest() async {
        let q = dest.trimmed
        if q.count < 3 || q == pickFor { hits = []; searching = false; empty = nil; return }
        try? await Task.sleep(nanoseconds: 450_000_000)
        if Task.isCancelled { return }
        searching = true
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

private struct PlaceLabel: View {
    let title: String
    let sub: String?
    let icon: String
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon).foregroundStyle(.red).frame(width: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).foregroundStyle(.primary).lineLimit(1)
                if let sub { Text(sub).font(.footnote).foregroundStyle(.secondary).lineLimit(1) }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .contentShape(Rectangle())
    }
}

/// Saved places: tap to open (navigate or edit), the arrow to go straight there.
private struct Places27: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    var body: some View {
        let order = ["home": 0, "work": 1]
        let places = m.s.places.sorted { a, b in
            let oa = order[a.kind] ?? 2, ob = order[b.kind] ?? 2
            return oa != ob ? oa < ob : a.added > b.added
        }
        ForEach(places, id: \.id) { p in
            HStack(spacing: 0) {
                Button { nav.openSheet("place-open:\(p.id)") } label: {
                    GRowBody(title: p.name,
                             sub: p.address.isBlank ? (p.lat != nil ? "Pinned spot" : "No address") : GeoLink.isLink(p.address) ? "Google Maps link" : p.address,
                             icon: p.kind == "home" ? "home" : p.kind == "work" ? "flag" : "pin",
                             tint: p.kind == "home" ? .blue : p.kind == "work" ? .brown : .red) { EmptyView() }
                }
                .buttonStyle(GPress())
                GCircle(icon: "location.north.line.fill", label: "Navigate to \(p.name)", size: 38) {
                    if !NavApps.go(MapsApp.source, p.address.ifBlank(p.name), p.lat, p.lng) { m.toast("No app can open maps.") }
                }
                .padding(.trailing, 12)
            }
        }
        Button { nav.openSheet("place:new") } label: {
            GRowBody(title: places.isEmpty ? "Add a place" : "Add another", icon: "plus", tint: .gray) { EmptyView() }
        }
        .buttonStyle(GPress())
    }
}

private struct Arrived27: View {
    let a: AppModel.Arrival
    let onClose: () -> Void
    @EnvironmentObject var m: AppModel
    var body: some View {
        let f = m.fmt()
        let (dv, du) = distText(a.meters, f)
        let avg = a.seconds > 30 ? a.meters / a.seconds * 3.6 : 0
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                Image(systemName: "flag.checkered").font(.title).foregroundStyle(.green)
                VStack(alignment: .leading, spacing: 2) {
                    Text(a.demo ? "Fake ride finished" : "You’ve arrived").font(.subheadline.weight(.semibold)).foregroundStyle(.green)
                    Text(a.name).font(.title2.weight(.bold)).lineLimit(2)
                    Text("at \(tShort(a.at))").font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                GCircle(icon: "xmark", label: "Close", size: 36, action: onClose)
            }
            HStack {
                Stat27(k: "Ridden", v: "\(dv) \(du)")
                Stat27(k: "Ride time", v: minutes27(a.seconds))
                Stat27(k: "Average", v: avg > 0 ? "\(Int(avg.rounded())) km/h" : "–")
            }
        }
    }
}

struct Stat27: View {
    let k, v: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(k).font(.caption).foregroundStyle(.secondary)
            Text(v).font(.system(.title3, design: .rounded, weight: .semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// A route running: the next turn, big, with how far and when you'll arrive; the turns after it below.
private struct EnRoute27: View {
    let n: Nav
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @State private var blinkOn = false

    var body: some View {
        let s = m.s, live = m.live, f = m.fmt()
        let man = Maneuvers.of(n.maneuver)
        let (dv, du) = distText(n.stepMeters, f)
        let (tv, tu) = distText(n.totalMeters, f)
        let linked = live.link == .connected
        let paused = live.navPaused && n.mode == "apple"
        let blink = n.stepMeters < 100 && !Motion.still
        let sub = n.mode == "rehearse" ? "Rehearsing a route" : n.mode == "apple" ? (m.appleRoute.map { $0.via.isEmpty ? "Waylink navigation" : "Via \($0.via)" } ?? "Waylink navigation") : "Testing one turn"
        GScreen("En route", subtitle: sub, refresh: { m.pullRefresh(tab: "route") }) {
            HStack(spacing: 8) {
                if n.mode == "apple" && SHOW_FAKE_RIDE {
                    Menu {
                        Button(m.demo ? "Stop fake ride" : "Start fake ride", systemImage: m.demo ? "stop.fill" : "play.fill") { m.toggleDemo() }
                        if m.demo { Button("Speed \(m.demoRate)×", systemImage: "hare") { m.cycleDemoRate() } }
                    } label: {
                        Image(systemName: m.demo ? "play.circle.fill" : "play.circle").font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(.primary).frame(width: 44, height: 44)
                            .glassEffect(.regular.interactive(), in: Circle())
                    }
                    .accessibilityLabel("Fake ride")
                }
                GButton(title: "End", icon: "xmark", kind: .danger, small: true) { m.endNav(); m.toast("Navigation ended.") }
            }
        } content: {
            VStack(alignment: .leading, spacing: 14) {
                GChip(text: paused ? "Paused · moves on when you do" : linked ? "On the bike" : "Phone only · link the bike",
                      icon: paused ? "pause.fill" : linked ? "dot.radiowaves.left.and.right" : "iphone",
                      tint: paused ? .orange : linked ? .green : nil)
                HStack(alignment: .top) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(dv).font(.system(size: 80, weight: .bold, design: .rounded)).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.5).contentTransition(.numericText())
                        Text(du).font(.title2).foregroundStyle(.secondary)
                    }
                    Spacer()
                    TurnArrow(glyph: man.glyph, exit: n.exit)
                        .frame(width: 80, height: 100)
                        .opacity(blink && blinkOn ? 0.25 : 1)
                        .shadow(color: Color.accentColor.opacity(0.35), radius: 12)
                }
                TurnSay(say: n.say.ifEmpty(man.label), maneuver: n.maneuver, exit: n.exit, style: T.body.with(size: 22, lineHeight: 28))
                    .fixedSize(horizontal: false, vertical: true)
                if let att = n.mode == "apple" ? ShortTurn.attention(maneuver: n.maneuver, exit: n.exit, name: ShortTurn.parts(n.say, maneuver: n.maneuver, exit: n.exit).name, meters: n.stepMeters, say: n.say) : nil {
                    AttentionRow(a: att, done: n.maneuver == "DESTINATION_REACHED")
                } else {
                    Rectangle().fill(Color.primary.opacity(0.09)).frame(height: 0.5)
                    HStack {
                        Stat27(k: "Arrive", v: tShort(n.eta))
                        Stat27(k: "Left", v: "\(tv) \(tu)")
                        if n.mode == "apple" { Stat27(k: "Time", v: minutes27(Double(n.eta - nowMs()) / 1000)) }
                    }
                }
            }
            .padding(20)
            .card27(32, tint: paused ? .orange : nil)
            .task(id: blink) {
                blinkOn = false
                while blink && !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 450_000_000)
                    withAnimation(.easeInOut(duration: 0.4)) { blinkOn.toggle() }
                }
            }

            if n.mode == "rehearse" {
                GTitle("Rehearsal")
                HStack(spacing: 10) {
                    GSegment(items: [1, 4, 16].map { ($0, "×\($0)") }, selection: live.navSpeed) { m.setNavSpeed($0) }
                    GButton(title: "Next", icon: "forward.fill", kind: .secondary, small: true) { m.nextTurn() }
                }
                GTitle("Turns")
                GGroup(inset: 66) {
                    ForEach(Array(Rehearsal.STEPS.enumerated()), id: \.offset) { i, st in
                        let (v, u) = distText(st.m, f)
                        TurnRow(glyph: Maneuvers.of(st.maneuver).glyph, title: st.say, sub: "\(v) \(u)", now: i == n.idx)
                            .opacity(i < n.idx ? 0.45 : 1)
                    }
                }
            } else if n.mode != "apple" {
                GPanel {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Distance to turn").foregroundStyle(.secondary)
                            Spacer()
                            Text("\(f.num(n.stepMeters.rounded())) m").font(.body.weight(.semibold)).monospacedDigit()
                        }
                        GSlider(value: n.stepMeters / 3000) { v in m.uiTick(v); m.setNavDistance((v * 300).rounded() * 10) }
                            .accessibilityLabel("Distance to turn")
                        Text("Under 100 m, the bike blinks the arrow.").font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }

            if n.mode == "apple", let r = m.appleRoute {
                if !m.routeOptions.isEmpty {
                    GTitle("Other routes")
                    GGroup {
                        ForEach(m.routeOptions, id: \.id) { o in
                            let diff = o.minutes - Int((Double(n.eta - nowMs()) / 60000).rounded())
                            NavRow(title: o.via.isEmpty ? "Another way" : "Via \(o.via)",
                                   sub: "\(f.num(o.km, 0)) km · \(diff > 0 ? "+\(diff) min" : diff < 0 ? "\(diff) min" : "same time")",
                                   icon: "route", tint: .indigo) { m.switchRoute(o.id) }
                        }
                    }
                }
                GTitle("Next turns")
                GGroup(inset: 66) {
                    let base = r.steps.indices.contains(n.idx) ? r.steps[n.idx].at : 0
                    ForEach(Array(r.steps.enumerated()).filter { $0.offset > n.idx }.prefix(30), id: \.offset) { i, st in
                        let (v, u) = distText(max(0, st.at - base + n.stepMeters), f)
                        let place = m.stepPlaces[i]
                        TurnRow(glyph: Maneuvers.of(st.maneuver).glyph, title: st.say.ifEmpty(Maneuvers.of(st.maneuver).label),
                                sub: "in \(v) \(u)" + ((place?.area ?? "").isEmpty ? "" : " · \(place!.area)"), now: false)
                    }
                }
            }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: n.idx)
    }
}

private struct TurnRow: View {
    let glyph: String
    let title: String
    let sub: String
    let now: Bool
    var body: some View {
        HStack(spacing: 14) {
            TurnArrow(glyph: glyph, faint: 0.25, sw: 10).frame(width: 22, height: 28)
                .frame(width: 38, height: 38)
                .background(now ? Color.accentColor.opacity(0.2) : Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(now ? .body.weight(.semibold) : .body).lineLimit(2)
                Text(sub).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}
