import SwiftUI
import WaylinkCore

func clip(_ t: String, _ n: Int) -> String { t.count > n ? String(t.prefix(n - 1)).trimmed + "…" : t }

/// The Logbook page, a port of logbook() in web-v0/js/views.js. Sheet keys: "svc:<id>", "svc-edit:new", "rec:<id>", "odo".
struct LogbookScreen: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c

    var body: some View {
        let s = m.s, f = m.fmt(), v = s.vehicle
        let list = sortedService(v)
        let verdict = verdictOf(list)
        let cur = s.country.cur
        Page(bottom: TABBAR_H) {
            // r35 Logbook: odometer card, reminders with progress, visits with a spend sentence, the mechanic's list.
            PageHead("Logbook", sub: "Service", onBack: { nav.goPage(nil) }) {
                CircleBtn("plus", "Add reminder") { nav.openSheet("svc-edit:new") }
            }
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    BigValue(value: f.num(v.odo.rounded(.down)), unit: "km", size: 30)
                    Txt("Odometer now", T.rowSub, c.ink3)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Btn("Edit", kind: .soft, icon: "edit", small: true, compact: true) { nav.openSheet("odo") }
            }
            .padding(16)
            .card(20)
            if DummyAds.top(s) { AdBanner(slot: 2) { nav.openKey(DummyAds.REMOVE) }.padding(.top, 12) }

            Gap(12)
            VStack(alignment: .leading, spacing: 0) {
                CardTitle("Reminders · most urgent first") { LinkText("+ Add") { nav.openSheet("svc-edit:new") } }
                if list.isEmpty { Empty("No reminders yet. Tap + to add one.") }
                ForEach(Array(list.enumerated()), id: \.element.item.id) { i, r in
                    if i > 0 { Hairline().padding(.vertical, 12) }
                    let (val, unit) = dueText(r.st, f)
                    let tone = r.st.status == .OVERDUE ? c.red : r.st.status == .SOON ? c.amber : c.ink
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            Txt(r.item.name, T.rowTitle, c.ink, maxLines: 1)
                            Spacer(minLength: 8)
                            Txt(r.st.status == .OVERDUE ? "\(val) \(unit)" : "in \(val) \(unit)", T.rowSub.with(weight: 500), tone == c.ink ? c.ink3 : tone, maxLines: 1)
                        }
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                Capsule().fill(c.inkA(0.08))
                                Capsule().fill(tone).frame(width: g.size.width * max(0.03, min(1, r.st.frac)))
                            }
                        }
                        .frame(height: 6).padding(.top, 8)
                        Txt(r.item.everyKm > 0 ? "Every \(f.num(r.item.everyKm)) km" : r.item.everyDays > 0 ? "Every \(r.item.everyDays) days" : "Once", T.rowSub.with(size: 12.5), c.ink3).padding(.top, 8)
                    }
                    .contentShape(Rectangle())
                    .pressable(label: r.item.name, scale: 0.99) { nav.openSheet("svc:\(r.item.id)") }
                }
            }
            .padding(16)
            .card(20)

            Gap(12)
            let recs = v.records.sorted { $0.date > $1.date }
            let ads = DummyAds.lists(s)
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    CardTitle("Workshop visits") { LinkText("+ Add") { nav.openSheet("rec:new") } }
                    if recs.isEmpty { Empty("Log each visit. A full history helps at resale.") }
                    ForEach(Array(recs.enumerated()), id: \.element.id) { i, r in
                        if ads && i == 3 { Hairline(); AdRow(slot: 2, start: 0) }
                        if i > 0 { Hairline() }
                        HStack(spacing: 12) {
                            IconTile("wrench", size: 36, radius: 9, iconSize: 17, bg: c.inkA(0.06), tint: c.ink2)
                            VStack(alignment: .leading, spacing: 1) {
                                Txt(r.title, T.rowTitle, c.ink, maxLines: 1)
                                Txt(([r.workshop.substringBefore(",")].filter { !$0.isBlank } + [dShort(r.date), "\(f.short(r.odo)) km"]).joined(separator: " · "), T.rowSub.with(size: 12.5), c.ink3, maxLines: 1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            if r.cost > 0 { Txt(cur + f.num(r.cost), T.rowTitle, c.ink, maxLines: 1) }
                        }
                        .padding(.vertical, 9)
                        .contentShape(Rectangle())
                        .pressable(label: r.title, scale: 0.99) { nav.openSheet("rec:\(r.id)") }
                    }
                    if let sp = serviceSpend(v.records) { SpendChart(sp: sp, cur: cur, f: f) }
                }
                .padding(16)
                if !recs.isEmpty {
                    let yr = LocalDay.today().year
                    let thisYear = recs.filter { LocalDay.of($0.date).year == yr }
                    let spent = thisYear.reduce(0) { $0 + $1.cost }
                    sentence(thisYear.isEmpty
                             ? [("\(cur)\(f.num(recs.reduce(0) { $0 + $1.cost }))", true), (" spent on service over ", false), (plural(recs.count, "workshop visit", "workshop visits"), true), (".", false)]
                             : [("\(cur)\(f.num(spent))", true), (" spent on service this year over ", false), (plural(thisYear.count, "workshop visit", "workshop visits"), true), (".", false)],
                             ink: c.ink, grey: c.ink3)
                        .lineSpacing(3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .background(c.inkA(0.045))
                        .overlay(alignment: .top) { DashLine().stroke(c.inkA(0.07), style: StrokeStyle(lineWidth: 1, dash: [3, 3])).frame(height: 1) }
                }
            }
            .card(20)

            Gap(12)
            VStack(alignment: .leading, spacing: 0) {
                CardTitle("For the mechanic") { Txt("\(v.checklist.filter { !$0.done }.count) open", T.rowSub, c.ink3) }
                ForEach(Array(v.checklist.enumerated()), id: \.element.id) { i, x in
                    if i > 0 { Hairline() }
                    HStack(spacing: 12) {
                        CheckCircle(on: x.done, label: x.text) { m.toggleCheck(x.id) }
                        Text(verbatim: x.text).tstyle(T.body.with(size: 15, lineHeight: 21)).strikethrough(x.done).foregroundStyle(x.done ? c.ink3 : c.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        CircleBtn("x", "Remove \(x.text)", tint: c.ink2, size: 32, flat: true) { m.deleteCheck(x.id) }
                    }
                    .padding(.vertical, 8)
                }
                if !v.checklist.isEmpty { Hairline() }
                AddCheck { m.addCheck($0) }.padding(.horizontal, -16)
            }
            .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 2)
            .card(20)
        }
    }
}

