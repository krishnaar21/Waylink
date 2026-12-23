import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import WaylinkCore

let REPO_URL = "https://github.com/krishnaar21/Waylink"
/// Where Waylink for desktop lives (GitHub Pages, web/ in the repo).
let DESKTOP_URL = "krishnaar21.github.io/Waylink"
let SUPPORT_EMAIL = "support@krishnaar.work"

/// Settings and Profile sheets, or nil. Keys follow the web app.
@MainActor
func settingsSheet(_ key: String, _ x: SheetCtx) -> SheetSpec? {
    let arg = key.substringAfter(":", "")
    let s = x.s, m = x.m, nav = x.nav
    switch key.substringBefore(":") {
    case "vehicle":
        let isNew = arg == "new"
        if !isNew && !s.vehicles.contains(where: { $0.id == arg }) { return nil }
        return SheetSpec(isNew ? "Add a vehicle" : "Edit vehicle", "Garage") { VehicleBody(id: isNew ? nil : arg) }
    case "veh-del":
        guard let v = s.vehicles.first(where: { $0.id == arg }) else { return nil }
        return SheetSpec("Remove \(vehicleTitle(s, v))?", "Garage") {
            Confirm(text: "Its rides, fuel and service go too. Back up first.", yes: "Remove", no: "Keep it",
                    onYes: { m.deleteVehicle(v.id); nav.close() }, onNo: { nav.back() })
        }
    case "specs":
        let md = s.model
        return SheetSpec(modelName(s, md), md.series) { SpecsBody() }
    case "country": return SheetSpec("Country", "Region") { CountryBody() }
    case "pick-ridechart": return SheetSpec("Ride chart", "Appearance") { RideChartBody() }
    case "pick-tabbar": return SheetSpec("Tab bar", "Appearance") { TabBarBody() }
    case "backup": return SheetSpec("Backup & restore", "Data") { BackupBody() }
    case "computers": return SheetSpec("Linked computers", "Waylink for desktop") { ComputersBody() }
    case "link-computer":
        return SheetSpec("Link this computer?", "Linked computers") {
            Confirm(text: "It will show your bikes, rides, fuel and service. Only link a computer in front of you.", yes: "Link", no: "Cancel",
                    danger: false, onYes: { m.linkComputer(); nav.close() }, onNo: { nav.close() })
        }
    case "unlink-computer":
        return SheetSpec("Unlink this computer?", "Linked computers") {
            Confirm(text: "It stops showing your garage. Relink anytime.", yes: "Unlink", no: "Keep it",
                    onYes: { m.unlinkComputer(arg); nav.close() }, onNo: { nav.close() })
        }
    case "copy": return SheetSpec("Your backup", "Backup") { CopyBody() }
    case "paste": return SheetSpec("Restore from text", "Backup") { PasteBody() }
    case "ride-auto": return SheetSpec("Ride mode", "Riding") { RideAutoBody() }
    case "look-more": return SheetSpec("Sound, icons & fonts", "Look & sound") { LookMoreBody() }
    case "wipe":
        return SheetSpec("Erase & reset", "Backup") {
            Gap(8)
            Lead("This can’t be undone. Back up first.")
            Gap(20)
            ListCard(flat: true) {
                ListRow(s.sample ? "Erase sample data" : "Erase my data", desc: "Bikes, rides, fuel, service, alerts and profile. Settings stay.", icon: "trash", danger: true) { nav.open("erase") }
                Hairline(start: 66)
                ListRow("Reset the app", desc: "Everything, like a fresh install", icon: "refresh", danger: true) { nav.open("reset") }
            }
            Gap(12)
            Btn("Backup first", kind: .line, icon: "down", small: true, fill: true) { nav.open("backup") }
        }
    case "erase":
        return SheetSpec(s.sample ? "Erase sample data?" : "Erase everything?", "Backup") {
            Confirm(text: "Bikes, rides, fuel and service will be deleted. Back up first.", yes: "Erase", no: "Keep my data",
                    onYes: { nav.close(); m.eraseAll() }, onNo: { nav.close() })
        }
    case "reset":
        return SheetSpec("Reset Waylink?", "Backup") {
            Confirm(text: "Deletes everything and starts fresh. Back up first.",
                    yes: "Reset everything", no: "Cancel", onYes: { nav.close(); m.resetAll() }, onNo: { nav.close() })
        }
    case "faq": return SheetSpec("Questions and answers", "Help") { Faq() }
    case "report": return SheetSpec("Report a problem", "Help") { ReportBody() }
    case "about": return SheetSpec("Waylink v\(APP_VERSION)", nil) { AboutBody() }
    case "models":
        return SheetSpec("Bike models", "About") {
            Gap(20)
            ListCard(flat: true) {
                ForEach(Array(Catalog.MODELS.enumerated()), id: \.offset) { i, md in
                    if i > 0 { Hairline(start: 16) }
                    ListRow(modelName(s, md), desc: md.series, chevron: false)
                }
            }
        }
    case "support": return SheetSpec("Support Waylink", nil) { SupportBody(pick: Int(arg)) }
    case "paper": return SheetSpec("Paper themes", "For supporters") { PaperLockedBody() }
    case "thanks":
        guard let t = Support.tier(arg) else { return nil }
        return SheetSpec("Thank you, \(t.name)", nil) { ThanksBody(t: t) }
    case "avatar": return SheetSpec("Your picture", "Profile") { AvatarBody() }
    case "prof":
        switch arg {
        case "about": return SheetSpec("About you", "Profile") { ProfAbout() }
        case "licence": return SheetSpec("Driving licence", "Profile") { ProfLicence() }
        case "medical": return SheetSpec("Medical ID", "Profile") { ProfMedical() }
        default: return nil
        }
    default: return nil
    }
}

struct CheckDot: View {
    let on: Bool
    @Environment(\.w) private var c
    var body: some View {
        if on { Circle().fill(c.ink).frame(width: 20, height: 20).overlay(Ic("check", size: 12, tint: c.bg)) }
    }
}

