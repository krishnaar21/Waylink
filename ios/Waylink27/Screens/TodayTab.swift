import SwiftUI
import WaylinkCore

/// Today: the bike, what needs doing, quick actions and the readings.
struct TodayTab: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell

    var body: some View {
        let s = m.s, live = m.live, f = m.fmt(), v = s.vehicle
        let list = sortedService(v)
        let verdict = verdictOf(list)
        let fs = fuelStats(v)
        let good = verdict.over == 0 && verdict.soon == 0 && !fs.onReserve
        let urgent = Array(list.filter { $0.st.status != .OK }.prefix(4))
        let shown = Array((urgent.isEmpty ? list : urgent).prefix(6))
        let demo = s.sample || live.simulated || live.scenario != nil
        GScreen(Date.now.formatted(.dateTime.weekday(.wide)),
                subtitle: demo ? "Demo mode" : Date.now.formatted(.dateTime.day().month(.wide)),
                refresh: { m.pullRefresh(tab: "today") }) {
            HStack(spacing: 8) {
                GCircle(icon: "magnifyingglass", label: "Search") { nav.openKey("search") }
                GCircle(icon: "plus", label: "Quick actions") { nav.openSheet("quick") }.accessibilityIdentifier("fab")
                GCircle(icon: "sos", label: "Emergency SOS", tint: .red) { nav.openSheet("sos") }
            }
        } content: {
            Attention27()
            if let sc = live.scenario { PreviewBanner(kind: sc) { m.setScenario(nil) } }
            BikeHero(good: good)
            if !good { VerdictCard(verdict: verdict, reserve: fs.onReserve, range: fs.range, f: f) { nav.goPage("logbook") } }
            if s.settings.fuelNudge, let range = fs.range, fs.onReserve || range < 50 {
                FuelNudge27(range: range, f: f, browse: { nav.openKey("nearby:fuel") }, go: { nav.openKey("fuel-go") })
            }
            if let last = s.alerts.missed.last {
                GGroup {
                    GRow(title: "\(s.alerts.missed.count) missed", sub: last.name, icon: "missed", tint: .red) { nav.goTab(.alerts) }
                }
            }

            GTitle(urgent.isEmpty ? "Coming up" : "Do these first") { Button("See all") { nav.goPage("logbook") } }
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(shown, id: \.item.id) { r in
                        DueCard(r: r, f: f) { nav.openSheet("svc:\(r.item.id)") }
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollClipDisabled()
            if DummyAds.top(s) { AdBanner(slot: 0) { nav.openKey(DummyAds.REMOVE) } }

            GTitle("Quick actions")
            QuickGrid27 { nav.openKey($0) }

            GTitle("Readings") { Text(s.model.series).foregroundStyle(.secondary) }
            Readings27(fs: fs)
            if DummyAds.top(s) { AdBanner(slot: 5) { nav.openKey(DummyAds.REMOVE) }.padding(.top, 10) }
            Label("Everything stays on this phone. No account, no cloud.", systemImage: "lock")
                .font(.footnote).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity).padding(.top, 16)
        }
    }
}

/// A capsule under the title when something needs the rider (permissions, Bluetooth off, offline). Tap to fix it.
struct Attention27: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @State private var beat = 0
    var body: some View {
        let _ = beat
        Group {
            if let a = attentionOf(m.s, m.live, m) {
                Button { if !a.key.isEmpty { nav.openKey(a.key) } } label: {
                    Label(a.text, systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 14).padding(.vertical, 8)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.tint(.orange.opacity(0.25)).interactive(), in: Capsule())
                .disabled(a.key.isEmpty)
            }
        }
        .task {
            Perms.refresh { beat += 1 }
            while !Task.isCancelled { try? await Task.sleep(nanoseconds: 10_000_000_000); Perms.refresh { beat += 1 } }
        }
    }
}

/// Developer preview states: a banner to leave them.
struct PreviewBanner: View {
    let kind: String
    let exit: () -> Void
    var body: some View {
        HStack {
            Label(kind == "empty" ? "Previewing: empty" : "Previewing: edge cases", systemImage: "eye")
                .font(.subheadline.weight(.medium))
            Spacer()
            GButton(title: "Exit", small: true, action: exit)
        }
        .padding(14).card27(22, tint: .indigo)
    }
}

/// The bike: its picture, name, odometer and plate, with the Bluetooth link and one action.
private struct BikeHero: View {
    let good: Bool
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell

