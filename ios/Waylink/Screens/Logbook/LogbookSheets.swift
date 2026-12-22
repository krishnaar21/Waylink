import SwiftUI
import WaylinkCore

/// Builds the Logbook sheets (svc, svc-edit, rec, odo, trip), or nil if [key] isn't one of them.
@MainActor
func logbookSheet(_ key: String, _ x: SheetCtx) -> SheetSpec? {
    let k = key.substringBefore(":")
    let arg = key.substringAfter(":", "")
    let s = x.s, v = s.vehicle, f = x.f
    switch k {
    case "svc":
        guard let it = v.service.first(where: { $0.id == arg }) else { return nil }
        return SheetSpec(it.name, "\(clip(vehicleTitle(s), 18)) · \(everyText(it, f))") { SvcBody(id: it.id) }
    case "svc-edit":
        let isNew = arg == "new"
        if !isNew && !v.service.contains(where: { $0.id == arg }) { return nil }
        return SheetSpec(isNew ? "New reminder" : "Edit reminder", "Service") { SvcEditBody(id: isNew ? nil : arg) }
    case "rec":
        let isNew = arg == "new"
        let r = v.records.first { $0.id == arg }
        if !isNew && r == nil { return nil }
        return SheetSpec(isNew ? "Log a visit" : r!.title, "Workshop visit") { RecBody(id: isNew ? nil : arg) }
    case "odo":
        return SheetSpec("Odometer", vehicleTitle(s)) { OdoBody() }
    case "trip":
        let t = arg == "A" ? v.tripA : v.tripB
        return SheetSpec("Trip \(arg) · \(f.num(t.km, 1)) km") {
            Gap(12)
            Lead("Since \(dFull(t.since)). Every ride you record adds to it.")
            Gap(24)
            Btn("Reset trip \(arg)", fill: true) { x.m.resetTrip(arg); x.nav.close() }
        }
    default: return nil
    }
}

private struct SvcBody: View {
    let id: String
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    @State private var picking = false
    @State private var pickDate = nowMs()
    @State private var pickKm: String? = nil

    var body: some View {
        let s = m.s, v = s.vehicle, f = m.fmt()
        if let it = v.service.first(where: { $0.id == id }) {
            let st = serviceStatus(v.odo, it)
            let rv = rowValue(st, f)
            let md = s.model
            let hint: String? = {
                switch it.kind {
                case "oil", "service": return md.oil
                case "tyres": return "Cold: \(md.psi[0]) front, \(md.psi[2]) rear psi solo. \(md.psi[1]) / \(md.psi[3]) with a pillion."
                case "chain": return "Slack \(md.chain.replacingOccurrences(of: " slack", with: ""))."
                case "coolant": return md.coolant
                default: return nil
                }
            }()
            HStack(alignment: .firstTextBaseline) {
                BigValue(value: rv.v, unit: st.status == .OVERDUE ? rv.u : rv.u + " left", size: 52, color: rv.red ? c.red : c.ink, unitSize: 14, unitColor: rv.red ? c.red : c.ink3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Txt("Last done \(dMed(it.lastDate))", T.row, c.ink2)
            }
            .padding(.top, 16)
            Gap(12)
            JobGauge(st: st, n: 10, height: 6, labels: true)
            Gap(14)
            Lead(dueSentence(st, f))
            if let hint { Hint(hint) }
            Gap(20)
            Btn("Mark as done", icon: "check", fill: true) { m.serviceDone(id); nav.close() }
            Gap(24)
            Txt("Done earlier?", T.eyebrow, c.ink3)
            Gap(8)
            HStack(spacing: 8) {
                Chip("Yesterday") { m.serviceEarlier(id, days: 1); nav.close() }
                Chip("Last week") { m.serviceEarlier(id, days: 7); nav.close() }
                Chip("Pick a date", icon: "cal", on: picking) { withAnimation(Motion.spring(300)) { picking = true } }
            }
            if picking {
                let km = Binding(get: { pickKm ?? numText(v.odo.rounded()) }, set: { pickKm = $0 })
                Two(left: { FormField("Date") { DateField(pickDate, max: nowMs()) { pickDate = $0 } } },
                    right: { FormField("At") { Input(filtered(km, digitsOnly(7)), placeholder: "0", suffix: "km", label: "Odometer when done", kind: .number) } })
                Gap(12)
                Btn("Save", fill: true) {
                    m.serviceDone(id, at: pickDate, km: parseNum(km.wrappedValue) ?? v.odo)
                    m.toast("\(it.name) · logged \(dFull(pickDate))", log: "Service marked done")
                    nav.close()
                }
            }
            Gap(20)
            Hairline()
            HStack(spacing: 8) {
                Ic("edit", size: 16, tint: c.ink2)
                Txt("Edit reminder", T.body.with(size: 15.5), c.ink).frame(maxWidth: .infinity, alignment: .leading)
                Ic("chev", size: 16, tint: c.ink3)
            }
            .padding(.vertical, 14)
            .contentShape(Rectangle())
            .pressable(label: "Edit reminder") { nav.open("svc-edit:\(id)") }
        }
    }
}

private struct SvcEditBody: View {
    let id: String?
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    @State private var loaded = false
    @State private var name = ""
    @State private var icon = "wrench"
    @State private var by = "km"
    @State private var everyKm = "1000"
    @State private var months = "6"
    @State private var target = ""
    @State private var lastKm = ""
    @State private var lastDate = nowMs()
    @State private var first = false
    @State private var firstKm = ""
    @State private var firstDate = nowMs() + 30 * 86_400_000