struct Confirm: View {
    let text, yes, no: String
    var danger = true
    let onYes: () -> Void
    let onNo: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Gap(12)
            Lead(text)
            Gap(24)
            if danger { Btn(yes, kind: .danger, fill: true, action: onYes) } else { Btn(yes, fill: true, action: onYes) }
            Gap(8)
            Btn(no, kind: .line, fill: true, action: onNo)
        }
    }
}

private struct SpecsBody: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.w) private var c
    var body: some View {
        let md = m.s.model, f = m.fmt()
        let rows: [(String, String)] = [
            ("Fuel tank", "\(f.num(md.tank, 1)) L · \(f.num(md.reserve, 1)) L reserve"),
            ("Engine oil", md.oil),
            ("Coolant", md.coolant),
            ("Tyres", "\(md.tyres[0]) front · \(md.tyres[1]) rear"),
            ("Pressure, solo", "\(md.psi[0]) front · \(md.psi[2]) rear psi"),
            ("With pillion", "\(md.psi[1]) front · \(md.psi[3]) rear psi"),
            ("Chain", "\(md.chain), lube every 500 km"),
            ("Spark plug", md.plug),
        ]
        VStack(alignment: .leading, spacing: 0) {
            Gap(8)
            Lead(md.engine)
            Gap(20)
            // Web: .card with box-shadow none on raised paper, so only the hairline ring shows.
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                    if i > 0 { Hairline() }
                    HStack(alignment: .firstTextBaseline, spacing: 16) {
                        Txt(r.0, T.row.with(size: 15.5, lineHeight: 22.5), c.ink2)
                        Txt(r.1, T.row.with(size: 15.5, weight: 500, lineHeight: 22.5), c.ink)
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .padding(.vertical, 15)
                }
            }
            .padding(.horizontal, 18).padding(.vertical, 2)
            .background(c.raised, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(c.line, lineWidth: 1))
            Hint("Cold tyre pressures.")
        }
    }
}

/// Tab bar styles: key, name, line (Android TAB_BARS).
let TAB_BARS = [
    ("pill", "Pill", "A soft pill on the current tab"),
    ("float", "Floating", "Three tabs and a round button"),
    ("classic", "Classic", "Icons with names"),
]

private struct TabBarBody: View {
    @EnvironmentObject var m: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Gap(8)
            Lead("How the tabs look at the bottom of the screen.")
            Gap(20)
            TabBarPicker()
        }
    }
}

private struct CountryBody: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Gap(8)
            Lead("Sets currency, fuel price and emergency numbers.")
            Gap(20)
            ListCard(flat: true) {
                ForEach(Array(Catalog.COUNTRIES.enumerated()), id: \.offset) { i, co in
                    if i > 0 { Hairline(start: 16) }
                    ListRow(co.name, desc: "\(co.cur) \(co.curCode) · SOS \(co.sos)", chevron: false, onClick: { m.setCountry(co.code); nav.close() }) {
                        CheckDot(on: co.code == m.s.profile.country)
                    }
                }
            }
        }
    }
}

private struct RideChartBody: View {
    @EnvironmentObject var m: AppModel
    var body: some View {
        let ch = rideCharts(m.s.vehicle.trips), f = m.fmt()
        VStack(alignment: .leading, spacing: 0) {
            Gap(8)
            Lead("How the Rides chart looks." + (ch.demo ? " Shown with example rides until you have your own." : ""))
            Gap(20)
            // .rcopts: each chart drawn in full as its own choice, the picked one ringed in ink
            VStack(spacing: 10) {
                ForEach(0..<RIDE_CHARTS.count, id: \.self) { i in
                    RideChartOption(ch: ch, i: i, on: m.s.settings.rideChart == i, f: f) { m.setRideChart(i) }
                }
            }
        }
    }
}

private struct RideAutoBody: View {
    @EnvironmentObject var m: AppModel
    var body: some View {
        let st = m.s.settings
        VStack(alignment: .leading, spacing: 0) {
            Gap(8)
            Lead("What happens by itself when you ride.")
            Gap(20)
            ListCard(flat: true) {
                ListRow("Open ride mode by itself", desc: "Above 15 km/h", icon: "speed") { WSwitch(on: st.autoRide, label: "Open ride mode by itself") { m.toggleSetting("autoRide") } }
                Hairline(start: 66)
                ListRow("Record rides by themselves", desc: "When the bike links", icon: "route") { WSwitch(on: st.autoRecord, label: "Record rides by themselves") { m.toggleSetting("autoRecord") } }
                Hairline(start: 66)
                ListRow("Keep the screen on", desc: "While in ride mode", icon: "sparkles") { WSwitch(on: st.wakeLock, label: "Keep the screen on") { m.toggleSetting("wakeLock") } }
            }
        }
    }
}

/// Sound, icons, fonts and styles: a sheet's body, and the lower half of the Look & sound page (flat: false).
struct LookMoreBody: View {
    var flat = true
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    private func pick(_ k: String) { if flat { nav.open(k) } else { nav.openSheet(k) } }
    var body: some View {
        let st = m.s.settings
        let appIcon = AppIcon.STYLES.first { $0.0 == st.iconStyle }?.1 ?? "Classic"
        let look = Looks.ICONS.first { $0.0 == st.icons }?.1 ?? "Line"
        let title = Fonts.TITLE_NAMES[st.font] ?? "System"
        let bodyF = Fonts.BODIES.first { $0.0 == st.bodyFont }?.1 ?? "System"
        let chart: String = RIDE_CHARTS[st.rideChart.clamped(0, 2)]
        let prog: String = Looks.PROGRESS.first { $0.0 == st.progress }?.1 ?? "Fuel gauge"
        let bar: String = TAB_BARS.first { $0.0 == st.tabBar }?.1 ?? "Pill"
        // In the sheet the value is a second line; on the Look page it sits at the end (r35).
        let iconsD: String? = flat ? "\(appIcon) · \(look)" : nil, iconsE: String? = flat ? nil : look
        let fontD: String? = flat ? "\(title) · \(bodyF)" : nil, fontE: String? = flat ? nil : title
        let chartD: String? = flat ? chart : nil, chartE: String? = flat ? nil : chart
        let progD: String? = flat ? prog : nil, progE: String? = flat ? nil : prog
        let barD: String? = flat ? bar : nil, barE: String? = flat ? nil : bar
        VStack(alignment: .leading, spacing: 0) {
            Gap(flat ? 16 : 20)
            // On the Look page this card gets a header band like the Theme card above it (Krishna, 12-19).
            ListCard(flat: flat, rows: !flat, title: flat ? nil : "Sound & style") {
                ListRow("Sound effects", icon: "volume") {
                    WSwitch(on: st.sounds, label: "Sound effects") { m.toggleSetting("sounds") }
                }
                // Sound effects sits at the top of this card, not in a card of its own (Krishna, 2026-12-12).
                Hairline(start: 66)
                // A row with the current style; the sheet shows the styles drawn out (Krishna, 2026-12-12).
                ListRow("Tab bar", desc: barD, icon: "grid", end: barE) { pick("pick-tabbar") }
                Hairline(start: 66)
                ListRow("Icons", desc: iconsD, icon: "sparkles", end: iconsE) { pick("pick-brand") }
                Hairline(start: 66)
                ListRow("Fonts", desc: fontD, icon: "font", end: fontE) { pick("pick-font") }
                Hairline(start: 66)
                ListRow("Ride chart", desc: chartD, icon: "trips", end: chartE) { pick("pick-ridechart") }
                Hairline(start: 66)
                ListRow("Progress style", desc: progD, icon: "progress", end: progE) { pick("pick-progress") }
            }
        }
    }
}

