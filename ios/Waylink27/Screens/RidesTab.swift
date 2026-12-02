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
        List {
            Section {
                if let r = live.rec {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Label("Recording", systemImage: "record.circle").font(.subheadline.weight(.semibold)).foregroundStyle(.red)
                                .symbolEffect(.pulse)
                            Spacer()
                            TimelineView(.periodic(from: .now, by: 1)) { tl in
                                Text(clock(tl.date.timeIntervalSince1970 - Double(r.start) / 1000)).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                            }
                        }
                        Metric(value: f.num(r.km, 2), unit: "km", style: .largeTitle)
                        Text("\(f.num(live.speed)) km/h now · top \(f.num(r.top))").font(.subheadline).foregroundStyle(.secondary)
                        Button { nav.openSheet("rec-end") } label: {
                            Label("End ride", systemImage: "stop.fill").frame(maxWidth: .infinity).padding(.vertical, 4)
                        }
                        .buttonStyle(.glassProminent).tint(.red)
                    }
                    .padding(.vertical, 6)
                } else {
                    HStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Ready when you are").font(.headline)
                            Text(s.settings.autoRecord ? "Rides record by themselves once the bike links." : "Record with your phone’s GPS.")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Record a ride", systemImage: "record.circle.fill") { nav.beginRec() }
                            .labelStyle(.iconOnly).font(.title2)
                            .buttonStyle(.glassProminent).tint(.red)
                    }
                    .padding(.vertical, 4)
                }
            }
            if live.rec == nil && DummyAds.top(s) {
                Section { AdBanner(slot: 1) { nav.openKey(DummyAds.REMOVE) } }.listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            }

            Section {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Metric(value: "\(v.trips.count)", unit: v.trips.count == 1 ? "ride" : "rides", style: .largeTitle)
                        Spacer()
                        Metric(value: f.num(tot, tot < 100 ? 1 : 0), unit: "km", style: .title2)
                    }
                    Text(v.trips.isEmpty ? "Your rides will fill this in, one square a day." : v.trips.count > 1 ? "About \(f.num(tot / Double(v.trips.count), 0)) km a ride on \(vehicleTitle(s))." : "On \(vehicleTitle(s)).")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
                RideCharts27()
            } header: { Header27("All rides") }

            Section {
                HStack(alignment: .top) {
                    Period27(label: "This week", p: wk, f: f)
                    Divider()
                    Period27(label: "Last 30 days", p: mo, f: f)
                }
            }

            Section {
                if v.trips.isEmpty {
                    ContentUnavailableView("No rides yet", systemImage: "road.lanes", description: Text("Your first ride shows up here, route and all."))
                } else {
                    ForEach(v.trips, id: \.id) { t in
                        Button { nav.openSheet("trip-detail:\(t.id)") } label: { RideRow27(t: t, f: f) }
                            .buttonStyle(.plain)
                            .swipeActions(edge: .trailing) {
                                Button("Delete", systemImage: "trash", role: .destructive) { confirmDelete = t }
                            }
                            .contextMenu {
                                Button("Rename", systemImage: "pencil") { nav.openSheet("trip-rename:\(t.id)") }
                                Button("Delete", systemImage: "trash", role: .destructive) { confirmDelete = t }
                            }
                    }
                }
            } header: { Header27("Rides", trailing: AnyView(Text("Newest first").foregroundStyle(.secondary))) }
            if DummyAds.rides(s) {
                Section { AdBanner(slot: 0) { nav.openKey(DummyAds.REMOVE) } }.listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            }
        }
        .listStyle(.insetGrouped)
        .refreshable { m.pullRefresh(tab: "trips") }
        .navigationTitle("Rides")
        .navigationSubtitle("\(plural(v.trips.count, "ride", "rides")) on \(vehicleTitle(s))")
        .toolbar {
            if live.rec == nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Record a ride", systemImage: "record.circle") { nav.beginRec() }
                }
            }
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
        .accessibilityElement(children: .combine)
    }
}

private struct RideRow27: View {
    let t: Trip
    let f: Fmt
    var body: some View {
        HStack(spacing: 14) {
            Sketch(pts: t.pts, large: false).frame(width: 64, height: 64)
                .background(Color(uiColor: .tertiarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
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
        }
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
            Picker("Chart", selection: Binding(get: { cur }, set: { m.setRideChart($0) })) {
                Text("Calendar").tag(0); Text("Weekly").tag(1); Text("Weekdays").tag(2)
            }
            .pickerStyle(.segmented)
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
        .padding(.vertical, 6)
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
                            .fill(d.future ? Color.clear : d.band == 0 ? Color(uiColor: .tertiarySystemFill) : Color.accentColor.opacity(0.25 + 0.75 * Double(min(d.band, 4)) / 4))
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
