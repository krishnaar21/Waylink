import Charts
import SwiftUI
import WaylinkCore

/// Service: the verdict, every reminder (most urgent first), workshop visits and the mechanic's list.
struct ServicePage: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @State private var note = ""
    @FocusState private var noteFocused: Bool

    var body: some View {
        let s = m.s, f = m.fmt(), v = s.vehicle
        let list = sortedService(v)
        let verdict = verdictOf(list)
        let cur = s.country.cur
        let tone: Color = verdict.over > 0 ? .red : verdict.soon > 0 ? .orange : .green
        GPage("Service", subtitle: "Jobs and visits for \(vehicleTitle(s))") {
            Menu {
                Button("Add reminder", systemImage: "bell.badge") { nav.openSheet("svc-edit:new") }
                Button("Log a workshop visit", systemImage: "wrench.and.screwdriver") { nav.openSheet("rec:new") }
            } label: { Label("Add", systemImage: "plus") }
        } content: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    GIcon(key: verdict.over > 0 ? "alert" : verdict.soon > 0 ? "clock" : "ok", tint: tone)
                    Text(verdict.word).font(.title2.weight(.bold))
                }
                Text(verdict.line).foregroundStyle(.secondary)
                if !verdict.bar.isEmpty {
                    HStack(spacing: 3) { ForEach(Array(verdict.bar.enumerated()), id: \.offset) { _, d in Capsule().fill(d.color.gradient).frame(height: 6).shadow(color: d.color.opacity(0.5), radius: 3) } }
                }
                Rectangle().fill(Color.primary.opacity(0.09)).frame(height: 0.5).padding(.vertical, 2)
                Button { nav.openSheet("odo") } label: {
                    HStack {
                        Text("Odometer now").foregroundStyle(.secondary)
                        Spacer()
                        Metric(value: f.num(v.odo.rounded(.down)), unit: "km", style: .title3)
                        Image(systemName: "pencil").foregroundStyle(.tint)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(18)
            .card27(GK.radius, tint: tone)
            if DummyAds.top(s) { AdBanner(slot: 2) { nav.openKey(DummyAds.REMOVE) } }

            GTitle("Reminders") { InfoButton { nav.help("reminders") } }
            if list.isEmpty {
                GEmpty(title: "No reminders yet", text: "Tap + to add one.", icon: "bell.badge")
            } else {
                GGroup {
                    ForEach(list, id: \.item.id) { r in
                        let rv = rowValue(r.st, f)
                        Button { nav.openSheet("svc:\(r.item.id)") } label: {
                            HStack(spacing: 14) {
                                GIcon(key: r.item.icon, tint: r.st.status.color)
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(r.item.name).font(.body.weight(.medium)).foregroundStyle(.primary)
                                    Text(everyText(r.item, f)).font(.footnote).foregroundStyle(.secondary)
                                    GMeter(value: r.st.frac, tint: r.st.status.color, height: 5)
                                }
                                VStack(alignment: .trailing, spacing: 0) {
                                    Text(rv.v).font(.system(.headline, design: .rounded)).monospacedDigit().foregroundStyle(rv.red ? Color.red : Color.primary)
                                    Text(rv.u).font(.caption).foregroundStyle(.secondary)
                                }
                                .frame(minWidth: 56, alignment: .trailing)
                            }
                            .padding(.horizontal, 14).padding(.vertical, 12)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(GPress())
                        .accessibilityElement(children: .combine)
                    }
                }
                Text("Most urgent first.").font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 4)
            }

            GTitle("Workshop visits") { Button("Add visit") { nav.openSheet("rec:new") } }
            let recs = v.records.sorted { $0.date > $1.date }
            if recs.isEmpty {
                GEmpty(title: "No visits yet", text: "Log each visit. A full history helps at resale.", icon: "wrench.and.screwdriver")
            } else {
                GGroup {
                    ForEach(recs, id: \.id) { r in
                        GRow(title: r.title, sub: "\(dShort(r.date)) · \(f.short(r.odo)) km", icon: "wrench", tint: .gray,
                             value: r.cost > 0 ? cur + f.short(r.cost) : nil) { nav.openSheet("rec:\(r.id)") }
                    }
                }
            }
            if let sp = serviceSpend(v.records) {
                GPanel {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(sp.monthly ? "Spend by month" : "Spend by year").font(.subheadline.weight(.semibold))
                            Spacer()
                            if let pk = sp.perKm { Text("\(cur)\(f.num(pk, 2)) per km").font(.caption).foregroundStyle(.secondary) }
                        }
                        Chart(Array(sp.buckets.enumerated()), id: \.offset) { _, b in
                            BarMark(x: .value("Period", b.0), y: .value("Spend", b.1))
                                .foregroundStyle(Color.accentColor.gradient).cornerRadius(6)
                        }
                        .chartXAxis { AxisMarks { _ in AxisValueLabel().font(.system(size: 9)) } }
                        .frame(height: 140)
                        Rectangle().fill(Color.primary.opacity(0.09)).frame(height: 0.5)
                        HStack {
                            Text("Spent on service").foregroundStyle(.secondary)
                            Spacer()
                            Text(cur + f.num(v.records.reduce(0) { $0 + $1.cost })).fontWeight(.semibold).monospacedDigit()
                        }
                        .font(.subheadline)
                    }
                }
            }

            GTitle("For the mechanic") { Text("\(v.checklist.filter { !$0.done }.count) open").foregroundStyle(.secondary) }
            GGroup(inset: 52) {
                ForEach(v.checklist, id: \.id) { x in
                    Button { m.toggleCheck(x.id) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: x.done ? "checkmark.circle.fill" : "circle").font(.title3)
                                .foregroundStyle(x.done ? Color.green : Color.secondary)
                                .contentTransition(.symbolEffect(.replace))
                                .frame(width: 26)
                            Text(x.text).strikethrough(x.done).foregroundStyle(x.done ? Color.secondary : Color.primary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.horizontal, 14).padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(GPress())
                    .contextMenu { Button("Remove", systemImage: "trash", role: .destructive) { m.deleteCheck(x.id) } }
                    .accessibilityAddTraits(x.done ? .isSelected : [])
                    .accessibilityAction(named: "Remove") { m.deleteCheck(x.id) }
                }
                HStack(spacing: 12) {
                    Image(systemName: "plus.circle.fill").font(.title3).foregroundStyle(.tint).frame(width: 26)
                    TextField("A rattle, a squeak, a part to fix…", text: $note)
                        .submitLabel(.done).focused($noteFocused)
                        .onSubmit { if !note.isBlank { m.addCheck(note); note = ""; noteFocused = true } }
                        .onChange(of: note) { _, t in if t.count > 80 { note = String(t.prefix(80)) } }
                }
                .padding(.horizontal, 14).padding(.vertical, 12)
            }
        }
    }
}