private struct VehicleBody: View {
    let id: String?
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    @State private var loaded = false
    @State private var model = "ns200"
    @State private var nick = ""
    @State private var plate = ""
    @State private var odo = ""
    @State private var colour = ""
    @State private var picking = false
    // The photo as picked (kept for a later re-cut) and the sticker cut from it, which is what shows.
    @State private var src: String? = nil
    @State private var cut: String? = nil
    @State private var cutting = false
    @State private var display = true
    @State private var item: PhotosPickerItem? = nil

    var body: some View {
        let s = m.s
        let photo = cut ?? src
        let cx = Catalog.model(model).connect
        VStack(alignment: .leading, spacing: 0) {
            Gap(20)
            // The bike in the picture wears the picked colour as soon as a swatch is tapped.
            BikeArt(radius: 20, colour: colour, photo: photo).frame(maxWidth: .infinity).frame(height: 150)
            FormField("Model") { Select(modelName(s, Catalog.model(model)), label: "Model") { withAnimation(Motion.spring(400)) { picking.toggle() } } }
            if picking {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(Set(Catalog.MODELS.map(\.series))).sorted(by: { a, b in
                        (Catalog.MODELS.firstIndex { $0.series == a } ?? 0) < (Catalog.MODELS.firstIndex { $0.series == b } ?? 0)
                    }), id: \.self) { series in
                        Txt(series, T.eyebrow, c.ink3).padding(.leading, 16).padding(.top, 12).padding(.bottom, 2)
                        ForEach(Catalog.MODELS.filter { $0.series == series }, id: \.id) { md in
                            ListRow(modelName(s, md), chevron: false, onClick: {
                                if md.id != model { display = md.connect != nil }
                                model = md.id
                                withAnimation(Motion.spring(400)) { picking = false }
                            }) { CheckDot(on: md.id == model) }
                        }
                    }
                }
                .card(20, color: c.raised)
                .padding(.top, 8)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
            Two(left: { FormField("Nickname") { Input($nick, placeholder: "Daily", label: "Nickname", caps: .words, maxLength: 20) } },
                right: { FormField("Number plate") { Input($plate, placeholder: "KA 05 MX 2481", label: "Number plate", caps: .chars, maxLength: 13) } })
            .onChange(of: plate) { _, p in let u = p.uppercased(); if u != p { plate = u } }
            FormField("Odometer") { Input(filtered($odo, decimalOnly(9)), placeholder: "0", suffix: "km", label: "Odometer", kind: .decimal) }
            FormField("Colour · " + (Catalog.COLOURS.first { $0.hex == colour }?.name ?? "")) {
                // .swatch: 36 dots; the picked one gets an ink ring 4 out and a white check (.swatch .selmark)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Catalog.COLOURS, id: \.hex) { bc in
                            let on = bc.hex == colour
                            ZStack {
                                if on { Circle().strokeBorder(c.ink, lineWidth: 1.5).frame(width: 44, height: 44) }
                                Circle().fill(hexColour(bc.hex)).frame(width: 36, height: 36)
                                    .overlay(Circle().strokeBorder(.black.opacity(0.08), lineWidth: 1))
                                if on { Circle().fill(.white.opacity(0.95)).frame(width: 20, height: 20).overlay(Ic("check", size: 12, tint: Color(argb: 0xFF161514))) }
                            }
                            .frame(width: 46, height: 46)
                            .pressable(label: bc.name, scale: 0.9) { colour = bc.hex }
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
            // .field Photo: add or replace a picture of your own bike, or go back to the drawing
            FormField("Photo") {
                HStack(spacing: 8) {
                    PhotosPicker(selection: $item, matching: .images) {
                        HStack(spacing: 9) {
                            Ic("camera", size: 18, tint: c.ink)
                            Txt(photo != nil ? "Replace" : "Add photo", T.buttonSm, c.ink, maxLines: 1)
                        }
                        .padding(.horizontal, 14).frame(height: 40)
                        .background(c.inkA(c.dark ? 0.10 : 0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .accessibilityLabel(photo != nil ? "Replace photo" : "Add photo")
                    if photo != nil { Btn("Remove", kind: .ghost, small: true) { src = nil; cut = nil } }
                }
                // On the phone, once, at pick time: the bike is cut out with a thin white border, like a sticker.
                if cutting { Txt("Cutting out your bike…", T.rowSub.with(size: 12, lineHeight: 16), c.ink3).padding(.top, 8) }
            }
            // Older bikes have a plain display with no Bluetooth; then Waylink hides what it can't send to the bike.
            // The default follows what Bajaj says about this model; the rider can still change it.
            // Bluetooth display lives in Settings › Riding now (Krishna, 12-13); a new bike starts from what its model has.
            Gap(24)
            Btn(id == nil ? "Add to garage" : "Save", fill: true) {
                if let err = m.saveVehicle(id, model: model, nickname: nick, plate: plate, odo: parseNum(odo), colour: colour, photo: photo, display: display, photoSrc: src) { m.toast(err) } else { nav.close() }
            }
            if let id, s.vehicles.count > 1 {
                Gap(8)
                Btn("Remove from garage", kind: .danger, fill: true) { nav.open("veh-del:\(id)") }
            }
        }
        .onAppear(perform: load)
        .onChange(of: item) { _, it in
            guard let it else { return }
            cutting = true
            Task {
                let data = try? await it.loadTransferable(type: Data.self)
                item = nil
                guard let data, let img = UIImage(data: data) else { cutting = false; m.toast("Couldn’t open that picture"); return }
                m.importVehiclePhoto(img) { s0, k in if let s0 { src = s0; cut = k }; cutting = false }
            }
        }
    }

    private func displayNote(_ cx: Connect?) -> String {
        if !display { return "Calls, chats and turns stay on the phone." }
        guard let cx else { return "Keep on only if your bike has a Bluetooth display." }
        let parts = [cx.turns ? "Turns" : nil, cx.calls ? "calls" : nil, cx.sms ? "SMS alerts" : nil, cx.music ? "music" : nil].compactMap { $0 }
        let list = parts.joined(separator: ", ")
        return list.prefix(1).uppercased() + list.dropFirst() + " on the display."
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        let s = m.s
        let v = id.flatMap { x in s.vehicles.first { $0.id == x } }
        model = v?.model ?? "ns200"
        nick = v?.nickname ?? ""
        plate = v?.plate ?? ""
        if let o = v?.odo { odo = o.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(o)) : String(o) }
        colour = v?.colour ?? Catalog.COLOURS[s.vehicles.count % Catalog.COLOURS.count].hex
        src = v?.photoSrc ?? v?.photo
        cut = Photos.isSticker(v?.photo) ? v?.photo : nil
        display = v?.display ?? (Catalog.model(v?.model ?? "ns200").connect != nil)
        // A bike photo from before stickers gets cut out too, once, when its sheet opens.
        if let s0 = src, cut == nil {
            cutting = true
            m.makeVehicleSticker(s0, quiet: true) { k in if let k { cut = k }; cutting = false }
        }
    }
}

func hexColour(_ h: String) -> Color {
    var v: UInt64 = 0
    Scanner(string: h.replacingOccurrences(of: "#", with: "")).scanHexInt64(&v)
    return Color(argb: 0xFF00_0000 | UInt32(v & 0xFFFFFF))
}

private struct BackupBody: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @State private var importing = false
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Gap(8)
            Lead("Save a copy or move to a new phone. Restoring replaces what’s here.")
            Gap(20)
            ListCard(flat: true) {
                ListRow("Export backup", desc: "Save one .json file", icon: "down") {
                    if !Share.file(m.backupData(), name: "waylink-backup-\(LocalDay.today().iso).json") { m.toast("Couldn’t save the file.") }
                }
                Hairline(start: 66)
                ListRow("Restore a backup", desc: "From an exported file", icon: "up") { importing = true }
                Hairline(start: 66)
                ListRow("Copy as text", desc: "Paste it on your new phone", icon: "copy") { nav.open("copy") }
                Hairline(start: 66)
                ListRow("Restore from text", desc: "Paste a copied backup", icon: "doc") { nav.open("paste") }
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .plainText, .data]) { r in
            guard case .success(let url) = r else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            if size > 20 * 1024 * 1024 { m.toast("That file is too big to be a backup."); return }
            guard let data = try? Data(contentsOf: url) else { m.toast("Couldn’t open the file."); return }
            if m.restore(data) { nav.close() }
        }
    }
}