    var body: some View {
        let s = m.s, v = s.vehicle, f = m.fmt()
        VStack(spacing: 0) {
            Button { nav.openSheet("garage") } label: {
                HStack(spacing: 16) {
                    BikeArt(radius: 22, colour: v.colour, photo: v.photo).frame(width: 104, height: 104)
                        .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(vehicleTitle(s)).font(.title2.weight(.bold)).lineLimit(1).minimumScaleFactor(0.8)
                        Text("\(v.nickname.isBlank ? s.model.series : modelName(s, s.model)) · \(f.short(v.odo)) km")
                            .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                        Text(v.plate.ifBlank("No number plate").uppercased())
                            .font(.caption.monospaced().weight(.semibold))
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
                            .padding(.top, 4)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.up.chevron.down").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                }
                .padding(14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(vehicleTitle(s)). Switch vehicle")
            if v.display {
                Rectangle().fill(Color.primary.opacity(0.09)).frame(height: 0.5).padding(.horizontal, 16)
                LinkRow27(good: good)
            }
        }
        .card27(GK.radius)
    }
}

/// The Bluetooth link in one row: state, and the one thing to do next.
struct LinkRow27: View {
    let good: Bool
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell

    var body: some View {
        let s = m.s, live = m.live
        let st = live.link
        let connected = st == .connected
        let known = s.vehicle.bike.id != nil
        let name = vehicleTitle(s)
        let busy = st == .connecting || st == .scanning || st == .reconnecting
        let (title, sub): (String, String) = {
            switch st {
            case .connected: return ("Connected", live.simulated ? "Simulated" : live.linkName ?? s.vehicle.bike.name ?? "Bike cluster")
            case .connecting: return ("Connecting", "Linking with \(name)")
            case .scanning: return ("Pick your bike", "Choose it in the Bluetooth list")
            case .reconnecting: return ("Searching", "Switch on the ignition")
            case .idle: return known ? ("Not connected", "Paired") : ("No bike linked", "Pair once, then it’s automatic")
            }
        }()
        HStack(spacing: 12) {
            Button { nav.openSheet("pair") } label: {
                HStack(spacing: 12) {
                    Image(systemName: good ? "checkmark.seal.fill" : connected ? "dot.radiowaves.left.and.right" : "antenna.radiowaves.left.and.right.slash")
                        .font(.title3)
                        .foregroundStyle(good || connected ? Color.green : busy ? Color.orange : Color.secondary)
                        .symbolEffect(.variableColor.iterative, isActive: busy)
                        .frame(width: 30)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(good ? "Road ready" : title).font(.headline)
                        Text(good ? (st == .idle ? title : "\(title) · \(sub)") : sub).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Bike link: \(title). Details")
            if connected {
                GButton(title: "Ride", icon: "speedometer", small: true) { m.openRideMode(true) }
            } else if busy {
                GButton(title: st == .connecting ? "Cancel" : "Stop", kind: .secondary, small: true) { m.disconnect() }
            } else if known {
                GButton(title: "Connect", small: true) { m.reconnect() }
            } else {
                GButton(title: "Pair", small: true) { nav.openSheet("pair-intro") }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
    }
}

/// What the service list says, coloured by the worst job.
private struct VerdictCard: View {
    let verdict: Verdict
    let reserve: Bool
    let range: Double?
    let f: Fmt
    let open: () -> Void
    var body: some View {
        let tone: Color = reserve || verdict.over > 0 ? .red : .orange
        let line = reserve ? "On reserve, about \(f.num(range)) km left." + (verdict.over + verdict.soon > 0 ? " \(verdict.line)" : "") : verdict.line
        Button(action: open) {
            HStack(alignment: .top, spacing: 14) {
                GIcon(key: reserve ? "fuel" : "wrench", tint: tone)
                VStack(alignment: .leading, spacing: 6) {
                    Text(reserve ? "Low fuel" : verdict.word).font(.headline)
                    Text(line).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 3) {
                        ForEach(Array(verdict.bar.enumerated()), id: \.offset) { _, d in
                            Capsule().fill(d.color.gradient).frame(height: 5).shadow(color: d.color.opacity(0.5), radius: 3)
                        }
                    }
                    .padding(.top, 4)
                }
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .padding(16)
            .card27(24, tint: tone)
            .contentShape(Rectangle())
        }
        .buttonStyle(GPress(highlight: false))
    }
}

private struct FuelNudge27: View {
    let range: Double
    let f: Fmt
    let browse: () -> Void
    let go: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Fuel up soon").font(.headline)
                    Text("About \(f.num(range, 0)) km left in the tank").font(.subheadline).foregroundStyle(.secondary)
                }
            } icon: { GIcon(key: "fuel", tint: .orange) }
            HStack {
                GButton(title: "Pumps nearby", kind: .secondary, full: true, small: true, action: browse)
                GButton(title: "Take me to one", full: true, small: true, action: go)
            }
        }
        .padding(16)
        .card27(24, tint: .orange)
    }
}

/// A service job due soon: how much is left, and a gauge of how used up it is.
struct DueCard: View {
    let r: ServiceRow
    let f: Fmt
    let open: () -> Void
    var body: some View {
        let st = r.st
        let over = st.status == .OVERDUE
        let (value, unit): (String, String) = {
            if over && st.overdueKm > 0 { return (f.short(st.overdueKm), "km late") }
            if over { return (f.short(Double(st.overdueDays)), st.overdueDays == 1 ? "day late" : "days late") }
            if st.byTime || st.remKm == nil { return (f.short(st.remDays.map(Double.init)), st.remDays == 1 ? "day left" : "days left") }
            return (f.short(st.remKm), "km left")
        }()
        Button(action: open) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    RowIcon(key: r.item.icon, tint: st.status.color)
                    Spacer()
                    GChip(text: st.status.label, tint: st.status == .OK ? nil : st.status.color)
                }
                Spacer(minLength: 0)
                Metric(value: value, unit: unit, style: .title)
                Text(r.item.name).font(.subheadline.weight(.medium)).foregroundStyle(.secondary).lineLimit(1)
                GMeter(value: st.frac, tint: st.status.color)
            }
            .padding(16)
            .frame(width: 220, height: 168, alignment: .leading)
            .card27(24, tint: st.status == .OK ? nil : st.status.color)
            .contentShape(Rectangle())
        }
        .buttonStyle(GPress(highlight: false))
        .accessibilityElement(children: .combine)
    }
}

