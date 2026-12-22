import MapKit
import SwiftUI
import WaylinkCore

let RC_NAMES = ["Calendar", "Km per week", "Km by weekday"]
private let DOW3 = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

/// The Rides tab, a port of trips() in web-v0/js/views.js.
struct RidesScreen: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    @Environment(\.looks) private var looks
    @State private var page = -1
    @State private var shown = Motion.still ? Int.max : 12

    /// The Ride tab shows this under the route planner, opened by one "Your rides" heading (Krishna, 2026-12-12).
    let embedded: Bool
    init(embedded: Bool = false) { self.embedded = embedded }

    var body: some View {
        let v = m.s.vehicle
        if embedded {
            VStack(alignment: .leading, spacing: 0) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Page(bottom: TABBAR_H) {
                PageHead("Rides", sub: "\(plural(v.trips.count, "ride", "rides")) on \(clip(vehicleTitle(m.s), 20))")
                content
            }
        }
    }

    @ViewBuilder private var content: some View {
        let s = m.s, live = m.live, f = m.fmt(), v = s.vehicle
            if let r = live.rec {
                VStack(alignment: .leading, spacing: 0) {
                    HStack { RecTag(); Spacer(); Ticker(start: r.start) }
                    Gap(12)
                    Txt("Today’s ride, in progress.", T.cardTitle.with(size: 24, lineHeight: 30), c.ink)
                    Gap(12)
                    HStack(alignment: .lastTextBaseline, spacing: 12) {
                        BigValue(value: f.num(r.km, 2), unit: "km", size: 46)
                        Txt("\(f.num(live.speed)) km/h now · top \(f.num(r.top))", T.row, c.ink2)
                    }
                    Gap(16)
                    Btn("End ride", kind: .accent, icon: "stop", fill: true) { nav.openSheet("rec-end") }
                }
                .padding(20).frame(maxWidth: .infinity, alignment: .leading)
                .card(20).padding(.top, 2)
            } else if !embedded {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        Txt("Ready when you are", T.cardTitle.with(size: 22, lineHeight: 33), c.ink)
                        Txt(s.settings.autoRecord ? "Rides record by themselves once the bike links." : "Tap play to record with your phone’s GPS.", T.row, c.ink2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Circle().fill(c.ink).frame(width: 42, height: 42).overlay(Ic("play", size: 20, tint: c.bg))
                        .pressable(label: "Record a ride") { nav.beginRec() }
                }
                .padding(.horizontal, 20).padding(.vertical, 18)
                .card(20).padding(.top, 2)
                // Never during a ride: the top ad only sits under the idle card.
                if DummyAds.top(s) { AdBanner(slot: 1) { nav.openKey(DummyAds.REMOVE) }.padding(.top, 12) }
            }

            if !embedded { chartsStats }
            // Ride: the list first, the stats after; the Rides page keeps its order (Krishna, 2026-12-12).
            if !embedded {
                SectionGap()
                SectionHead("Rides") { Txt("Newest first", T.eyebrow.with(size: 14), c.ink3) }
            } else if live.rec != nil { Gap(12) }
            if v.trips.isEmpty && embedded && !(RideKeeper.recents().isEmpty && m.s.places.isEmpty) {
                // Before the first ride, the places you go instead of an empty card (Krishna, 12-22).
                let recent = Array(RideKeeper.recents().prefix(3))
                let saved = Array(m.s.places.filter { p in !recent.contains { $0.name == p.name } }.prefix(max(0, 4 - recent.count)))
                ListCard(title: "Ride again") {
                    ForEach(Array(recent.enumerated()), id: \.offset) { i, r in
                        if i > 0 { Hairline(start: 66) }
                        // Two lines at most (Krishna, 12-22): the place on top, where it is below. A tap asks first.
                        let (head, rest) = placeParts(r.name)
                        ListRow(head, desc: rest.ifBlank("Recent"), icon: "clock", onClick: { nav.openSheet("ride-to:\(r.lat)|\(r.lng)|\(r.name)") })
                    }
                    ForEach(Array(saved.enumerated()), id: \.offset) { i, p in
                        if i > 0 || !recent.isEmpty { Hairline(start: 66) }
                        ListRow(placeParts(p.name).0, desc: placeParts(p.address).0.ifBlank("Saved place"), icon: "pin", onClick: {
                            nav.openSheet("ride-to:\(p.lat.map { "\($0)" } ?? "")|\(p.lng.map { "\($0)" } ?? "")|\(p.lat == nil ? p.address.ifBlank(p.name) : p.name)")
                        })
                    }
                }
                Txt("Your rides show up here once you record one.", T.rowSub, c.ink3).noteInset().padding(.top, 10)
            } else if v.trips.isEmpty {
                EmptyCard(title: "No rides yet", text: "Your first ride shows up here, route and all.")
            } else if embedded, let last = v.trips.first {
                // Ride tab (Widgets option 2, Krishna 2026-12-13): the last ride leads with its map, then the rest.
                let cal = Calendar.current
                let mStart = Int((cal.date(from: cal.dateComponents([.year, .month], from: Date())) ?? Date()).timeIntervalSince1970 * 1000)
                let mo = periodStats(v.trips, from: mStart)
                let mName = Date().formatted(.dateTime.month(.wide))
                // The rest of the rides live in a sheet, so the charts sit higher (Krishna, 12-13).
                LastRide(t: last, f: f, count: v.trips.count,
                         month: sentence([("\(mName) so far: ", false), ("\(f.num(mo.km, mo.km < 100 ? 1 : 0)) km", true), (" over ", false),
                                          (plural(mo.rides, "ride", "rides"), true), (", \(dur(mo.sec)) in the saddle.", false)], ink: c.ink, grey: c.ink3),
                         all: { nav.openSheet("rides-all") }) { nav.openSheet("trip-detail:\(last.id)") }
            } else {
                // Every ride is listed, but only the first screenful draws on the frame the tab opens.
                LazyVStack(spacing: 0) {
                    ForEach(Array(v.trips.prefix(shown).enumerated()), id: \.element.id) { i, t in
                        if i > 0 { Hairline(start: 96) }
                        RideRow(t: t, f: f) { nav.openSheet("trip-detail:\(t.id)") }
                    }
                }
                .padding(4).card(20)
                .task(id: v.trips.count) {
                    while shown < v.trips.count { try? await Task.sleep(nanoseconds: 16_000_000); shown += 24 }
                }
            }
            if embedded && !v.trips.isEmpty { chartsStats }
            if DummyAds.rides(s) { Gap(14); AdBanner(slot: 0) { nav.openKey(DummyAds.REMOVE) } }
    }

    /// All rides with the swipeable charts, then this week and the last 30 days.
    @ViewBuilder private var chartsStats: some View {
        let s = m.s, f = m.fmt(), v = s.vehicle
        let title = clip(vehicleTitle(s), 20)
        let wk = periodStats(v.trips, from: weekStart())
        let mo = periodStats(v.trips, from: nowMs() - 30 * 86_400_000)
        let charts = rideCharts(v.trips)
        // All rides, with the swipeable charts.
        let tot = v.trips.reduce(0) { $0 + $1.km }
        let cur = page < 0 ? min(max(s.settings.rideChart, 0), 2) : page
        VStack(alignment: .leading, spacing: 0) {
            // A header band like every other card (Krishna, 12-19); the band bleeds out of this 16.
            CardTitle("All rides") { PageDots(current: cur) }.padding(.horizontal, 16).padding(.top, 16)
            VStack(alignment: .leading, spacing: 2) {
                Txt("\(v.trips.count)", T.big(64), c.ink)
                summary(v.trips, tot, title, f)
            }
            .padding(.horizontal, 16)
            Gap(18)
            Charts(ch: charts, f: f, page: Binding(get: { cur }, set: { p in page = p; if p != s.settings.rideChart { m.setRideChart(p) } }))
        }
        .padding(.bottom, 18)
        .card(20).padding(.top, 12)

        HStack(spacing: 0) {
            Stat2(label: "This week", p: wk, f: f)
            c.line.frame(width: 1)
            Stat2(label: "Last 30 days", p: mo, f: f)
        }
        .fixedSize(horizontal: false, vertical: true)
        .card(20).padding(.top, 12)
    }

    /// .rh-line: the distance underlined in the accent colour.
    private func summary(_ trips: [Trip], _ tot: Double, _ title: String, _ f: Fmt) -> some View {
        let font = Font(Fonts.uiFont(T.serif, looks: looks))
        let t: Text
        if trips.isEmpty { t = Text(verbatim: "Your rides will fill this in, one square a day.") }
        else {
            var tail = " on \(title)"
            if trips.count > 1 { tail += ", about \(f.num(tot / Double(trips.count), 0)) km a ride" }
            t = Text(verbatim: "You’ve ridden ") + Text(verbatim: "\(f.num(tot, tot < 100 ? 1 : 0)) km").underline(true, color: c.accent) + Text(verbatim: tail + ".")
        }
        return t.font(font).foregroundStyle(c.ink).lineSpacing(T.serif.lineHeight.map { $0 - T.serif.size * 1.2 } ?? 0)
    }
}