private struct CopyBody: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.w) private var c
    @State private var text = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Gap(8)
            Lead("Paste it into Waylink on your new phone. It holds your profile, so keep it private.")
            Gap(16)
            Txt(text.take(1200) + (text.count > 1200 ? "…" : ""), T.plate.with(size: 11, lineHeight: 16), c.ink2)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .frame(height: 180, alignment: .topLeading)
                .clipped()
                .padding(14)
                .background(c.raised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            Gap(12)
            Btn("Copy", icon: "copy", fill: true) { 
                // It holds personal data, so it leaves the clipboard by itself after 10 minutes.
                UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: text]], options: [.expirationDate: Date().addingTimeInterval(600)])
                m.toast("Backup copied. Paste it within 10 minutes.")
            }
        }
        .onAppear { if text.isEmpty { text = String(data: m.backupData(), encoding: .utf8) ?? "" } }
    }
}

private struct PasteBody: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @State private var text = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Gap(8)
            Lead("Paste a backup. It replaces this phone’s data.")
            FormField("Backup") { Input($text, placeholder: "{\"format\":\"waylink-vault\", …}", label: "Backup text", caps: .none, maxLength: 5_000_000, multiline: true) }
            Gap(16)
            Btn("Restore", fill: true) {
                if text.isBlank { m.toast("Paste a backup first.") } else if m.restore(Data(text.utf8)) { nav.close() }
            }
        }
    }
}

/// Waylink for desktop: scan the code on the computer, see what's linked, unlink.
private struct ComputersBody: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @State private var scanning = false
    var body: some View {
        let f = m.fmt()
        VStack(alignment: .leading, spacing: 0) {
            Gap(8)
            Lead("Open \(DESKTOP_URL) on your computer and scan its code. End-to-end encrypted.")
            Gap(20)
            if !m.computers.isEmpty {
                ListCard(flat: true) {
                    ForEach(Array(m.computers.enumerated()), id: \.element.linkId) { i, pc in
                        if i > 0 { Hairline(start: 66) }
                        let synced = pc.syncedAt > 0 ? "synced \(f.ago(pc.syncedAt))" : "waiting to sync"
                        ListRow("Computer \(i + 1)", desc: "Linked \(dShort(pc.linkedAt)) · \(synced)", icon: "grid", chevron: false) {
                            Btn("Unlink", kind: .ghost, small: true) { nav.open("unlink-computer:\(pc.linkId)") }
                        }
                    }
                }
                Gap(12)
            }
            Btn(m.linking ? "Linking…" : "Link a computer", icon: "camera", fill: true) { if !m.linking { scanning = true } }
        }
        .fullScreenCover(isPresented: $scanning) {
            QRScanSheet(title: "Scan the code on your computer", onCode: { if m.scanLink($0) { nav.open("link-computer") } }, onError: { m.toast($0) })
        }
    }
}

