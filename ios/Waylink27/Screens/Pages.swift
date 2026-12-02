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
        List {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Label(verdict.word, systemImage: verdict.over > 0 ? "exclamationmark.circle.fill" : verdict.soon > 0 ? "clock.badge.exclamationmark.fill" : "checkmark.seal.fill")
                        .font(.title2.weight(.bold)).foregroundStyle(tone)
                    Text(verdict.line).foregroundStyle(.secondary)
                    if !verdict.bar.isEmpty {
                        HStack(spacing: 3) { ForEach(Array(verdict.bar.enumerated()), id: \.offset) { _, d in Capsule().fill(d.color.gradient).frame(height: 6) } }
                    }
                }
                .padding(.vertical, 6)
                Button { nav.openSheet("odo") } label: {
                    LabeledContent("Odometer now") { Metric(value: f.num(v.odo.rounded(.down)), unit: "km", style: .title3).foregroundStyle(.primary) }
                }
                .foregroundStyle(.primary)
            }
            if DummyAds.top(s) { Section { AdBanner(slot: 2) { nav.openKey(DummyAds.REMOVE) } }.listRowInsets(EdgeInsets()).listRowBackground(Color.clear) }

            Section {
                if list.isEmpty { Text("No reminders yet. Tap + to add one.").foregroundStyle(.secondary) }
                ForEach(list, id: \.item.id) { r in
                    let rv = rowValue(r.st, f)
                    Button { nav.openSheet("svc:\(r.item.id)") } label: {
                        HStack(spacing: 14) {
                            RowIcon(key: r.item.icon, tint: r.st.status.color)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(r.item.name).foregroundStyle(.primary)
                                Text(everyText(r.item, f)).font(.footnote).foregroundStyle(.secondary)
                                Gauge(value: min(max(r.st.frac, 0), 1)) { EmptyView() }
                                    .gaugeStyle(.accessoryLinearCapacity).tint(r.st.status.color.gradient)
                            }
                            VStack(alignment: .trailing, spacing: 0) {
                                Text(rv.v).font(.system(.headline, design: .rounded)).monospacedDigit().foregroundStyle(rv.red ? Color.red : Color.primary)
                                Text(rv.u).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                }
            } header: {
                Header27("Reminders", trailing: AnyView(Button("About", systemImage: "info.circle") { nav.help("reminders") }.labelStyle(.iconOnly)))
            } footer: { Text("Most urgent first.") }

            Section {
                let recs = v.records.sorted { $0.date > $1.date }
                if recs.isEmpty { Text("Log each visit. A full history helps at resale.").foregroundStyle(.secondary) }
                ForEach(recs, id: \.id) { r in
                    Button { nav.openSheet("rec:\(r.id)") } label: {
                        HStack(spacing: 14) {
                            RowIcon(key: "wrench", tint: .gray)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(r.title).foregroundStyle(.primary).lineLimit(1)
                                Text("\(dShort(r.date)) · \(f.short(r.odo)) km").font(.footnote).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if r.cost > 0 { Text(cur + f.short(r.cost)).monospacedDigit().foregroundStyle(.primary) }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                if let sp = serviceSpend(v.records) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(sp.monthly ? "Spend by month" : "Spend by year").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                            Spacer()
                            if let pk = sp.perKm { Text("\(cur)\(f.num(pk, 2)) per km").font(.caption).foregroundStyle(.secondary) }
                        }
                        Chart(Array(sp.buckets.enumerated()), id: \.offset) { _, b in
                            BarMark(x: .value("Period", b.0), y: .value("Spend", b.1))
                                .foregroundStyle(Color.accentColor.gradient).cornerRadius(5)
                        }
                        .chartXAxis { AxisMarks { _ in AxisValueLabel().font(.system(size: 9)) } }
                        .frame(height: 140)
                    }
                    .padding(.vertical, 6)
                }
                if !v.records.isEmpty {
                    LabeledContent("Spent on service", value: cur + f.num(v.records.reduce(0) { $0 + $1.cost }))
                }
            } header: {
                Header27("Workshop visits", trailing: AnyView(Button("Add visit") { nav.openSheet("rec:new") }))
            }

            Section {
                ForEach(v.checklist, id: \.id) { x in
                    Button { m.toggleCheck(x.id) } label: {
                        Label {
                            Text(x.text).strikethrough(x.done).foregroundStyle(x.done ? Color.secondary : Color.primary)
                        } icon: {
                            Image(systemName: x.done ? "checkmark.circle.fill" : "circle").foregroundStyle(x.done ? Color.green : Color.secondary)
                                .contentTransition(.symbolEffect(.replace))
                        }
                    }
                    .buttonStyle(.plain)
                    .swipeActions { Button("Remove", systemImage: "trash", role: .destructive) { m.deleteCheck(x.id) } }
                    .accessibilityAddTraits(x.done ? .isSelected : [])
                }
                HStack {
                    Image(systemName: "plus.circle").foregroundStyle(.tint)
                    TextField("A rattle, a squeak, a part to fix…", text: $note)
                        .submitLabel(.done).focused($noteFocused)
                        .onSubmit { if !note.isBlank { m.addCheck(note); note = ""; noteFocused = true } }
                        .onChange(of: note) { _, t in if t.count > 80 { note = String(t.prefix(80)) } }
                }
            } header: {
                Header27("For the mechanic", trailing: AnyView(Text("\(v.checklist.filter { !$0.done }.count) open").foregroundStyle(.secondary)))
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Service")
        .navigationSubtitle("Jobs and visits for \(vehicleTitle(s))")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Add reminder", systemImage: "bell.badge") { nav.openSheet("svc-edit:new") }
                    Button("Log a workshop visit", systemImage: "wrench.and.screwdriver") { nav.openSheet("rec:new") }
                } label: { Label("Add", systemImage: "plus") }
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
        List {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Range left").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                    Metric(value: fs.range.map { "≈" + f.num($0) } ?? "—", unit: "km", style: .largeTitle)
                    Gauge(value: Double(fs.bars ?? 0), in: 0...6) { EmptyView() }
                        .gaugeStyle(.accessoryLinearCapacity)
                        .tint(fs.onReserve ? Color.red.gradient : Color.green.gradient)
                    Text((fs.litresLeft.map { "≈\(f.num($0, 1)) of \(tankL) L" } ?? "\(tankL) L tank · \(f.num(fs.reserve, 1)) L reserve") +
                         (fs.sinceFull.map { " · \(f.num($0)) km since full" } ?? ""))
                        .font(.footnote).foregroundStyle(.secondary)
                    if fs.range == nil || fs.tanks.count < 3 {
                        Button("What’s “to the brim”?", systemImage: "info.circle") { nav.help("brim") }.font(.footnote)
                    }
                }
                .padding(.vertical, 6)
                Button { nav.openSheet("fuel:new") } label: {
                    Label("Log fuel", systemImage: "fuelpump.fill").frame(maxWidth: .infinity).padding(.vertical, 4)
                }
                .buttonStyle(.glassProminent)
                .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
            } footer: {
                if fs.reserve > 0 {
                    Text("Reserve below \(f.num(fs.reserve, 1)) L" + (fs.avg.map { ", about \(f.num(fs.reserve * $0)) km" } ?? "") + ".")
                        .foregroundStyle(fs.onReserve ? Color.red : Color.secondary)
                }
            }
            if DummyAds.top(s) { Section { AdBanner(slot: 3) { nav.openKey(DummyAds.REMOVE) } }.listRowInsets(EdgeInsets()).listRowBackground(Color.clear) }

            Section {
                HStack(alignment: .top) {
                    Stat27(k: "Average", v: f.num(fs.avg, 1) + " km/L")
                    Stat27(k: "Last tank", v: f.num(fs.lastTank, 1))
                    Stat27(k: "Lifetime", v: f.num(fs.lifetime, 1))
                }
                if fs.tanks.count >= 2 {
                    Chart {
                        ForEach(Array(fs.tanks.enumerated()), id: \.offset) { i, t in
                            LineMark(x: .value("Tank", i + 1), y: .value("km/L", t.kmpl))
                                .interpolationMethod(.catmullRom)
                                .foregroundStyle(Color.accentColor)
                            PointMark(x: .value("Tank", i + 1), y: .value("km/L", t.kmpl))
                                .foregroundStyle(Color.accentColor)
                        }
                        if let avg = fs.avg {
                            RuleMark(y: .value("Average", avg)).foregroundStyle(Color.secondary).lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        }
                    }
                    .chartXAxis(.hidden)
                    .frame(height: 150)
                    .padding(.vertical, 6)
                    .accessibilityLabel("km per litre, by tank")
                }
            } header: {
                Header27("Mileage", trailing: AnyView(Button("About", systemImage: "info.circle") { nav.help("mileage") }.labelStyle(.iconOnly)))
            } footer: { Text("Mileage counts only between full tanks. Top-ups roll into the next full one.") }

            Section {
                LabeledContent("Cost per km", value: fs.costPerKm.map { cur + f.num($0, 2) } ?? "—")
                LabeledContent("Last 30 days", value: "\(plural(fs.last30.count, "fill", "fills")) · \(f.num(fs.last30.litres, 1)) L · \(cur)\(f.num(fs.last30.cost))")
                LabeledContent("All fuel", value: cur + f.num(fs.totalSpent))
                LabeledContent("Service & repairs", value: cur + f.num(service))
                LabeledContent("Total to run", value: cur + f.num(fs.totalSpent + service)).fontWeight(.semibold)
                Button { nav.openSheet("fuelprice") } label: {
                    LabeledContent("Price per litre") {
                        HStack(spacing: 6) { Text(cur + f.num(fuelPriceOf(s), 2)); Image(systemName: "pencil").foregroundStyle(.tint) }
                    }
                }
                .foregroundStyle(.primary)
            } header: {
                Header27("Cost", trailing: AnyView(Button("About", systemImage: "info.circle") { nav.help("cost") }.labelStyle(.iconOnly)))
            }

            Section {
                if entries.isEmpty {
                    ContentUnavailableView("No fill-ups yet", systemImage: "fuelpump", description: Text("Tap Log fuel at the pump."))
                }
                ForEach(entries, id: \.id) { e in
                    Button { nav.openSheet("fuel:\(e.id)") } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(dMed(e.ts)).font(.body.weight(.medium)).foregroundStyle(.primary)
                                Text("\(e.full ? "Full" : "Top-up") · \(f.num(e.odo)) km · \(cur)\(f.num(e.cost))").font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer()
                            if let k = kmplById[e.id] { Metric(value: f.num(k, 1), unit: "km/L", style: .headline) }
                            else { Metric(value: f.num(e.litres, 1), unit: "L", style: .headline) }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            } header: { Header27("Fill-ups", trailing: AnyView(Text("\(entries.count)").foregroundStyle(.secondary))) }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Fuel")
        .navigationSubtitle("Fill-ups for \(vehicleTitle(s))")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { Button("Log fuel", systemImage: "plus") { nav.openSheet("fuel:new") } }
        }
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
        List {
            Section {
                VStack(spacing: 10) {
                    Button { nav.openSheet("avatar") } label: {
                        Avatar(key: p.avatar, size: 104, photo: p.photo)
                            .overlay(alignment: .bottomTrailing) {
                                Image(systemName: "pencil").font(.footnote.weight(.semibold))
                                    .frame(width: 32, height: 32).glassEffect(.regular.interactive(), in: Circle())
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Change picture")
                    Text(shortName(p.name).ifEmpty("Your profile")).font(.title.weight(.bold))
                    Text("Rider since \(dMonthYear(p.since > 0 ? p.since : now))").foregroundStyle(.secondary)
                    HStack {
                        Stat27(k: "Bikes", v: "\(s.vehicles.count)")
                        Stat27(k: "Ridden", v: f.short(totalKm) + " km")
                        Stat27(k: "Rides", v: f.short(Double(rides)))
                    }
                    .padding(.top, 8)
                }
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
            }
            card("About you", key: "prof:about", rows: [("Name", p.name), ("Phone", p.phone), ("Email", p.email), ("City", p.city)])
            card("Driving licence", key: "prof:licence", rows: [("Licence number", p.licenceNo), ("Valid till", p.licenceExpiry.map { dFull($0) } ?? "")],
                 footer: licenceNote(p.licenceExpiry, now, india: s.country.code == "IN"))
            card("Medical ID", key: "prof:medical", rows: [("Blood group", p.blood), ("Allergies & notes", p.medical),
                                                           ("Emergency contact", [p.iceName, p.icePhone].filter { !$0.isBlank }.joined(separator: " · "))],
                 noneFor: "Allergies & notes")
            Section {
                Label("Your profile stays on this phone. It’s in your backup, and nowhere else.", systemImage: "lock")
                    .font(.footnote).foregroundStyle(.secondary)
                    .listRowBackground(Color.clear)
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Profile")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func licenceNote(_ exp: Int?, _ now: Int, india: Bool) -> String? {
        guard let exp, exp - now < 60 * DAY_MS else { return nil }
        return (exp < now ? "Your licence has expired." : "Your licence expires soon.") + (india ? " Renew it on Parivahan." : "")
    }

    private func card(_ title: String, key: String, rows: [(String, String)], footer: String? = nil, noneFor: String? = nil) -> some View {
        Section {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, r in
                LabeledContent(r.0) {
                    Text(r.1.isBlank ? (r.0 == noneFor ? "None" : "Add") : r.1)
                        .foregroundStyle(r.1.isBlank ? Color(uiColor: .tertiaryLabel) : Color.primary)
                }
            }
        } header: {
            Header27(title, trailing: AnyView(Button("Edit") { nav.openSheet(key) }.accessibilityLabel("Edit \(title)")))
        } footer: {
            if let footer { Text(footer).foregroundStyle(.red) }
        }
    }
}