/// The newest ride on the Ride tab (r35): title row, a real map of the track inset in the card, then three numbers.
private struct LastRide: View {
    let t: Trip
    let f: Fmt
    var count = 1
    var month: Text? = nil
    var all: () -> Void = {}
    let action: () -> Void
    @Environment(\.w) private var c
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
        VStack(alignment: .leading, spacing: 0) {
            CardTitle("Last ride") {
                if count > 1 { HeadNote("All \(count)", action: all) }
            }
            RouteMap(pts: t.pts).frame(height: 168)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            Txt(t.title, T.rowTitle.with(size: 17, lineHeight: 23), c.ink, maxLines: 1).padding(.top, 12)
            Txt("\(dMed(t.start)), \(tShort(t.start)) · \(dur(t.sec))", T.rowSub, c.ink3, maxLines: 1)
            Hairline().padding(.vertical, 12)
            StatGrid(cells: [("Distance", f.num(t.km, 1), "km"), ("Avg speed", t.sec > 0 ? f.num(t.km / (t.sec / 3600)) : "—", "km/h"), ("Top", f.num(t.top), "km/h")])
        }
        .padding(16)
        .contentShape(Rectangle())
        .pressable(label: "Last ride, \(t.title)", scale: 0.99, action: action)
            if let month {
                month.lineSpacing(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .trayBg()
            }
        }
        .card(20)
    }
}