private let FAQ: [(String, String)] = [
    ("Which bikes work?", "Pulsar and Dominar with the Bluetooth digital cluster."),
    ("Do turn arrows reach the bike from iPhone?", "Yes, with Ride with Waylink. Not from Google or Apple Maps."),
    ("How is mileage worked out?", "Brim to brim: litres used ÷ km ridden."),
    ("Where does the petrol price come from?", "Built-in state rates. Tap the price in Fuel to change it."),
    ("Why does weather say offline?", "Add your city in Profile and check your internet."),
    ("Is my data shared?", "Never sold. Maps, routes and weather get only the place they need. The rest leaves only in a backup or sync you start. Ads may use your ad ID if you allow it."),
]

private struct Faq: View {
    @Environment(\.w) private var c
    @State private var open = -1
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Gap(20)
            ListCard(flat: true) {
                ForEach(Array(FAQ.enumerated()), id: \.offset) { i, qa in
                    if i > 0 { Hairline(start: 16) }
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            Txt(qa.0, T.body.with(size: 15.5, weight: 500), c.ink).frame(maxWidth: .infinity, alignment: .leading)
                            Ic("chev", size: 14, tint: c.ink3).rotationEffect(.degrees(open == i ? 90 : 0))
                        }
                        if open == i { Txt(qa.1, T.sheetLead.with(size: 15), c.ink2).padding(.top, 8).transition(.opacity) }
                    }
                    .padding(.horizontal, 16).padding(.vertical, 14)
                    .pressable(label: qa.0) { withAnimation(Motion.spring(350)) { open = open == i ? -1 : i } }
                }
            }
        }
    }
}

private struct ReportBody: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.w) private var c
    @Environment(\.openURL) private var openURL
    @State private var subj = ""
    @State private var text = ""

    private var info: String {
        let s = m.s, st = s.settings
        var sys = utsname(); uname(&sys)
        let machine = withUnsafePointer(to: &sys.machine) { $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) } }
        return [
            "App: Waylink for iPhone \(APP_VERSION)",
            "Bike: \(s.model.name)",
            "Link: \(connText(s, m.live))",
            "iOS: \(UIDevice.current.systemVersion)",
            "Device: \(machine)",
            "Theme: \(st.theme), \(st.accent)",
            "Support: " + (st.supporterPlus ? "Patron (priority)" : st.adFree ? "Backer" : st.supporter ? "Friend" : "None"),
        ].joined(separator: "\n")
    }
    private func full() -> String { text.trimmed.ifEmpty("(Describe what happened)") + "\n\n---\n" + info }
    private func enc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&=+?#"))) ?? "" }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Gap(8)
            Lead("What happened? App details are added for you.")
            FormField("Subject") { Input($subj, placeholder: "Turn arrows stop after a few minutes", label: "Subject", maxLength: 80) }
            FormField("What happened") { Input($text, placeholder: "Steps, what you expected, what you saw", label: "What happened", maxLength: 4000, multiline: true) }
            Gap(12)
            Txt("Added to your report", T.eyebrow, c.ink3)
            Gap(6)
            Txt(info, T.plate.with(size: 11.5, lineHeight: 17, tracking: 0), c.ink2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(c.raised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            Gap(16)
            Btn("Email support", icon: "mail", fill: true) {
                let subject = (m.s.settings.supporterPlus ? "[Priority] " : "") + "Waylink: " + subj.trimmed.ifEmpty("Problem report")
                if let u = URL(string: "mailto:\(SUPPORT_EMAIL)?subject=\(enc(subject))&body=\(enc(full()))") { openURL(u) { ok in if !ok { m.toast("No app can open that.") } } }
            }
            Gap(8)
            Btn("Open on GitHub", kind: .line, icon: "code", fill: true) {
                if let u = URL(string: "\(REPO_URL)/issues/new?title=\(enc(subj.trimmed.ifEmpty("Problem report")))&body=\(enc(full()))") { openURL(u) }
            }
            Gap(8)
            Btn("Copy report", kind: .ghost, fill: true) { UIPasteboard.general.string = subj.trimmed + "\n\n" + full(); m.toast("Report copied.") }
            Txt("GitHub reports are public.", T.rowSub, c.ink3).multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, 10)
            Txt("\(SUPPORT_EMAIL) · \(REPO_URL.removePrefix("https://"))", T.rowSub, c.ink3)
                .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, 10)
        }
    }
}

private struct AboutBody: View {
    @EnvironmentObject var nav: Shell
    @Environment(\.openURL) private var openURL
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Gap(20)
            ListCard(flat: true) {
                ListRow("Support Waylink", desc: "Chip in towards development", icon: "love") { nav.open("support") }
                Hairline(start: 66)
                ListRow("Bike models", desc: "\(Catalog.MODELS.count) models work with Waylink", icon: "bike") { nav.open("models") }
                Hairline(start: 66)
                ListRow("Bike protocol", desc: "PulsarNav on GitHub", icon: "bt") { openURL(URL(string: "https://github.com/nikhilmaity00/pulsarnav")!) }
                Hairline(start: 66)
                ListRow("Icons", desc: "Hugeicons", icon: "grid") { openURL(URL(string: "https://hugeicons.com")!) }
                Hairline(start: 66)
                ListRow("Weather", desc: "Open-Meteo, free and open data", icon: "wxPart", chevron: false)
                Hairline(start: 66)
                ListRow("Source code", desc: "MIT licence, on GitHub", icon: "code") { openURL(URL(string: REPO_URL)!) }
                Hairline(start: 66)
                ListRow("Privacy", desc: "Private and never sold. Ads are by Google.", icon: "lock", chevron: false)
            }
            Hint("Not affiliated with Bajaj Auto, OTC, Apple, Google or WhatsApp.")
        }
    }
}