struct Empty: View {
    let text: String
    @Environment(\.w) private var c
    init(_ text: String) { self.text = text }
    var body: some View {
        Txt(text, T.row.with(size: 14.5, lineHeight: 21.75), c.ink3).multilineTextAlignment(.center)
            .frame(maxWidth: .infinity).padding(.horizontal, 22).padding(.vertical, 30)
    }
}

/// The last checklist row: a faint tick and an inline field. Return adds the note and keeps focus.
private struct AddCheck: View {
    let onAdd: (String) -> Void
    @State private var text = ""
    @FocusState private var focused: Bool
    @Environment(\.w) private var c
    var body: some View {
        HStack(spacing: 14) {
            Circle().strokeBorder(c.ink4.opacity(0.6), lineWidth: 1.5).frame(width: 24, height: 24)
            ZStack(alignment: .leading) {
                if text.isEmpty { Txt("A rattle, a squeak, a part to fix…", T.body.with(size: 15.5), c.ink4, maxLines: 1).allowsHitTesting(false) }
                TextField("", text: $text)
                    .tstyle(T.body.with(size: 15.5)).foregroundStyle(c.ink).tint(c.accent)
                    .textInputAutocapitalization(.sentences).submitLabel(.done).focused($focused)
                    .onSubmit { if !text.isBlank { onAdd(text); text = ""; focused = true } }
                    .onChange(of: text) { _, v in if v.count > 80 { text = String(v.prefix(80)) } }
                    .accessibilityLabel("Add a note for the mechanic")
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 18)
    }
}

/// Service spend as bars (by month or year), with the total and cost per km.
private struct SpendChart: View {
    let sp: Spend
    let cur: String
    let f: Fmt
    @Environment(\.w) private var c
    var body: some View {
        let mx = max(sp.buckets.map(\.1).max() ?? 1, 1)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 0) {
                    Txt(sp.monthly ? "Spend by month" : "Spend by year", T.eyebrow, c.ink3)
                    Txt(cur + f.num(sp.total), T.big(28), c.ink)
                }
                Spacer()
                if let pk = sp.perKm { Txt("\(cur)\(f.num(pk, 2)) per km", T.rowSub, c.ink3) }
            }
            Gap(14)
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(Array(sp.buckets.enumerated()), id: \.offset) { _, b in
                    GeometryReader { g in
                        ZStack(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: 6, style: .continuous).fill(c.inkA(0.06))
                            if b.1 > 0 { RoundedRectangle(cornerRadius: 6, style: .continuous).fill(c.accent).frame(height: g.size.height * b.1 / mx) }
                        }
                    }
                    .accessibilityLabel(cur + f.num(b.1))
                }
            }
            .frame(height: 110)
            Gap(6)
            HStack(spacing: 6) {
                ForEach(Array(sp.buckets.enumerated()), id: \.offset) { _, b in
                    Txt(b.0, T.rowSub.with(size: 10), c.ink3, maxLines: 1).frame(maxWidth: .infinity)
                }
            }
        }
        .padding(16)
        .background(c.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .padding(.top, 12)
    }
}
