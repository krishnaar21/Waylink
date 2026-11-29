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
            PageHead("Service", sub: "Jobs and visits for \(clip(vehicleTitle(s), 24))", onBack: { nav.goPage(nil) }) {
                CircleBtn("plus", "Add reminder") { nav.openSheet("svc-edit:new") }
            }
            Hero(v: verdict, line: verdict.line)
            Gap(12)
            HStack(spacing: 8) {
                Txt("Odometer now", T.eyebrow, c.ink3).frame(maxWidth: .infinity, alignment: .leading)
                BigValue(value: f.num(v.odo.rounded(.down)), unit: "km", size: 30)
                Ic("edit", size: 18, tint: c.ink4)
            }
            .padding(.horizontal, 20).padding(.vertical, 18)
            .card(20)
            .pressable(label: "Odometer, edit") { nav.openSheet("odo") }
            if DummyAds.top(s) { AdBanner(slot: 2) { nav.openKey(DummyAds.REMOVE) }.padding(.top, 12) }

            SectionGap()
            SectionHead("Reminders · most urgent first", help: { nav.help("reminders") })
            ListCard {
                if list.isEmpty { Empty("No reminders yet. Tap + to add one.") }
                ForEach(Array(list.enumerated()), id: \.element.item.id) { i, r in
                    if i > 0 { Hairline(start: 20) }
                    ServiceRowItem(r: r, f: f) { nav.openSheet("svc:\(r.item.id)") }
                }
            }

            SectionGap()
            SectionHead("Workshop visits", help: { nav.help("visits") }) { LinkText("Add visit") { nav.openSheet("rec:new") } }
            if v.records.isEmpty { ListCard { Empty("Log each visit. A full history helps at resale.") } }
            else {
                let ads = DummyAds.lists(s)
                let recs = v.records.sorted { $0.date > $1.date }
                ListCard {
                    ForEach(Array(recs.enumerated()), id: \.element.id) { i, r in
                        if ads && i == 3 { Hairline(); AdRow(slot: 2, start: 16) }
                        if i > 0 { Hairline(start: 16) }
                        HStack(spacing: 12) {
                            IconTile("wrench", size: 40, iconSize: 19)
                            VStack(alignment: .leading, spacing: 0) {
                                HStack(alignment: .top, spacing: 12) {
                                    Txt(r.title, T.body.with(size: 15.5, weight: 500, lineHeight: 20.15), c.ink, maxLines: 1).frame(maxWidth: .infinity, alignment: .leading)
                                    if r.cost > 0 { Txt(cur + f.short(r.cost), T.rowTitle, c.ink) }
                                }
                                Txt("\(dShort(r.date)) · \(f.short(r.odo)) km", T.rowSub, c.ink3, maxLines: 1)
                            }
                        }
                        .padding(.horizontal, 16).padding(.vertical, 13)
                        .contentShape(Rectangle())
                        .pressable(label: r.title) { nav.openSheet("rec:\(r.id)") }
                    }
                    if ads && recs.count <= 3 { Hairline(); AdRow(slot: 2, start: 16) }
                }
                if let sp = serviceSpend(v.records) { SpendChart(sp: sp, cur: cur, f: f) }
                HStack {
                    Txt("Spent on service", T.row, c.ink3)
                    Spacer()
                    Txt(cur + f.num(v.records.reduce(0) { $0 + $1.cost }), T.row.with(weight: 500), c.ink)
                }
                .padding(.horizontal, 4).padding(.top, 12)
            }

            SectionGap()
            SectionHead("For the mechanic", help: { nav.help("mechanic") }) {
                Txt("\(v.checklist.filter { !$0.done }.count) open", T.eyebrow.with(size: 14), c.ink3)
            }
            ListCard {
                ForEach(Array(v.checklist.enumerated()), id: \.element.id) { i, x in
                    if i > 0 { Hairline(start: 16) }
                    HStack(spacing: 14) {
                        CheckCircle(on: x.done, label: x.text) { m.toggleCheck(x.id) }
                        Text(verbatim: x.text).tstyle(T.body.with(lineHeight: 22.4)).strikethrough(x.done).foregroundStyle(x.done ? c.ink3 : c.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        CircleBtn("x", "Remove \(x.text)", tint: c.ink2, size: 36, flat: true) { m.deleteCheck(x.id) }
                    }
                    .padding(.leading, 16).padding(.trailing, 6).padding(.vertical, 14)
                }
                if !v.checklist.isEmpty { Hairline(start: 16) }
                AddCheck { m.addCheck($0) }
            }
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