private struct SupportBody: View {
    let pick: Int?
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    @State private var amt: Int? = nil
    var body: some View {
        SupportInner(billing: m.billing, amt: Binding(get: { amt ?? pick ?? Support.SUGGESTED }, set: { amt = $0 }))
    }
}

private struct SupportInner: View {
    @ObservedObject var billing: Billing
    @Binding var amt: Int
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c

    var body: some View {
        let tiers = Support.TIERS
        let tier = tiers[amt.clamped(0, tiers.count - 1)]
        let have = billing.owned.contains(tier.id)
        let total = billing.prices[tier.id] ?? "₹\(tier.price)"
        VStack(alignment: .leading, spacing: 0) {
            Gap(15)
            // The lead follows the picked plan, so it only ever describes one.
            Txt("\(tier.pitch) GST included, paid through the App Store.", T.sheetLead.with(size: 14, lineHeight: 21), c.ink2).noteInset()
                .id(tier.id).transition(.opacity)
            Gap(20)
            // Web .give: card paper with a hairline ring, the amount in the display face, a segmented amount picker.
            VStack(alignment: .leading, spacing: 0) {
                PlanArt(t: tier).frame(height: 132).id(tier.id).transition(.opacity)
                Gap(16)
                HStack(alignment: .lastTextBaseline, spacing: 6) {
                    Txt("₹\(tier.price)", T.big(34).with(lineHeight: 35.7), c.ink, maxLines: 1)
                    Txt(amt == Support.SUGGESTED ? "incl. GST · suggested" : "incl. GST", T.row, c.ink3, maxLines: 1)
                }
                Gap(3)
                Txt(tier.name, T.row.with(weight: 600), c.ink2, maxLines: 1)
                Gap(18)
                HStack(spacing: 6) {
                    ForEach(Array(tiers.enumerated()), id: \.offset) { i, t in
                        let on = amt == i
                        Txt(t.name, T.body.with(size: 14.5, weight: 600), on ? c.bg : c.ink2, maxLines: 1)
                            .frame(maxWidth: .infinity).frame(height: 38)
                            .background(on ? c.ink : .clear, in: Capsule())
                            .pressable(label: "\(t.name), ₹\(t.price)") { withAnimation(.easeInOut(duration: 0.25)) { amt = i } }
                            .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .padding(4)
                .background(c.inkA(0.05), in: Capsule())
                Gap(20)
                // What this tier includes, ticked.
                ForEach(tier.perks, id: \.self) { p in
                    HStack(spacing: 10) {
                        Ic("check", size: 15, tint: c.sageInk)
                        Txt(p, T.row, c.ink2, maxLines: 1)
                    }
                    .padding(.vertical, 3)
                }
                Gap(16)
                Btn(have ? "Given. Thank you!" : "Pay \(total) with the App Store", fill: true) { if !have { billing.buy(tier.id) } }
                    .opacity(have ? 0.5 : 1)
                    .disabled(have)
                // Restore sits in the card, under Pay (Krishna, 2026-12-13).
                LinkText("Restore an earlier purchase", color: c.ink2) { billing.restore(announce: true) }
                    .padding(.top, 14).frame(maxWidth: .infinity)
            }
            .padding(18)
            .card(20)
            Gap(24)
            Txt("Help us grow", T.eyebrow, c.ink3)
            Gap(8)
            ListCard {
                ListRow("Share Waylink", desc: "Send the link to a riding group", icon: "copy") {
                    _ = Share.present(["Waylink: turns, calls and bike care for your Pulsar. \(REPO_URL)"])
                }
                Hairline(start: 66)
                ListRow("Report a problem or idea", desc: "Every report makes it better", icon: "flag") { nav.open("report") }
            }
        }
        .onAppear { billing.start() }
    }
}

/// Shown when a Paper theme is tapped without the unlock: the Friend picture, a thank-you note, and a way to Support.
private struct PaperLockedBody: View {
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Gap(18)
            PlanArt(t: Support.TIERS[0]).frame(height: 160)
            Gap(20)
            Txt("Made for supporters", T.tileTitle.with(size: 22), c.ink)
            Gap(6)
            Lead("Paper themes are a thank-you for supporters.")
            Gap(22)
            Btn("Support Waylink", icon: "love", fill: true) { nav.open("support:0") }
            Gap(8)
            Btn("Not now", kind: .line, fill: true) { nav.close() }
        }
    }
}

/// After a purchase: the plan's picture, what it unlocked, and a way to try Paper straight away.
private struct ThanksBody: View {
    let t: Support.Tier
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Gap(18)
            PlanArt(t: t).frame(height: 160)
            Gap(20)
            Txt("You’re a \(t.name) now", T.tileTitle.with(size: 22), c.ink)
            Gap(6)
            Lead("Thank you for backing Waylink.")
            Gap(16)
            Txt("Unlocked", T.eyebrow, c.ink3)
            Gap(6)
            ForEach(t.perks, id: \.self) { p in
                HStack(spacing: 10) { Ic("check", size: 15, tint: c.sageInk); Txt(p, T.row, c.ink2, maxLines: 1) }.padding(.vertical, 3)
            }
            Gap(22)
            Btn("Try Paper now", icon: "palette", fill: true) { if m.s.settings.theme != "auto" { m.setTheme("sketch") }; nav.close() }
            Gap(8)
            Btn("Done", kind: .line, fill: true) { nav.close() }
        }
    }
}