/// Fuel: range left, mileage between full tanks, what it costs, and every fill-up.
struct FuelPage: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell

    var body: some View {
        let s = m.s, f = m.fmt(), v = s.vehicle
        let fs = fuelStats(v)
        let cur = s.country.cur
        let entries = v.fuel.sorted { $0.odo != $1.odo ? $0.odo > $1.odo : $0.ts > $1.ts }
        let kmplById = Dictionary(fs.tanks.map { ($0.id, $0.kmpl) }, uniquingKeysWith: { a, _ in a })
        let tankL = f.num(fs.tank, fs.tank.truncatingRemainder(dividingBy: 1) != 0 ? 1 : 0)
        let service = v.records.reduce(0) { $0 + $1.cost }
        GPage("Fuel", subtitle: "Fill-ups for \(vehicleTitle(s))") {
            Button("Log fuel", systemImage: "plus") { nav.openSheet("fuel:new") }
        } content: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Range left").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                        Metric(value: fs.range.map { "≈" + f.num($0) } ?? "—", unit: "km", style: .largeTitle)
                    }
                    Spacer()
                    GIcon(key: "fuel", tint: fs.onReserve ? .red : .green)
                }
                GMeter(value: Double(fs.bars ?? 0) / 6, tint: fs.onReserve ? .red : .green, height: 10)
                Text((fs.litresLeft.map { "≈\(f.num($0, 1)) of \(tankL) L" } ?? "\(tankL) L tank · \(f.num(fs.reserve, 1)) L reserve") +
                     (fs.sinceFull.map { " · \(f.num($0)) km since full" } ?? ""))
                    .font(.footnote).foregroundStyle(.secondary)
                if fs.reserve > 0 {
                    Text("Reserve below \(f.num(fs.reserve, 1)) L" + (fs.avg.map { ", about \(f.num(fs.reserve * $0)) km" } ?? "") + ".")
                        .font(.footnote).foregroundStyle(fs.onReserve ? Color.red : Color.secondary)
                }
                if fs.range == nil || fs.tanks.count < 3 {
                    Button("What’s “to the brim”?", systemImage: "info.circle") { nav.help("brim") }.font(.footnote.weight(.semibold))
                }
                GButton(title: "Log fuel", icon: "fuelpump.fill", full: true) { nav.openSheet("fuel:new") }
                    .padding(.top, 4)
            }
            .padding(18)
            .card27(GK.radius, tint: fs.onReserve ? .red : nil)
            if DummyAds.top(s) { AdBanner(slot: 3) { nav.openKey(DummyAds.REMOVE) } }

            GTitle("Mileage") { InfoButton { nav.help("mileage") } }
            HStack(spacing: 10) {
                StatTile27(k: "Average", v: f.num(fs.avg, 1), u: "km/L")
                StatTile27(k: "Last tank", v: f.num(fs.lastTank, 1), u: "km/L")
                StatTile27(k: "Lifetime", v: f.num(fs.lifetime, 1), u: "km/L")
            }
            if fs.tanks.count >= 2 {
                GPanel {
                    Chart {
                        ForEach(Array(fs.tanks.enumerated()), id: \.offset) { i, t in
                            AreaMark(x: .value("Tank", i + 1), y: .value("km/L", t.kmpl))
                                .interpolationMethod(.catmullRom)
                                .foregroundStyle(LinearGradient(colors: [Color.accentColor.opacity(0.35), Color.accentColor.opacity(0)], startPoint: .top, endPoint: .bottom))
                            LineMark(x: .value("Tank", i + 1), y: .value("km/L", t.kmpl))
                                .interpolationMethod(.catmullRom)
                                .foregroundStyle(Color.accentColor)
                                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                            PointMark(x: .value("Tank", i + 1), y: .value("km/L", t.kmpl))
                                .foregroundStyle(Color.accentColor)
                        }
                        if let avg = fs.avg {
                            RuleMark(y: .value("Average", avg)).foregroundStyle(Color.secondary).lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        }
                    }
                    .chartXAxis(.hidden)
                    .frame(height: 160)
                    .accessibilityLabel("km per litre, by tank")
                }
            }
            Text("Mileage counts only between full tanks. Top-ups roll into the next full one.")
                .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 4)

            GTitle("Cost") { InfoButton { nav.help("cost") } }
            GGroup(inset: 16) {
                GKV(k: "Cost per km", v: fs.costPerKm.map { cur + f.num($0, 2) } ?? "—")
                GKV(k: "Last 30 days", v: "\(plural(fs.last30.count, "fill", "fills")) · \(f.num(fs.last30.litres, 1)) L · \(cur)\(f.num(fs.last30.cost))")
                GKV(k: "All fuel", v: cur + f.num(fs.totalSpent))
                GKV(k: "Service & repairs", v: cur + f.num(service))
                GKV(k: "Total to run", v: cur + f.num(fs.totalSpent + service), strong: true)
                Button { nav.openSheet("fuelprice") } label: {
                    HStack {
                        Text("Price per litre").foregroundStyle(.secondary)
                        Spacer()
                        Text(cur + f.num(fuelPriceOf(s), 2)).foregroundStyle(.primary)
                        Image(systemName: "pencil").foregroundStyle(.tint)
                    }
                    .font(.subheadline)
                    .padding(.horizontal, 16).padding(.vertical, 13)
                    .contentShape(Rectangle())
                }
                .buttonStyle(GPress())
            }

            GTitle("Fill-ups") { Text("\(entries.count)").foregroundStyle(.secondary) }
            if entries.isEmpty {
                GEmpty(title: "No fill-ups yet", text: "Tap Log fuel at the pump.", icon: "fuelpump")
            } else {
                GGroup(inset: 60) {
                    ForEach(entries, id: \.id) { e in
                        Button { nav.openSheet("fuel:\(e.id)") } label: {
                            GRowBody(title: dMed(e.ts), sub: "\(e.full ? "Full" : "Top-up") · \(f.num(e.odo)) km · \(cur)\(f.num(e.cost))",
                                     icon: "fuel", tint: e.full ? .green : .teal) {
                                if let k = kmplById[e.id] { Metric(value: f.num(k, 1), unit: "km/L", style: .headline) }
                                else { Metric(value: f.num(e.litres, 1), unit: "L", style: .headline) }
                            }
                        }
                        .buttonStyle(GPress())
                    }
                }
            }
        }
    }
}

