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
            // r35 Profile: header with Edit, a card with you and one sentence, then grouped rows with grey icons.
            PageHead("Your profile", sub: "About you", onBack: { nav.goPage(nil) }) {
                LinkText("Edit") { nav.openSheet("prof:about") }
            }
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 14) {
                    Avatar(key: p.avatar, size: 56, photo: p.photo)
                        .pressable(label: "Change picture") { nav.openSheet("avatar") }
                    VStack(alignment: .leading, spacing: 2) {
                        Txt(shortName(p.name).ifEmpty("Add your name"), T.rowTitle.with(size: 18, lineHeight: 24), c.ink, maxLines: 1)
                        Txt([p.city, "Rider since \(dMonthYear(p.since > 0 ? p.since : now))"].filter { !$0.isBlank }.joined(separator: " · "), T.rowSub, c.ink3, maxLines: 1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                Hairline().padding(.vertical, 14)
                sentence([("\(f.num(totalKm)) km", true), (" in ", false), (rides == 1 ? "1 ride" : "\(f.num(rides)) rides", true), (" on ", false),
                          (s.vehicles.count == 1 ? "1 bike" : "\(s.vehicles.count) bikes", true), (".", false)], ink: c.ink, grey: c.ink3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(16)
            .card(20)
            Gap(16)
            ProfRows(title: "About you", rows: [
                ("user", "Name", p.name, "prof:about"), ("phone", "Phone", maskPhone(p.phone), "prof:about"),
                ("mail", "Email", p.email, "prof:about"), ("home", "City", p.city, "prof:about"),
            ])
            Gap(16)
            ProfRows(title: "Medical ID", help: { nav.help("medical") }, rows: [
                ("drop", "Blood group", p.blood, "prof:medical"), ("heart", "Allergies & notes", p.medical.isBlank ? "None" : p.medical, "prof:medical"),
                ("phone", "Emergency contact", p.iceName.ifBlank(p.icePhone), "prof:medical"),
            ])
            Gap(16)
            VStack(alignment: .leading, spacing: 0) {
                CardTitle("Driving licence")
                HStack(spacing: 12) {
                    IconTile("doc", size: Tile.size, radius: Tile.radius, iconSize: Tile.icon, bg: c.inkA(0.06), tint: c.ink2)
                    VStack(alignment: .leading, spacing: 1) {
                        Txt(p.licenceNo.ifBlank("Add your licence"), T.rowTitle, p.licenceNo.isBlank ? c.ink3 : c.ink, maxLines: 1)
                        if let exp = p.licenceExpiry {
                            Txt((exp < now ? "Expired " : "Valid till ") + dFull(exp), T.rowSub, exp - now < 60 * DAY_MS ? c.red : c.ink3, maxLines: 1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Ic("chev", size: 15, tint: c.ink4)
                }
                .contentShape(Rectangle())
                .pressable(label: "Driving licence", scale: 0.99) { nav.openSheet("prof:licence") }
            }
            .padding(16)
            .card(20)
        }
    }

    private func maskPhone(_ n: String) -> String {
        let d = n.filter { !$0.isWhitespace }
        guard d.count > 6 else { return n }
        return String(d.prefix(5)) + "•• ••••" + String(d.suffix(2))
    }
}

/// A titled card of profile rows: grey icon, label, the value on the right, and a chevron (r35).
private struct ProfRows: View {
    let title: String
    var help: (() -> Void)? = nil
    let rows: [(String, String, String, String)]
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CardTitle(title) { if let help { Ic("info", size: 15, tint: c.ink3).pressable(label: "About \(title)", action: help) } }
            ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                if i > 0 { Hairline() }
                HStack(spacing: 12) {
                    IconTile(r.0, size: Tile.size, radius: Tile.radius, iconSize: Tile.icon, bg: c.inkA(0.06), tint: c.ink2)
                    Txt(r.1, T.rowTitle, c.ink, maxLines: 1)
                    Spacer(minLength: 8)
                    Txt(r.2.isBlank ? "Add" : r.2, T.rowSub.with(size: 14), r.2.isBlank ? c.ink4 : c.ink3, maxLines: 1)
                    Ic("chev", size: 15, tint: c.ink4)
                }
                .padding(.vertical, 9)
                .contentShape(Rectangle())
                .pressable(label: "\(r.1), \(r.2.isBlank ? "add" : r.2)", scale: 0.99) { nav.openSheet(r.3) }
            }
        }
        .padding(16)
        .card(20)
    }
}