/// A picture for each plan: three round frames in a row. A rider on the left, the plan's own icon in the middle, and
/// the Waylink mark on the right, in light grey so the coloured middle circle carries the plan. Backer adds a
/// "No ads" tag; Patron's icon is a crown.
struct PlanArt: View {
    let t: Support.Tier
    var framed = true
    @Environment(\.w) private var c
    var body: some View {
        let bg = t.id == "friend_120" ? c.tintRed : t.id == "backer_220" ? c.tintSage : c.tintAmber
        let (fill, onFill): (Color, Color) = t.id == "friend_120" ? (c.accent, c.onAccent) : t.id == "backer_220" ? (c.sageInk, c.bg) : (c.amber, c.bg)
        ZStack(alignment: .topTrailing) {
            (framed ? bg : .clear)
            HStack(spacing: -14) {
                frame(-6) { Image("avatar_a3").resizable().scaledToFit().frame(width: 48, height: 48).saturation(0).opacity(0.45) }
                ZStack {
                    Circle().fill(fill)
                    if t.id == "patron_520" { Crown().stroke(onFill, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round)).frame(width: 30, height: 26) }
                    else { Ic(t.icon, size: 32, tint: onFill) }
                }
                .frame(width: 74, height: 74)
                .overlay(Circle().strokeBorder(c.card, lineWidth: 3))
                .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
                .zIndex(1)
                frame(6) { Image("logo_mark").resizable().scaledToFit().frame(width: 30, height: 30).saturation(0).opacity(0.45) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            if t.adFree && !t.early {
                HStack(spacing: 5) { Ic("check", size: 13, tint: c.sageInk); Txt("No ads", T.chip, c.ink2, maxLines: 1) }
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(c.card, in: Capsule())
                    .overlay(Capsule().strokeBorder(c.line, lineWidth: 1))
                    .padding(10)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: framed ? 18 : 0, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(t.name) picture")
    }

    private func frame<V: View>(_ turn: Double, @ViewBuilder _ content: () -> V) -> some View {
        ZStack { Circle().fill(.white); content() }
            .frame(width: 60, height: 60)
            .overlay(Circle().strokeBorder(c.card, lineWidth: 3))
            .shadow(color: .black.opacity(0.15), radius: 4, y: 1)
            .rotationEffect(.degrees(turn))
    }
}

/// A hand-drawn line crown for the Patron plan.
private struct Crown: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let w = r.width, h = r.height
        p.move(to: CGPoint(x: r.minX + w * 0.08, y: r.minY + h * 0.82))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + h * 0.22))
        p.addLine(to: CGPoint(x: r.minX + w * 0.3, y: r.minY + h * 0.5))
        p.addLine(to: CGPoint(x: r.midX, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX + w * 0.7, y: r.minY + h * 0.5))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + h * 0.22))
        p.addLine(to: CGPoint(x: r.minX + w * 0.92, y: r.minY + h * 0.82))
        p.closeSubpath()
        p.move(to: CGPoint(x: r.minX + w * 0.1, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + w * 0.9, y: r.maxY))
        return p
    }
}

/// .av-grid: eleven riders and a Photo tile, four to a row. The picked one grows (1.12) with an accent ring,
/// the rest sit at .9 with their face at .8.
private struct AvatarBody: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    @State private var item: PhotosPickerItem? = nil
    var body: some View {
        let p = m.s.profile
        let cur = p.photo != nil ? "photo" : p.avatar
        let keys = (1...11).map { "a\($0)" } + ["photo"]
        VStack(alignment: .leading, spacing: 0) {
            Gap(8)
            Lead("Pick a rider, or add a photo.")
            Gap(20)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                ForEach(keys, id: \.self) { k in
                    let on = cur == k
                    Group {
                        if k == "photo" {
                            PhotosPicker(selection: $item, matching: .images) { tile(k, on: on, p: p) }
                                .accessibilityLabel("Use a photo")
                        } else {
                            tile(k, on: on, p: p).pressable(label: "Rider \(k.dropFirst())") { m.setAvatar(k); nav.close() }
                        }
                    }
                    .scaleEffect(on ? 1.12 : 0.9)
                    .zIndex(on ? 1 : 0)
                    .animation(Motion.spring(250), value: on)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
        .onChange(of: item) { _, it in
            guard let it else { return }
            Task {
                let data = try? await it.loadTransferable(type: Data.self)
                item = nil
                if let data, let img = UIImage(data: data) { m.setPhoto(img); nav.close() } else { m.toast("Couldn’t open that picture") }
            }
        }
    }

    private func tile(_ k: String, on: Bool, p: Profile) -> some View {
        ZStack {
            if k == "photo" {
                if let pic = Photos.load(p.photo) { Image(uiImage: pic).resizable().scaledToFill() }
                else {
                    c.raised
                    Circle().strokeBorder(c.inkA(0.45), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                    VStack(spacing: 3) {
                        Ic("camera", size: 24, tint: c.ink)
                        Txt("Photo", T.rowSub.with(size: 12.5, weight: 650, lineHeight: 15), c.ink)
                    }
                }
            } else {
                Color.white
                Image(avatarAsset(k)).resizable().scaledToFit().scaleEffect(on ? 0.95 : 0.8)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(Circle())
        .overlay { if on { Circle().strokeBorder(c.accent.opacity(0.65), lineWidth: 1.75) } }
    }
}

private struct ProfAbout: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @State private var loaded = false
    @State private var name = ""
    @State private var phone = ""
    @State private var email = ""
    @State private var city = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            FormField("Full name") { Input($name, placeholder: "Arjun Rao", label: "Full name", caps: .words, maxLength: 30) }
            FormField("Phone") { Input(filtered($phone, phoneOnly(20)), placeholder: "\(m.s.country.dial) 98450 12345", label: "Phone", kind: .phone, maxLength: 20) }
            FormField("Email") { Input($email, placeholder: "you@example.in", label: "Email", kind: .email, caps: .none, maxLength: 60) }
            FormField("City") { Input($city, placeholder: "Bengaluru", label: "City", caps: .words, maxLength: 24) }
            Hint("Your city sets the weather on Today and the petrol rate in Fuel.")
            Gap(24)
            Btn("Done", fill: true) {
                let e = email.trimmed
                if !e.isEmpty && !e.fullMatch("[^@\\s]+@[^@\\s]+\\.[^@\\s]+") { m.toast("That email doesn’t look right.") }
                else { m.saveProfileAbout(name: name, phone: phone, email: e, city: city); nav.close() }
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            let p = m.s.profile
            name = p.name; phone = p.phone; email = p.email; city = p.city
        }
    }
}

/// Digits, spaces, + and - only, at most [n] characters.
func phoneOnly(_ n: Int) -> (String) -> String { { s in String(s.filter { $0.isNumber || "+ -".contains($0) }.prefix(n)) } }

private struct ProfLicence: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    @State private var loaded = false
    @State private var no = ""
    @State private var exp: Int? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            FormField("Licence number") { Input($no, placeholder: "KA05 20190012345", label: "Licence number", caps: .chars, maxLength: 20) }
                .onChange(of: no) { _, v in let u = v.uppercased(); if u != v { no = u } }
            FormField("Valid till") {
                if let e = exp {
                    DateField(e, label: "Valid till") { exp = $0 }
                    LinkText("Remove the date", color: c.ink3) { exp = nil }.padding(.top, 2)
                } else {
                    Btn("Add the date", kind: .line, icon: "plus", fill: true) { exp = nowMs() + 365 * DAY_MS }
                }
            }
            Hint("Waylink reminds you in Alerts two months before it runs out.")
            Gap(24)
            Btn("Done", fill: true) { m.saveLicence(no, expiry: exp); nav.close() }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            no = m.s.profile.licenceNo; exp = m.s.profile.licenceExpiry
        }
    }
}