/// Quick actions: four glass buttons to a row, each with a short name.
private struct QuickGrid27: View {
    let go: (String) -> Void
    @EnvironmentObject var m: AppModel
    var body: some View {
        let s = m.s
        let links = QuickLinks.ORDER.compactMap { QuickLinks.build($0, s, m.live, m.fmt(), Perms.needed(s, m)) }
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 16) {
            ForEach(links) { l in
                Button { go(l.go) } label: {
                    VStack(spacing: 8) {
                        SymbolIcon(l.icon, color: .primary)
                            .font(.title3.weight(.medium))
                            .frame(width: 62, height: 62)
                            .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                            .overlay(alignment: .topTrailing) {
                                if let d = l.dot { Circle().fill(d ? Color.green : Color.red).frame(width: 10, height: 10).offset(x: -2, y: 2) }
                            }
                        Text(l.short).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(l.title), \(l.sub)")
            }
        }
        .padding(.vertical, 4)
    }
}

/// Odometer, trips, speed, fuel and range in a grid of tiles.
private struct Readings27: View {
    let fs: FuelStats
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    var body: some View {
        let s = m.s, live = m.live, f = m.fmt(), v = s.vehicle
        VStack(spacing: 10) {
            Tile(label: "Odometer", icon: "gauge.with.needle", action: { nav.openSheet("odo") }) {
                Metric(value: f.big(v.odo.rounded(.down)), unit: "km", style: .largeTitle)
            }
            Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                GridRow {
                    Tile(label: "Trip A", icon: "a.circle", action: { nav.openSheet("trip:A") }) { Metric(value: f.tripv(v.tripA.km), unit: "km") }
                    Tile(label: "Trip B", icon: "b.circle", action: { nav.openSheet("trip:B") }) { Metric(value: f.tripv(v.tripB.km), unit: "km") }
                    Tile(label: "Speed", icon: "speedometer", action: nil) { Metric(value: f.num(live.speed), unit: "km/h") }
                }
                GridRow {
                    Tile(label: "Fuel", icon: "fuelpump", action: { nav.goPage("fuel") }) {
                        GMeter(value: Double(fs.bars ?? 0) / 6, tint: fs.onReserve ? .red : .green, height: 8)
                            .padding(.vertical, 10)
                            .accessibilityLabel("Fuel \(fs.bars ?? 0) of 6 bars")
                    }
                    Tile(label: "Range", icon: "road.lanes", action: { nav.goPage("fuel") }) { Metric(value: fs.range.map { "≈" + f.num($0) } ?? "—", unit: "km") }
                    if let e = live.engine {
                        Tile(label: "Engine", icon: "thermometer.medium", action: nil) { Metric(value: "\(e)", unit: "°C") }
                    } else {
                        Tile(label: "Phone", icon: "iphone", action: nil) { Metric(value: PhoneStatus.read().battery.map { "\($0)" } ?? "—", unit: "%") }
                    }
                }
            }
        }
    }

    private struct Tile<V: View>: View {
        let label: String
        let icon: String
        let action: (() -> Void)?
        @ViewBuilder let value: () -> V
        var body: some View {
            let inner = VStack(alignment: .leading, spacing: 6) {
                Label(label, systemImage: icon).font(.caption.weight(.medium)).foregroundStyle(.secondary).lineLimit(1)
                value()
            }
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .topLeading)
            .padding(14)
            .card27(22)
            .contentShape(Rectangle())
            if let action {
                Button(action: action) { inner }.buttonStyle(GPress(highlight: false))
            } else {
                inner.accessibilityElement(children: .combine)
            }
        }
    }
}