/// A ride's numbers, three to a row (Krishna, 12-13: the same on the Last ride card and the ride sheet): a grey
/// label over the value, with faint dashed lines between the columns and the rows.
struct StatGrid: View {
    let cells: [(String, String, String)]
    @Environment(\.w) private var c
    var body: some View {
        let rows = stride(from: 0, to: cells.count, by: 3).map { Array(cells[$0..<min($0 + 3, cells.count)]) }
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { ri, row in
                if ri > 0 { Hairline().padding(.vertical, 12) }
                HStack(alignment: .top, spacing: 0) {
                    ForEach(Array(row.enumerated()), id: \.offset) { i, x in
                        if i > 0 {
                            DashLine(vertical: true).stroke(c.inkA(0.10), style: StrokeStyle(lineWidth: 1, dash: [3, 3])).frame(width: 1).padding(.horizontal, 12)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Txt(x.0, T.rowSub.with(size: 13), c.ink3, maxLines: 1)
                            BigValue(value: x.1, unit: x.2.isEmpty ? nil : x.2, size: 20)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// An earlier ride (r35): a small track tile, the name, day and time, and the distance on the right.
struct EarlierRow: View {
    let t: Trip
    let f: Fmt
    let action: () -> Void
    @Environment(\.w) private var c
    var body: some View {
        HStack(spacing: 12) {
            Sketch(pts: t.pts, large: false).frame(width: 46, height: 46)
                .background(c.inkA(0.05)).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Txt(t.title, T.rowTitle.with(size: 15.5), c.ink, maxLines: 1)
                Txt("\(dMed(t.start)) · \(dur(t.sec))", T.rowSub, c.ink3, maxLines: 1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            BigValue(value: f.num(t.km, 1), unit: "km", size: 16)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .pressable(label: "\(t.title), \(dMed(t.start))", scale: 0.99, action: action)
    }
}

private struct RideRow: View {
    let t: Trip
    let f: Fmt
    let action: () -> Void
    @Environment(\.w) private var c
    var body: some View {
        HStack(spacing: 14) {
            Sketch(pts: t.pts, large: false).frame(width: 74, height: 74)
                .background(c.bg).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 0) {
                Txt("\(dMed(t.start)) · \(tShort(t.start))", T.row.with(size: 13.5, lineHeight: 20.25), c.ink3, maxLines: 1)
                Txt(t.title, T.body.with(size: 15.5, weight: 500, lineHeight: 23.25), c.ink, maxLines: 1).padding(.top, 4)
                HStack(alignment: .lastTextBaseline, spacing: 10) {
                    BigValue(value: f.num(t.km, 1), unit: "km", size: 22)
                    Txt(dur(t.sec), T.row, c.ink2, maxLines: 1)
                    Txt("top \(f.num(t.top))", T.row, c.ink2, maxLines: 1)
                }
                .padding(.top, 6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Txt("№" + String(repeating: "0", count: max(0, 3 - "\(t.n)".count)) + "\(t.n)", T.plate.with(size: 10, tracking: 0), c.ink3)
                .frame(maxHeight: .infinity, alignment: .top).padding(.top, 2)
        }
        .padding(12)
        .contentShape(Rectangle())
        .pressable(label: "\(t.title), \(dMed(t.start))", action: action)
    }
}

private struct Stat2: View {
    let label: String
    let p: PeriodStats
    let f: Fmt
    @Environment(\.w) private var c
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Txt(label, T.eyebrow, c.ink3)
            Gap(10)
            BigValue(value: f.num(p.km, p.km < 100 ? 1 : 0), unit: "km", size: 42)
            Gap(8)
            Txt("\(plural(p.rides, "ride", "rides")) · \(dur(p.sec))", T.row, c.ink2, maxLines: 1)
            if p.top > 0 { Txt("top \(f.num(p.top)) km/h", T.row, c.ink3, maxLines: 1) }
        }
        .padding(.horizontal, 20).padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The pulsing "Recording" tag.
struct RecTag: View {
    @Environment(\.w) private var c
    @State private var dim = false
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(c.accent).frame(width: 7, height: 7).opacity(Motion.still ? 1 : (dim ? 0.25 : 1))
            Txt("Recording", T.chip.with(size: 13), c.accent)
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(c.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .onAppear { if !Motion.still { withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { dim = true } } }
    }
}

/// A ticking ride clock.
struct Ticker: View {
    let start: Int
    @Environment(\.w) private var c
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { tl in
            Txt(clock(tl.date.timeIntervalSince1970 - Double(start) / 1000), T.plate.with(size: 13, tracking: 0), c.ink3).monospacedDigit()
        }
    }
}

/// Calendar, km per week and km by weekday, swiped sideways. The page you leave on is remembered.
private struct Charts: View {
    let ch: RideCharts
    let f: Fmt
    @Binding var page: Int
    @Environment(\.w) private var c

    var body: some View {
        // Every chart page takes the height of the tallest one: an invisible stack of all three sets the height.
        ZStack(alignment: .top) {
            ZStack(alignment: .top) { ForEach(0..<3, id: \.self) { p in pageView(p) } }
                .padding(.horizontal, 16).opacity(0).accessibilityHidden(true).allowsHitTesting(false)
            TabView(selection: $page) {
                ForEach(0..<3, id: \.self) { p in
                    pageView(p).padding(.horizontal, 16).frame(maxHeight: .infinity, alignment: .top).tag(p)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
        }
    }

    @ViewBuilder private func pageView(_ p: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Txt(RC_NAMES[p], T.rowSub.with(weight: 600), c.ink3)
                Spacer()
                if p == 0 { Legend() }
            }
            .padding(.bottom, 12)
            ZStack {
                chart(p).opacity(ch.demo ? 0.38 : 1)
                if ch.demo {
                    Txt("An example. Your rides fill this in.", T.rowSub.with(weight: 600), c.ink2)
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(c.card, in: Capsule()).overlay(Capsule().strokeBorder(c.line, lineWidth: 1))
                }
            }
        }
    }

    @ViewBuilder private func chart(_ p: Int) -> some View {
        switch p {
        case 0: CalendarChart(ch: ch)
        case 1: WeeklyChart(ch: ch, f: f)
        default: WeekdaysChart(ch: ch, f: f)
        }
    }
}

/// One chart as a choice in Settings > Ride chart (.rcopt).
struct RideChartOption: View {
    let ch: RideCharts
    let i: Int
    let on: Bool
    let f: Fmt
    let action: () -> Void
    @Environment(\.w) private var c
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Txt(RC_NAMES[i], T.row.with(size: 15, weight: 600), c.ink)
                Spacer()
                if i == 0 { Legend() }
            }
            .padding(.bottom, 10)
            Group {
                switch i {
                case 0: CalendarChart(ch: ch)
                case 1: WeeklyChart(ch: ch, f: f)
                default: WeekdaysChart(ch: ch, f: f)
                }
            }
            .opacity(ch.demo ? 0.38 : 1)
        }
        .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 16)
        .background(c.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(on ? c.ink : c.line, lineWidth: on ? 2 : 1))
        .pressable(label: RC_NAMES[i], scale: 0.985, action: action)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

private struct PageDots: View {
    let current: Int
    @Environment(\.w) private var c
    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { i in
                Capsule().fill(i == current ? c.ink2 : c.inkA(0.18)).frame(width: i == current ? 16 : 6, height: 6)
            }
        }
        .animation(Motion.spring(300), value: current)
        .accessibilityElement().accessibilityLabel("Chart \(current + 1) of 3")
    }
}

private func heat(_ band: Int, _ c: WColors) -> Color {
    switch band {
    case 1: return Color.lerp(c.segOff, c.accent, 0.35)
    case 2: return Color.lerp(c.segOff, c.accent, 0.6)
    case 3: return Color.lerp(c.segOff, c.accent, 0.82)
    case 4: return c.accent
    default: return c.segOff
    }
}

private struct Legend: View {
    @Environment(\.w) private var c
    var body: some View {
        HStack(spacing: 4) {
            Txt("0", T.rowSub.with(size: 11.5), c.ink3).padding(.trailing, 2)
            ForEach(0..<5, id: \.self) { b in RoundedRectangle(cornerRadius: 3).fill(heat(b, c)).frame(width: 11, height: 11) }
            Txt("80+ km a day", T.rowSub.with(size: 11.5), c.ink3).padding(.leading, 4)
        }
    }
}

private struct CalendarChart: View {
    let ch: RideCharts
    @Environment(\.w) private var c
    @State private var width: CGFloat = 300
    var body: some View {
        // 14 of day letters, an 8 gap, then 12 columns with 4 gaps.
        let cell = max(4, (width - 22 - 44) / 12)
        let days = ch.weeks.flatMap { $0 }.filter { $0.km > 0 && !$0.future }.count
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                Color.clear.frame(height: 18)
                ForEach(Array(ch.months.enumerated()), id: \.offset) { _, mo in
                    Txt(mo.1, T.rowSub.with(size: 12, lineHeight: 14), c.ink3, maxLines: 1).fixedSize().offset(x: 22 + (cell + 4) * CGFloat(mo.0))
                }
            }
            HStack(alignment: .top, spacing: 8) {
                VStack(spacing: 4) {
                    ForEach(Array(["S", "", "T", "", "T", "", "S"].enumerated()), id: \.offset) { _, d in
                        Txt(d, T.rowSub.with(size: 11, lineHeight: 11), c.ink3).frame(width: 14, height: cell)
                    }
                }
                HStack(spacing: 4) {
                    ForEach(Array(ch.weeks.enumerated()), id: \.offset) { _, col in
                        VStack(spacing: 4) {
                            ForEach(Array(col.enumerated()), id: \.offset) { _, d in
                                let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
                                if d.future { shape.strokeBorder(c.line, lineWidth: 1).frame(width: cell, height: cell) }
                                else {
                                    shape.fill(heat(d.band, c)).frame(width: cell, height: cell)
                                        .overlay { if d.today { shape.strokeBorder(c.ink, lineWidth: 1.5) } }
                                }
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GeometryReader { g in Color.clear.onAppear { width = g.size.width }.onChange(of: g.size.width) { _, w in width = w } })
        .accessibilityElement(children: .ignore).accessibilityLabel("\(days) riding days in the last 12 weeks")
    }
}

private struct WeeklyChart: View {
    let ch: RideCharts
    let f: Fmt
    @Environment(\.w) private var c
    var body: some View {
        let wMax = ch.bars.map(\.km).max() ?? 0
        let lab = T.rowSub.with(size: 11, lineHeight: 12)
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                VStack(alignment: .trailing) {
                    Txt("\(ch.nice)", lab, c.ink3); Spacer(); Txt("\(ch.nice / 2)", lab, c.ink3); Spacer(); Txt("0", lab, c.ink3)
                }
                .frame(width: 28).padding(.top, 8)
                ZStack(alignment: .bottom) {
                    Canvas { ctx, size in
                        let top: CGFloat = 14
                        for y in [top, top + (size.height - top) / 2, size.height - 0.5] {
                            var p = Path(); p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: size.width, y: y))
                            ctx.stroke(p, with: .color(c.line), lineWidth: 1)
                        }
                    }
                    GeometryReader { g in
                        HStack(alignment: .bottom, spacing: 2) {
                            ForEach(Array(ch.bars.enumerated()), id: \.offset) { i, b in
                                let now = i == 11
                                VStack(spacing: 3) {
                                    Spacer(minLength: 0)
                                    if b.km > 0 && (b.km == wMax || now) {
                                        Txt(f.num(b.km, b.km < 100 ? 1 : 0), T.rowSub.with(size: 11, weight: 600, lineHeight: 13), c.ink2, maxLines: 1).fixedSize()
                                    }
                                    if b.km > 0 {
                                        UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4)
                                            .fill(now ? c.accent : Color.lerp(c.segOff, c.accent, 0.45))
                                            .frame(maxWidth: 16).padding(.horizontal, 2)
                                            .frame(height: (g.size.height - 14) * CGFloat(max(0.03, min(1, b.km / Double(ch.nice)))))
                                    }
                                }
                                .frame(maxWidth: .infinity)
                            }
                        }
                    }
                }
            }
            .frame(height: 150)
            HStack(spacing: 0) {
                ForEach(Array(ch.bars.enumerated()), id: \.offset) { i, b in
                    ZStack(alignment: i == 11 ? .topTrailing : .topLeading) {
                        Color.clear.frame(height: 13)
                        if i % 3 == 0 || i == 11 {
                            Txt(i == 11 ? "Now" : "\(b.start.day) \(monShort(b.start.month))", T.rowSub.with(size: 11, lineHeight: 13), c.ink3, maxLines: 1).fixedSize()
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.leading, 36).padding(.top, 6)
        }
    }
}

private struct WeekdaysChart: View {
    let ch: RideCharts
    let f: Fmt
    @Environment(\.w) private var c
    var body: some View {
        let wdMax = max(1, ch.weekdays.map(\.km).max() ?? 0)
        let fav = ch.weekdays.max { $0.km < $1.km }.flatMap { $0.km > 0 ? $0.dow : nil }
        VStack(spacing: 15) {
            ForEach(ch.weekdays, id: \.dow) { d in
                let top = d.dow == fav
                HStack(spacing: 10) {
                    Txt(DOW3[d.dow - 1], T.rowSub, top ? c.ink : c.ink3).frame(width: 34, alignment: .leading)
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 6).fill(c.segOff)
                            if d.km > 0 {
                                RoundedRectangle(cornerRadius: 6).fill(top ? c.accent : Color.lerp(c.segOff, c.accent, 0.5))
                                    .frame(width: g.size.width * CGFloat(max(0.04, d.km / wdMax)))
                            }
                        }
                    }
                    .frame(height: 13)
                    Txt(d.km > 0 ? f.num(d.km, d.km < 100 ? 1 : 0) : "–", T.rowSub.with(weight: 600), top ? c.ink : c.ink2, maxLines: 1).frame(width: 44, alignment: .trailing)
                }
            }
        }
    }
}

/// The ride's track on squared paper: green dot at the start, accent diamond at the end.
struct Sketch: View {
    let pts: [[Double]]
    let large: Bool
    @Environment(\.w) private var c
    var body: some View {
        Canvas { ctx, size in
            let step: CGFloat = large ? 24 : 12
            var gx = step
            while gx < size.width { var p = Path(); p.move(to: CGPoint(x: gx, y: 0)); p.addLine(to: CGPoint(x: gx, y: size.height)); ctx.stroke(p, with: .color(c.line), lineWidth: 1); gx += step }
            var gy = step
            while gy < size.height { var p = Path(); p.move(to: CGPoint(x: 0, y: gy)); p.addLine(to: CGPoint(x: size.width, y: gy)); ctx.stroke(p, with: .color(c.line), lineWidth: 1); gy += step }
            let p = pts.filter { $0.count >= 2 }
            guard p.count >= 2 else { return }
            let pad: CGFloat = large ? 26 : 12
            let lat0 = p[0][0] * .pi / 180
            let xy = p.map { (CGFloat($0[1] * cos(lat0)), CGFloat(-$0[0])) }
            let minx = xy.map(\.0).min()!, maxx = xy.map(\.0).max()!, miny = xy.map(\.1).min()!, maxy = xy.map(\.1).max()!
            let sc = min((size.width - pad * 2) / max(maxx - minx, 1e-9), (size.height - pad * 2) / max(maxy - miny, 1e-9))
            let ox = (size.width - (maxx - minx) * sc) / 2, oy = (size.height - (maxy - miny) * sc) / 2
            let pp = xy.map { CGPoint(x: ox + ($0.0 - minx) * sc, y: oy + ($0.1 - miny) * sc) }
            var path = Path()
            for (i, o) in pp.enumerated() { if i == 0 { path.move(to: o) } else { path.addLine(to: o) } }
            ctx.stroke(path, with: .color(c.ink), style: StrokeStyle(lineWidth: large ? 2.6 : 2, lineCap: .round, lineJoin: .round))
            let r: CGFloat = large ? 6 : 4
            let a = pp.first!, b = pp.last!
            ctx.fill(Path(ellipseIn: CGRect(x: a.x - r - 2, y: a.y - r - 2, width: (r + 2) * 2, height: (r + 2) * 2)), with: .color(c.bg))
            ctx.fill(Path(ellipseIn: CGRect(x: a.x - r, y: a.y - r, width: r * 2, height: r * 2)), with: .color(c.sageInk))
            var d = ctx
            d.translateBy(x: b.x, y: b.y); d.rotate(by: .degrees(45))
            d.fill(Path(CGRect(x: -r - 2, y: -r - 2, width: r * 2 + 4, height: r * 2 + 4)), with: .color(c.bg))
            d.fill(Path(CGRect(x: -r, y: -r, width: r * 2, height: r * 2)), with: .color(c.accent))
        }
        .accessibilityHidden(true)
    }
}

/// "Manukondavaripalem, Chilakaluripet Mandal, Andhra Pradesh" → ("Manukondavaripalem", "Chilakaluripet Mandal, Andhra Pradesh").
func placeParts(_ s: String) -> (String, String) {
    let p = s.split(separator: ",", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
    return (p.first ?? s, p.count > 1 ? p[1] : "")
}