    var body: some View {
        let v = m.s.vehicle
        let it = id.flatMap { i in v.service.first { $0.id == i } }
        let milestone = it?.milestone == true
        let km = by != "time", time = by != "km"
        Group {
            FormField("Name") { Input($name, placeholder: "Clutch cable lube", label: "Name", maxLength: 40) }
            FormField("Icon") { IconGrid(picked: icon) { icon = $0 } }
            if milestone {
                FormField("Next service at") { Input(filtered($target, digitsOnly(7)), placeholder: "0", suffix: "km", label: "Next service at", kind: .number) }
                Hint("Bajaj schedule: 500 km, 5,000 km, 10,000 km, then every 5,000.")
            } else {
                FormField("Due by") {
                    HStack(spacing: 8) {
                        ForEach([("km", "Distance"), ("time", "Time"), ("both", "Both")], id: \.0) { k, t in
                            Chip(t, on: by == k) { by = k }
                        }
                        Spacer(minLength: 0)
                    }
                }
                if km { FormField("Every") { NumStepper(value: filtered($everyKm, digitsOnly(7)), suffix: "km", label: "Every, km", step: 500, kind: .number) } }
                if time { FormField(km ? "Or every" : "Every") { NumStepper(value: filtered($months, decimalOnly(5)), suffix: "months", label: "Every, months", step: 1, kind: .decimal) } }
                if km && time { Hint("Due at whichever comes first.") }
            }
            Two(left: { FormField("Last done at") { Input(filtered($lastKm, digitsOnly(7)), placeholder: "0", suffix: "km", label: "Last done at, km", kind: .number) } },
                right: { FormField("On") { DateField(lastDate, label: "Last done on", max: nowMs()) { lastDate = $0 } } })
            if !milestone {
                Gap(18)
                HStack {
                    VStack(alignment: .leading, spacing: 0) {
                        Txt("Different first service", T.rowTitle, c.ink)
                        Txt("New parts often get an early first check.", T.rowSub, c.ink3)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    WSwitch(on: first, label: "Different first service") { withAnimation(Motion.spring(300)) { first.toggle() } }
                }
                if first {
                    if km { FormField("First due at") { Input(filtered($firstKm, digitsOnly(7)), placeholder: "0", suffix: "km", label: "First due at, km", kind: .number) } }
                    if time { FormField(km ? "Or first due on" : "First due on") { DateField(firstDate, label: "First due on") { firstDate = $0 } } }
                    Hint("After that, every interval as set above.")
                }
            }
            Gap(24)
            Btn("Save", fill: true) {
                let ek = km ? parseNum(everyKm) ?? 0 : 0
                let em = time ? parseNum(months) ?? 0 : 0
                if let err = m.saveService(id, name: name, everyKm: ek, everyMonths: em, targetKm: parseNum(target), lastKm: parseNum(lastKm) ?? 0, lastDate: lastDate,
                                           icon: icon, firstKm: first && km ? parseNum(firstKm) : nil, firstDate: first && time ? firstDate : nil) {
                    m.toast(err)
                } else { nav.close() }
            }
            if let id {
                Gap(8)
                Btn("Delete reminder", kind: .danger, fill: true) { m.deleteService(id); nav.close() }
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            name = it?.name ?? ""
            icon = it?.icon ?? "wrench"
            if let it { by = it.everyKm > 0 && it.everyDays > 0 ? "both" : it.everyDays > 0 ? "time" : "km" }
            if let it, it.everyKm > 0 { everyKm = numText(it.everyKm) }
            if let it, it.everyDays > 0 { months = numText((Double(it.everyDays) / 30.4 * 10).rounded() / 10) }
            target = numText(it?.targetKm)
            lastKm = numText((it?.lastKm ?? v.odo).rounded())
            lastDate = it?.lastDate ?? nowMs()
            first = it?.firstKm != nil || it?.firstDate != nil
            firstKm = numText(it?.firstKm ?? ((v.odo / 100).rounded() * 100 + 500))
            firstDate = it?.firstDate ?? (nowMs() + 30 * 86_400_000)
        }
    }
}

/// Five to a row; the picked one turns ink.
private struct IconGrid: View {
    let picked: String
    let onPick: (String) -> Void
    @Environment(\.w) private var c
    var body: some View {
        let rows = stride(from: 0, to: SERVICE_ICONS.count, by: 5).map { Array(SERVICE_ICONS[$0..<min($0 + 5, SERVICE_ICONS.count)]) }
        VStack(spacing: 8) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 8) {
                    ForEach(row, id: \.self) { ic in
                        let on = ic == picked
                        RoundedRectangle(cornerRadius: 14, style: .continuous).fill(on ? c.ink : c.raised).frame(height: 48)
                            .overlay(Ic(ic, size: 21, tint: on ? c.bg : c.ink2))
                            .frame(maxWidth: .infinity)
                            .pressable(label: "Icon \(ic)", scale: 0.92) { onPick(ic) }
                            .accessibilityAddTraits(on ? .isSelected : [])
                    }
                    ForEach(0..<(5 - row.count), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                }
            }
        }
    }
}

/// A number with − and + either side.
private struct NumStepper: View {
    let value: Binding<String>
    let suffix: String
    let label: String
    let step: Double
    let kind: InputKind
    @Environment(\.w) private var c
    var body: some View {
        HStack(spacing: 8) {
            StepBtn(plus: false, label: "Less, \(label)") { bump(-step) }
            Input(value, placeholder: "0", suffix: suffix, label: label, kind: kind)
            StepBtn(plus: true, label: "More, \(label)") { bump(step) }
        }
    }
    private func bump(_ d: Double) {
        let n = max(0, (parseNum(value.wrappedValue) ?? 0) + d)
        value.wrappedValue = numText((n / step).rounded() * step)
    }
}

private struct StepBtn: View {
    let plus: Bool
    let label: String
    let action: () -> Void
    @Environment(\.w) private var c
    var body: some View {
        Circle().fill(c.raised).frame(width: 48, height: 48)
            .overlay {
                if plus { Ic("plus", size: 18, tint: c.ink) } else { RoundedRectangle(cornerRadius: 1).fill(c.ink).frame(width: 14, height: 2) }
            }
            .pressable(label: label, scale: 0.9, action: action)
    }
}

private struct RecBody: View {
    let id: String?
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @State private var loaded = false
    @State private var title = ""
    @State private var date = nowMs()
    @State private var odo = ""
    @State private var workshop = ""
    @State private var cost = ""
    @State private var notes = ""

