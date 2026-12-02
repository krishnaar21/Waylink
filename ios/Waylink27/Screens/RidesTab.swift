import Charts
import SwiftUI
import WaylinkCore

private let DOW3 = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
private let MON3 = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

/// Rides: the one recording now, the last twelve weeks as a chart, and every ride.
struct RidesTab: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @State private var confirmDelete: Trip? = nil

    var body: some View {
        let s = m.s, live = m.live, f = m.fmt(), v = s.vehicle
        let wk = periodStats(v.trips, from: weekStart())
        let mo = periodStats(v.trips, from: nowMs() - 30 * 86_400_000)
        let tot = v.trips.reduce(0) { $0 + $1.km }
        GScreen("Rides", subtitle: "\(plural(v.trips.count, "ride", "rides")) on \(vehicleTitle(s))", refresh: { m.pullRefresh(tab: "trips") }) {
            if live.rec == nil {
                GCircle(icon: "record.circle", label: "Record a ride", tint: .red) { nav.beginRec() }
            }
        } content: {
            if let r = live.rec {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        GChip(text: "Recording", icon: "record.circle", tint: .red).symbolEffect(.pulse)
                        Spacer()
                        TimelineView(.periodic(from: .now, by: 1)) { tl in
                            Text(clock(tl.date.timeIntervalSince1970 - Double(r.start) / 1000)).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                    Metric(value: f.num(r.km, 2), unit: "km", style: .largeTitle)
                    Text("\(f.num(live.speed)) km/h now · top \(f.num(r.top))").font(.subheadline).foregroundStyle(.secondary)
                    GButton(title: "End ride", icon: "stop.fill", kind: .danger, full: true) { nav.openSheet("rec-end") }
                }
                .padding(18)
                .card27(GK.radius, tint: .red)
            } else {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Ready when you are").font(.headline)
                        Text(s.settings.autoRecord ? "Rides record by themselves once the bike links." : "Record with your phone’s GPS.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                    GButton(title: "Record", icon: "record.circle.fill", kind: .danger, small: true) { nav.beginRec() }
                }
                .padding(16)
                .card27(GK.radius)
            }
            if live.rec == nil && DummyAds.top(s) { AdBanner(slot: 1) { nav.openKey(DummyAds.REMOVE) } }

            GTitle("All rides")
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Metric(value: "\(v.trips.count)", unit: v.trips.count == 1 ? "ride" : "rides", style: .largeTitle)
                        Spacer()
                        Metric(value: f.num(tot, tot < 100 ? 1 : 0), unit: "km", style: .title2)
                    }
                    Text(v.trips.isEmpty ? "Your rides will fill this in, one square a day." : v.trips.count > 1 ? "About \(f.num(tot / Double(v.trips.count), 0)) km a ride on \(vehicleTitle(s))." : "On \(vehicleTitle(s)).")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                RideCharts27()
            }
            .padding(16)
            .card27(GK.radius)

            HStack(spacing: 12) {
                Period27(label: "This week", p: wk, f: f)
                Period27(label: "Last 30 days", p: mo, f: f)
            }

            GTitle("Rides") { Text("Newest first").foregroundStyle(.secondary) }
            if v.trips.isEmpty {
                GEmpty(title: "No rides yet", text: "Your first ride shows up here, route and all.", icon: "road.lanes")
            } else {
                GGroup(inset: 92) {
                    ForEach(v.trips, id: \.id) { t in
                        Button { nav.openSheet("trip-detail:\(t.id)") } label: { RideRow27(t: t, f: f) }
                            .buttonStyle(GPress())
                            .contextMenu {
                                Button("Rename", systemImage: "pencil") { nav.openSheet("trip-rename:\(t.id)") }
                                Button("Delete", systemImage: "trash", role: .destructive) { confirmDelete = t }
                            }
                    }
                }
            }
            if DummyAds.rides(s) { AdBanner(slot: 0) { nav.openKey(DummyAds.REMOVE) } }
        }
        .confirmationDialog("Delete this ride?", isPresented: Binding(get: { confirmDelete != nil }, set: { if !$0 { confirmDelete = nil } }), titleVisibility: .visible, presenting: confirmDelete) { t in
            Button("Delete “\(t.title)”", role: .destructive) { m.deleteTrip(t.id) }
        } message: { _ in Text("The odometer stays as it is.") }
    }
}