private struct ProfMedical: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @State private var loaded = false
    @State private var blood = ""
    @State private var medical = ""
    @State private var iceName = ""
    @State private var icePhone = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            FormField("Blood group") {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) { ForEach(Catalog.BLOOD_GROUPS, id: \.self) { b in Chip(b.ifEmpty("Not set"), on: blood == b) { blood = b } } }
                }
            }
            FormField("Allergies and notes") { Input($medical, placeholder: "Allergic to penicillin", label: "Allergies and notes", maxLength: 240, multiline: true) }
            Two(left: { FormField("Emergency contact") { Input($iceName, placeholder: "Amma", label: "Emergency contact", caps: .words, maxLength: 30) } },
                right: { FormField("Their phone") { Input(filtered($icePhone, phoneOnly(20)), placeholder: "98860 55443", label: "Their phone", kind: .phone, maxLength: 20) } })
            Hint("Shown on the SOS screen, so whoever helps you can see it.")
            Gap(24)
            Btn("Done", fill: true) { m.saveMedical(blood: blood, medical: medical, iceName: iceName, icePhone: icePhone); nav.close() }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            let p = m.s.profile
            blood = p.blood; medical = p.medical; iceName = p.iceName; icePhone = p.icePhone
        }
    }
}

/// The tab bar sheet: one short list, each style as a small drawn thumbnail with its name, line and a check.
struct TabBarPicker: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.w) private var c
    var body: some View {
        let raw = m.s.settings.tabBar
        let cur = raw == "float" || raw == "classic" ? raw : "pill"
        // Three tiny phones side by side, each with its tab bar drawn at the bottom (Krishna's pick C, 2026-12-12).
        HStack(alignment: .top, spacing: 10) {
            ForEach(["pill", "float", "classic"], id: \.self) { k in
                let name = k == "float" ? "Floating" : k == "classic" ? "Classic" : "Pill"
                let on = k == cur
                VStack(spacing: 8) {
                    ZStack(alignment: .bottom) {
                        RoundedRectangle(cornerRadius: 13 * CORNER, style: .continuous).fill(c.bg)
                        // A hint of a page: a title, a card and a line.
                        VStack(alignment: .leading, spacing: 7) {
                            Capsule().fill(c.inkA(0.08)).frame(height: 8).frame(maxWidth: .infinity, alignment: .leading).scaleEffect(x: 0.6, anchor: .leading)
                            RoundedRectangle(cornerRadius: 7, style: .continuous).fill(c.inkA(0.08)).frame(height: 30)
                            Capsule().fill(c.inkA(0.08)).frame(height: 6).scaleEffect(x: 0.8, anchor: .leading)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 8).padding(.top, 10)
                        BarSketch(kind: k).padding(.horizontal, 8).padding(.bottom, 10)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 13 * CORNER, style: .continuous))
                    .padding(5)
                    .background(c.card, in: RoundedRectangle(cornerRadius: 18 * CORNER, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18 * CORNER, style: .continuous).strokeBorder(on ? c.ink : c.line, lineWidth: on ? 2 : 1.5))
                    .aspectRatio(0.72, contentMode: .fit)
                    Txt(name, T.rowSub.with(weight: on ? 700 : 500), on ? c.ink : c.ink3, maxLines: 1)
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
                .pressable(label: "\(name) tab bar", scale: 0.96) { m.setTabBar(k) }
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.bottom, 6)
    }
}

/// A tab bar in miniature: what each style looks like with the three tabs (the bar ones add Settings).
private struct BarSketch: View {
    let kind: String
    @Environment(\.w) private var c
    private let four = ["today", "route", "bike", "settings"]
    var body: some View {
        let solid = c.dark ? c.inkA(0.16) : c.ink
        let onSolid = c.dark ? c.ink : c.bg
        switch kind {
        case "float":
            HStack(spacing: 0) {
                HStack(spacing: 0) {
                    ForEach(Array(["today", "route", "bike"].enumerated()), id: \.offset) { i, ic in
                        Ic(ic, size: 9, tint: i == 0 ? onSolid : c.ink3)
                            .frame(width: 18).frame(maxHeight: .infinity)
                            .background(Capsule().fill(i == 0 ? solid : .clear))
                    }
                }
                .padding(2).frame(height: 20)
                .background(c.card, in: Capsule()).overlay(Capsule().strokeBorder(c.line, lineWidth: 1))
                Spacer(minLength: 0)
                Ic("plus", size: 9, tint: onSolid).frame(width: 18, height: 18).background(solid, in: Circle())
            }
        case "classic":
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(Array(four.enumerated()), id: \.offset) { i, ic in
                    VStack(spacing: 0) {
                        Capsule().fill(i == 0 ? c.ink : .clear).frame(width: 8, height: 2)
                        Ic(ic, size: 10, tint: i == 0 ? c.ink : c.ink3).padding(.top, 3)
                        Capsule().fill(i == 0 ? c.ink2 : c.inkA(0.18)).frame(width: 11, height: 2).padding(.top, 2)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        default:
            HStack(spacing: 0) {
                ForEach(Array(four.enumerated()), id: \.offset) { i, ic in
                    Ic(ic, size: 10, tint: i == 0 ? c.ink : c.ink3)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Capsule().fill(i == 0 ? c.inkA(0.08) : .clear).padding(.horizontal, 1))
                }
            }
            .frame(height: 18)
        }
    }
}