    var body: some View {
        let s = m.s, v = s.vehicle
        Group {
            FormField("What was done") { Input($title, placeholder: "4th paid service", label: "What was done") }
            Two(left: { FormField("Date") { DateField(date, max: nowMs()) { date = $0 } } },
                right: { FormField("Odometer") { Input(filtered($odo, digitsOnly(7)), placeholder: "0", suffix: "km", label: "Odometer", kind: .number) } })
            Two(left: { FormField("Workshop") { Input($workshop, placeholder: "Sri Ganesh Bajaj", label: "Workshop", maxLength: 40) } },
                right: { FormField("Cost") { Input(filtered($cost, decimalOnly(9)), placeholder: "0", suffix: s.country.cur, label: "Cost", kind: .decimal) } })
            FormField("Notes") { Input($notes, placeholder: "Oil, filter, chain set…", label: "Notes", maxLength: 500, multiline: true) }
            Gap(24)
            Btn("Save", fill: true) {
                if title.isBlank { m.toast("What was done?") }
                else { m.saveRecord(id, title: title, date: date, odo: parseNum(odo) ?? 0, workshop: workshop, cost: parseNum(cost) ?? 0, notes: notes); nav.close() }
            }
            if let id {
                Gap(8)
                Btn("Delete visit", kind: .danger, fill: true) { m.deleteRecord(id); nav.close() }
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            let r = id.flatMap { i in v.records.first { $0.id == i } }
            title = r?.title ?? ""; date = r?.date ?? nowMs(); odo = numText((r?.odo ?? v.odo).rounded())
            workshop = r?.workshop ?? ""; cost = r.map { $0.cost > 0 ? numText($0.cost) : "" } ?? ""; notes = r?.notes ?? ""
        }
    }
}

private struct OdoBody: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @State private var odo: String? = nil
    var body: some View {
        let b = Binding(get: { odo ?? numText(m.s.vehicle.odo) }, set: { odo = $0 })
        // Web fieldForm: the sheet title names the field, so the input has no label of its own.
        Input(filtered(b, decimalOnly(9)), placeholder: "0", suffix: "km", label: "Odometer", kind: .decimal).padding(.top, 18)
        Hint("Recorded rides add to this. Fix it here if it drifts.")
        Gap(24)
        Btn("Save", fill: true) {
            if let n = parseNum(b.wrappedValue), n >= 0 { m.setOdometer(n); nav.close() } else { m.toast("Enter a number.") }
        }
    }
}