/// A small glass tile with a label over a number.
struct StatTile27: View {
    let k: String
    let v: String
    var u: String = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(k).font(.caption.weight(.medium)).foregroundStyle(.secondary).lineLimit(1)
            Metric(value: v, unit: u, style: .title3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .card27(20)
        .accessibilityElement(children: .combine)
    }
}

/// The rider: picture, name, totals, and the details SOS and the papers use.
struct ProfilePage: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell

    var body: some View {
        let s = m.s, f = m.fmt(), p = s.profile
        let totalKm = s.vehicles.sumOf { $0.odo }
        let rides = s.vehicles.sumOfInt { $0.trips.count }
        let now = nowMs()
        GPage("") {
            VStack(spacing: 10) {
                Button { nav.openSheet("avatar") } label: {
                    Avatar(key: p.avatar, size: 112, photo: p.photo)
                        .shadow(color: .black.opacity(0.2), radius: 14, y: 6)
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: "pencil").font(.footnote.weight(.semibold))
                                .frame(width: 34, height: 34).glassEffect(.regular.interactive(), in: Circle())
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Change picture")
                Text(shortName(p.name).ifEmpty("Your profile")).font(.title.weight(.bold))
                Text("Rider since \(dMonthYear(p.since > 0 ? p.since : now))").foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            HStack(spacing: 10) {
                StatTile27(k: "Bikes", v: "\(s.vehicles.count)")
                StatTile27(k: "Ridden", v: f.short(totalKm), u: "km")
                StatTile27(k: "Rides", v: f.short(Double(rides)))
            }
            card("About you", key: "prof:about", rows: [("Name", p.name), ("Phone", p.phone), ("Email", p.email), ("City", p.city)])
            card("Driving licence", key: "prof:licence", rows: [("Licence number", p.licenceNo), ("Valid till", p.licenceExpiry.map { dFull($0) } ?? "")],
                 footer: licenceNote(p.licenceExpiry, now, india: s.country.code == "IN"))
            card("Medical ID", key: "prof:medical", rows: [("Blood group", p.blood), ("Allergies & notes", p.medical),
                                                           ("Emergency contact", [p.iceName, p.icePhone].filter { !$0.isBlank }.joined(separator: " · "))],
                 noneFor: "Allergies & notes")
            Label("Your profile stays on this phone. It’s in your backup, and nowhere else.", systemImage: "lock")
                .font(.footnote).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity).padding(.top, 8)
        }
    }

    private func licenceNote(_ exp: Int?, _ now: Int, india: Bool) -> String? {
        guard let exp, exp - now < 60 * DAY_MS else { return nil }
        return (exp < now ? "Your licence has expired." : "Your licence expires soon.") + (india ? " Renew it on Parivahan." : "")
    }

    @ViewBuilder private func card(_ title: String, key: String, rows: [(String, String)], footer: String? = nil, noneFor: String? = nil) -> some View {
        GTitle(title) { Button("Edit") { nav.openSheet(key) }.accessibilityLabel("Edit \(title)") }
        GGroup(inset: 16) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, r in
                HStack {
                    Text(r.0).foregroundStyle(.secondary)
                    Spacer(minLength: 12)
                    Text(r.1.isBlank ? (r.0 == noneFor ? "None" : "Add") : r.1)
                        .foregroundStyle(r.1.isBlank ? Color.secondary.opacity(0.6) : Color.primary)
                        .multilineTextAlignment(.trailing).lineLimit(2)
                }
                .font(.subheadline)
                .padding(.horizontal, 16).padding(.vertical, 13)
                .accessibilityElement(children: .combine)
            }
        }
        if let footer { Text(footer).font(.footnote).foregroundStyle(.red).padding(.horizontal, 4) }
    }
}