private struct Period27: View {
    let label: String
    let p: PeriodStats
    let f: Fmt
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            Metric(value: f.num(p.km, p.km < 100 ? 1 : 0), unit: "km", style: .title)
            Text("\(plural(p.rides, "ride", "rides")) · \(dur(p.sec))").font(.footnote).foregroundStyle(.secondary)
            if p.top > 0 { Text("top \(f.num(p.top)) km/h").font(.footnote).foregroundStyle(.tertiary) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .card27(GK.rowRadius)
        .accessibilityElement(children: .combine)
    }
}

private struct RideRow27: View {
    let t: Trip
    let f: Fmt
    var body: some View {
        HStack(spacing: 14) {
            Sketch(pts: t.pts, large: false).frame(width: 64, height: 64)
                .background(Color.primary.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
            VStack(alignment: .leading, spacing: 3) {
                Text(t.title).font(.body.weight(.medium)).lineLimit(1)
                Text("\(dMed(t.start)) · \(tShort(t.start))").font(.footnote).foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    Metric(value: f.num(t.km, 1), unit: "km", style: .headline)
                    Text(dur(t.sec)).font(.footnote).foregroundStyle(.secondary)
                    Text("top \(f.num(t.top))").font(.footnote).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the ride")
    }
}

/// Calendar, km per week and km by weekday, picked with a segmented control. The choice is remembered.
private struct RideCharts27: View {
    @EnvironmentObject var m: AppModel
    var body: some View {
        let ch = rideCharts(m.s.vehicle.trips)
        let cur = min(max(m.s.settings.rideChart, 0), 2)
        VStack(alignment: .leading, spacing: 14) {
            GSegment(items: [(0, "Calendar"), (1, "Weekly"), (2, "Weekdays")], selection: cur) { m.setRideChart($0) }
            Group {
                switch cur {
                case 0: Heatmap(ch: ch)
                case 1:
                    Chart(Array(ch.bars.enumerated()), id: \.offset) { _, b in
                        BarMark(x: .value("Week", "\(b.start.day) \(MON3[b.start.month - 1])"), y: .value("km", b.km))
                            .foregroundStyle(Color.accentColor.gradient)
                            .cornerRadius(5)
                    }
                    .chartYScale(domain: 0...Double(max(ch.nice, 1)))
                    .chartXAxis { AxisMarks { _ in AxisValueLabel().font(.system(size: 9)) } }
                    .frame(height: 170)
                default:
                    Chart(ch.weekdays, id: \.dow) { d in
                        BarMark(x: .value("Day", DOW3[max(0, min(6, d.dow - 1))]), y: .value("km", d.km))
                            .foregroundStyle(Color.accentColor.gradient)
                            .cornerRadius(5)
                    }
                    .frame(height: 170)
                }
            }
            .opacity(ch.demo ? 0.45 : 1)
            .overlay { if ch.demo { Text("Sample until your first rides").font(.footnote.weight(.medium)).padding(8).glassEffect(.regular, in: Capsule()) } }
            .animation(.snappy, value: cur)
        }
    }
}

/// Twelve weeks of days as squares, darker on days with longer rides.
private struct Heatmap: View {
    let ch: RideCharts
    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            ForEach(Array(ch.weeks.enumerated()), id: \.offset) { _, week in
                VStack(spacing: 4) {
                    ForEach(week, id: \.self) { d in
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(d.future ? Color.clear : d.band == 0 ? Color.primary.opacity(0.08) : Color.accentColor.opacity(0.25 + 0.75 * Double(min(d.band, 4)) / 4))
                            .overlay { if d.today { RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(.primary, lineWidth: 1.5) } }
                            .aspectRatio(1, contentMode: .fit)
                    }
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Calendar of the last twelve weeks of rides")
    }
}
