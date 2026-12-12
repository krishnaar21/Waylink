import SwiftUI
import WaylinkCore

/// The Profile page, a port of profile() in web-v0/js/views.js (Android shell/ProfileScreen.kt).
struct ProfileScreen: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    @Environment(\.barBack) private var barBack

    var body: some View {
        let s = m.s, f = m.fmt(), p = s.profile
        let totalKm = s.vehicles.sumOf { $0.odo }
        let rides = s.vehicles.sumOfInt { $0.trips.count }
        let now = nowMs()
        Page(bottom: TABBAR_H) {
            HStack { if !barBack { CircleBtn("back", "Back") { nav.goPage(nil) } }; Spacer() }
                .frame(height: 44).padding(.top, 4)
            Gap(46)
            VStack(spacing: 0) {
                ZStack(alignment: .bottomTrailing) {
                    Avatar(key: p.avatar, size: 96, photo: p.photo)
                    Ic("edit", size: 15, tint: c.ink)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(c.raised).shadow(color: Color(red: 0.06, green: 0.09, blue: 0.14).opacity(0.22), radius: 3, y: 1))
                        .offset(x: 4, y: 4)
                }
                .pressable(label: "Change picture") { nav.openSheet("avatar") }
                Gap(15)
                Txt(shortName(p.name).ifEmpty("Your profile"), T.title, c.ink, maxLines: 1).accessibilityAddTraits(.isHeader)
                Txt("Rider since \(dMonthYear(p.since > 0 ? p.since : now))", T.subtitle, c.ink3)
            }
            .frame(maxWidth: .infinity)
            Gap(12)
            Stat3(cells: [("Bikes", "\(s.vehicles.count)", ""), ("Ridden", f.short(totalKm), "km"), ("Rides", f.short(Double(rides)), "")])

            ProfCard(title: "About you", onEdit: { nav.openSheet("prof:about") },
                     rows: [("Name", p.name), ("Phone", p.phone), ("Email", p.email), ("City", p.city)])
            ProfCard(title: "Driving licence", onEdit: { nav.openSheet("prof:licence") },
                     rows: [("Licence number", p.licenceNo), ("Valid till", p.licenceExpiry.map { dFull($0) } ?? "")])
            if let exp = p.licenceExpiry, exp - now < 60 * DAY_MS {
                Txt((exp < now ? "Your licence has expired." : "Your licence expires soon.") + (s.country.code == "IN" ? " Renew it on Parivahan." : ""),
                    T.row.with(size: 13.5), c.red)
                    .padding(.leading, 4).padding(.top, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ProfCard(title: "Medical ID", help: { nav.help("medical") }, onEdit: { nav.openSheet("prof:medical") },
                     rows: [("Blood group", p.blood), ("Allergies & notes", p.medical),
                            ("Emergency contact", [p.iceName, p.icePhone].filter { !$0.isBlank }.joined(separator: " · "))],
                     noneFor: "Allergies & notes")

            SectionGap()
            HStack(spacing: 12) {
                Ic("lock", size: 17, tint: c.ink3)
                Txt("Stays on this phone.", T.row.with(size: 14.5, lineHeight: 23.2), c.ink2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 18).padding(.vertical, 16)
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(c.inkA(0.16), style: StrokeStyle(lineWidth: 1.5, dash: [4.5, 4.5])))
        }
    }
}

private struct ProfCard: View {
    let title: String
    var help: (() -> Void)? = nil
    let onEdit: () -> Void
    let rows: [(String, String)]
    var noneFor: String? = nil
    @Environment(\.w) private var c

    var body: some View {
        SectionGap()
        SectionHead(title, help: help) { LinkText("Edit", action: onEdit).accessibilityLabel("Edit \(title)") }
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                if i > 0 { Hairline() }
                let blank = r.1.isBlank
                HStack(spacing: 14) {
                    Txt(r.0, T.row, c.ink3, maxLines: 1)
                    Txt(blank ? (r.0 == noneFor ? "None" : "Add") : r.1,
                        T.row.with(size: 15, weight: blank ? 400 : 500, lineHeight: 22.5), blank ? c.ink4 : c.ink, maxLines: 1)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .padding(.vertical, 12)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 4)
        .card(20)
        .pressable(label: title, action: onEdit)
    }
}
