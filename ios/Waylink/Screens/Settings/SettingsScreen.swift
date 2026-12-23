import SwiftUI
import UIKit
import WaylinkCore

let RIDE_CHARTS = ["Calendar", "Km per week", "Km by weekday"]
let APP_VERSION = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.0"

/// Bluetooth state in a word, as on the vehicle card.
func connText(_ s: AppState, _ live: Live) -> String {
    switch live.link {
    case .connected: return live.simulated ? "Simulated" : "Connected"
    case .connecting: return "Connecting"
    case .scanning, .reconnecting: return "Searching"
    default: return s.vehicle.bike.id != nil ? "Not connected" : "Not paired"
    }
}

/// The Settings tab, a port of settings() in web-v0/js/views.js.
/// The bike card with its spec sheet, odometer and Bluetooth rows. It lives on the Bike tab (Krishna, 2026-12-12).
struct GarageCard: View {
    let head: String
    init(head: String = "Garage") { self.head = head }
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c

    var body: some View {
        let s = m.s, live = m.live, f = m.fmt(), v = s.vehicle
        let conn = connText(s, live)
        VStack(alignment: .leading, spacing: 0) {
            SectionHead(head) { if s.vehicles.count > 1 { LinkText("Switch") { nav.openSheet("garage") } } }
            VStack(spacing: 0) {
                ZStack(alignment: .topTrailing) {
                    HStack(spacing: 12) {
                        // .art.card-art 96 × 96, radius 16; .vc-name 20/23 semibold; .vc-line 14 ink-2; eyebrow 13.5 ink-3
                        BikeArt(radius: 16, colour: v.colour, photo: v.photo).frame(width: 96, height: 96)
                        VStack(alignment: .leading, spacing: 0) {
                            Txt(vehicleTitle(s), T.cardTitle.with(size: 20, lineHeight: 23), c.ink, maxLines: 2)
                            Gap(3)
                            Txt((v.nickname.isBlank ? "" : modelName(s, s.model) + " · ") + v.plate.ifBlank("No plate"), T.row, c.ink2, maxLines: 1)
                            Gap(8)
                            Txt("\(f.short(v.odo)) km · \(conn)", T.eyebrow, c.ink3, maxLines: 1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.leading, 12).padding(.trailing, 58).padding(.vertical, 12)
                    .pressable(label: "Switch vehicle") { nav.openSheet("garage") }
                    // .vcard .edit: 36, flat ink 6 %, 42 down and 14 in from the corner
                    CircleBtn("edit", "Edit vehicle", size: 36, flat: true, iconSize: 15) { nav.openSheet("vehicle:\(v.id)") }
                        .padding(.top, 42).padding(.trailing, 14)
                }
                Hairline()
                ListRow("Spec sheet", desc: "Oil, tyres, chain, plugs", icon: "spec") { nav.openSheet("specs") }
                Hairline(start: 66)
                ListRow("Odometer", desc: "Correct it if it drifts", icon: "gauge", end: "\(f.num(v.odo.rounded(.down))) km") { nav.openSheet("odo") }
                Hairline(start: 66)
                ListRow("Bluetooth", desc: "Pair and check the link", icon: "bt", end: conn) { nav.openSheet("pair") }
            }
            .card(20)
        }
    }
}

struct SettingsScreen: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    @State private var taps = 0
    @State private var tick = 0
    @Environment(\.scenePhase) private var phase

    private func unlockDev() {
        let on = !m.s.settings.devUnlocked
        m.toggleSetting("devUnlocked")
        m.toast(on ? "Developer tools are on, at the end of Settings." : "Developer tools are hidden.")
    }

    /// Hide: also leaves a running preview (demo data), which kept the card on screen (Krishna, 12-13).
    private func hideDev() {
        if m.live.scenario != nil { m.setScenario(nil) }
        if m.s.settings.devUnlocked { m.toggleSetting("devUnlocked") }
        m.toast("Developer tools are hidden.")
    }

    var body: some View {
        let s = m.s, live = m.live, f = m.fmt(), v = s.vehicle, st = s.settings
        let conn = connText(s, live)
        let _ = tick
        let need = Perms.needed(s, m)
        Page(bottom: TABBAR_H) {
            PageHead("Settings", sub: "Profile, look and alerts")
            if let sc = live.scenario { PreviewBar(kind: sc) { m.setScenario(nil) }; Gap(12) }
            ProfileCard { nav.goPage("profile") }

            // Settings A (Krishna, 2026-12-12): like iPhone Settings. Three everyday switches up top, then the groups with
            // coloured icon tiles and their state on the right, then Support and Help together.
            let wine = c.dark ? Color(argb: 0xFFE4A1A8) : Color(argb: 0xFF7A2E3A)
            let blue = c.dark ? Color(argb: 0xFF9DB6DC) : Color(argb: 0xFF3B5B8C)
            Gap(14)
            VStack(spacing: 0) {
                ListCard {
                    ListRow("Ride mode by itself", icon: "speed", tone: wine) { WSwitch(on: st.autoRide, label: "Ride mode by itself") { m.toggleSetting("autoRide") } }
                    Hairline(start: 66)
                    // Turning it on goes through its sheet, which explains what it does.
                    ListRow("Crash detection", icon: "siren", tone: c.red) { WSwitch(on: st.crashDetect, label: "Crash detection") { if st.crashDetect { m.toggleSetting("crashDetect") } else { nav.openSheet("crash") } } }
                    Hairline(start: 66)
                    ListRow("Sound effects", icon: "volume", tone: blue) { WSwitch(on: st.sounds, label: "Sound effects") { m.toggleSetting("sounds") } }
                }
                Gap(14)
                ListCard {
                    ListRow("Riding", icon: "speed", end: ridingOn(st) == 0 ? "Off" : "\(ridingOn(st)) on", tone: wine) { nav.goPage("set:riding") }
                    Hairline(start: 66)
                    ListRow("Phone & alerts", icon: "phone", end: need == 0 ? "All set" : "\(need) needed", tone: c.sage) { nav.goPage("set:phone") }
                    Hairline(start: 66)
                    ListRow("Look", icon: "palette", end: lookSummary(st), tone: c.amber) { nav.goPage("set:look") }
                    Hairline(start: 66)
                    ListRow("Data & region", icon: "globe", end: s.country.name, tone: blue) { nav.goPage("set:data") }
                }
                Gap(14)
                ListCard {
                    ListRow("Support Waylink", icon: "love", tone: c.red) { nav.openSheet("support") }
                    Hairline(start: 66)
                    ListRow("Help & about", icon: "info", tone: c.sage) { nav.goPage("set:help") }
                    Hairline(start: 66)
                    // Troubleshooting (Krishna, 12-21): asks before it starts, stops by itself after 20 minutes.
                    RecordLogRow()
                }
            }
            .environment(\.bigRowIcons, false)

            if st.devUnlocked || live.scenario != nil { DevCard(unlock: hideDev) }

            // footer.about: 36 + 15vh down, the Loop wordmark, version in the body face, legal line
            Gap(36 + UIScreen.main.bounds.height * 0.15)
            VStack(spacing: 0) {
                LoopWordmark(fontSize: 24)
                Gap(4)
                // Like a build number: seven taps show the Developer section (and seven more hide it).
                Txt("Version \(APP_VERSION) · MIT licence", T.rowSub.with(size: 13.5, lineHeight: 20), c.ink3)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .pressable(label: "Version \(APP_VERSION)", scale: 1) { taps += 1; if taps >= 7 { taps = 0; unlockDev() } }
                Gap(8)
                Txt("Not affiliated with Bajaj Auto, OTC, Apple, Google or WhatsApp.", T.rowSub.with(size: 12.5, lineHeight: 18.75), c.ink4)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 250)
            }
            .frame(maxWidth: .infinity)
        }
        .environment(\.bigRowIcons, true)
        .onAppear { Perms.refresh { tick += 1 } }
        .onChange(of: phase) { _, p in if p == .active { Perms.refresh { tick += 1 } } }
    }
}

/// How many riding helpers are on: ride mode (any of its three), speed alert, crash detection, low fuel nudge.
func ridingOn(_ st: Settings) -> Int {
    [st.autoRide || st.autoRecord || st.wakeLock, st.speedAlert > 0, st.crashDetect, st.fuelNudge].filter { $0 }.count
}

/// "Paper · Blue", or "Auto · Blue" when the theme follows the phone.
func lookSummary(_ st: Settings) -> String {
    let theme = THEMES.first { $0[0] == st.theme }?[1] ?? "Auto"
    return "\(theme) · \(Accent(rawValue: st.accent)?.label ?? "Rust")"
}

private struct DevCard: View {
    let unlock: () -> Void
    /// Fake ride on En route, for testing the riding view without moving (Krishna, 12-21: a developer tool).
    @AppStorage("devFakeRide") private var fakeRide = false
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    var body: some View {
        let s = m.s, live = m.live, st = s.settings
        let simOn = live.simulated && live.link == .connected
        VStack(alignment: .leading, spacing: 0) {
            SectionGap()
            SectionHead("Developer", help: { nav.help("developer") }) { LinkText("Hide", action: unlock) }
            ListCard {
                // One item for the three full-screen previews.
                ListRow("Show a screen", desc: "First launch, the logo, or loading", icon: "sparkles", chevron: false)
                ChipRow {
                    Chip("Onboarding") { m.showOnboarding(true) }
                    Chip("Splash") { m.showSplash() }
                    Chip("Loading") { m.showLoading() }
                }
                Hairline(start: 66)
                // The thank-you sheet as each plan sees it after paying.
                ListRow("Thank-you sheet", desc: "What each plan sees after paying", icon: "love", chevron: false)
                ChipRow { ForEach(Support.TIERS) { t in Chip(t.name) { nav.openSheet("thanks:\(t.id)") } } }
                Hairline(start: 66)
                ListRow("Friend", desc: "Unlocks Paper, as if you’d paid", icon: "palette") { WSwitch(on: st.supporter, label: "Friend") { m.toggleSetting("supporter") } }
                Hairline(start: 66)
                ListRow("Patron", desc: "As if you’d given ₹520", icon: "sparkles") { WSwitch(on: st.supporterPlus, label: "Patron") { m.toggleSetting("supporterPlus") } }
                Hairline(start: 66)
                // One item for the ads: where they show, and the paid "no ads" state that hides them.
                ListRow("Ads", desc: AdMobHost.status, icon: "image", chevron: false)
                ChipRow {
                    Chip("At the top", on: !st.hideAds) { m.toggleSetting("hideAds") }
                    Chip("Under Rides", on: st.adRides) { m.toggleSetting("adRides") }
                    Chip("In lists", on: st.adLists) { m.toggleSetting("adLists") }
                    Chip("No ads", on: st.adFree) { m.toggleSetting("adFree") }
                }
                Hairline(start: 66)
                ListRow("Simulated bike", desc: "Try it all without a bike", icon: "bolt") { WSwitch(on: simOn, label: "Simulated bike") { if simOn { m.simOff() } else { m.simOn() } } }
                Hairline(start: 66)
                ListRow("Fake ride", desc: "Play a route without moving", icon: "play") { WSwitch(on: fakeRide, label: "Fake ride") { fakeRide.toggle() } }
                Hairline(start: 66)
                ListRow("Show Bluetooth messages", desc: "Raw bytes on the Route tab", icon: "btMsgs") { WSwitch(on: st.devFrames, label: "Show Bluetooth messages") { m.toggleSetting("devFrames") } }
                Hairline(start: 66)
                ListRow("Pair from all devices", desc: "If your bike isn’t listed", icon: "bt") { nav.openSheet("pick-all") }
                Hairline(start: 66)
                ListRow("Connection log", desc: "Each step of the Bluetooth link", icon: "list", end: "\(live.linkLog.count)") { nav.openSheet("log") }
                Hairline(start: 66)
                ListRow("Protocol", desc: "Service, frames and timings", icon: "protocol") { nav.openSheet("protocol") }
            }
            // Preview states: a made-up garage; the real one is put aside and comes back on Exit.
            Gap(20)
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Txt("Preview states", T.msT, c.ink).frame(maxWidth: .infinity, alignment: .leading)
                    Txt("Your data is safe", T.eyebrow, c.ink3)
                }
                Gap(12)
                SegPills(items: [("real", "My data"), ("demo", "Demo"), ("empty", "Empty"), ("edge", "Edge")], on: live.scenario ?? "real") { k in m.setScenario(k == "real" ? nil : k) }
                Hint("Preview only. Nothing is saved.")
            }
            .padding(18)
            .card(20)
        }
    }
}

/// A row of chips under a list row, scrolling sideways, set in to line up with the row's text.
private struct ChipRow<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) { content() }.padding(.leading, 66).padding(.trailing, 16)
        }
        .padding(.bottom, 14)
    }
}

/// .seg pills: the chosen one filled with ink, the rest outlined on raised paper.
struct SegPills: View {
    let items: [(String, String)]
    let on: String
    let onPick: (String) -> Void
    @Environment(\.w) private var c
    var body: some View {
        HStack(spacing: 8) {
            ForEach(items, id: \.0) { k, l in
                let sel = k == on
                Txt(l, T.row.with(size: 13.5, weight: sel ? 500 : 400), sel ? c.bg : c.ink2, maxLines: 1)
                    .frame(maxWidth: .infinity).frame(height: 38)
                    .background(sel ? c.ink : c.raised, in: Capsule())
                    .overlay { if !sel { Capsule().strokeBorder(c.line, lineWidth: 1) } }
                    .pressable(label: l) { onPick(k) }
                    .accessibilityAddTraits(sel ? .isSelected : [])
            }
        }
    }
}

/// The profile card (.profile-card): avatar, name, and the emergency info folded underneath (.pc-more).
private struct ProfileCard: View {
    let onOpen: () -> Void
    @EnvironmentObject var m: AppModel
    @Environment(\.w) private var c
    @State private var open = false
    var body: some View {
        let p = m.s.profile
        var rows: [(String, String, String)] = []
        if !p.blood.isBlank { rows.append(("drop", "Blood", p.blood)) }
        if !p.iceName.isBlank { rows.append(("phone", "Emergency contact", p.iceName)) }
        if !p.medical.isBlank { rows.append(("hospital", "Medical notes", p.medical)) }
        return VStack(spacing: 0) {
            HStack(spacing: 12) {
                Avatar(key: p.avatar, photo: p.photo)
                VStack(alignment: .leading, spacing: 0) {
                    Txt(shortName(p.name).ifEmpty("Add your name"), T.cardTitle.with(lineHeight: 24.15), c.ink, maxLines: 1)
                    Txt(rows.isEmpty ? "Licence, blood group, SOS contact" : "Rider profile", T.row, c.ink3, maxLines: 1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Ic("chev", size: 16, tint: c.ink3)
            }
            .padding(16)
            .pressable(label: "Your profile", action: onOpen)
            if !rows.isEmpty {
                let sum = [p.blood.isBlank ? nil : "Blood \(p.blood)", p.iceName.isBlank ? nil : "ICE", p.medical.isBlank ? nil : "Medical"].compactMap { $0 }.joined(separator: " · ")
                Hairline()
                HStack(spacing: 10) {
                    Ic("shield", size: 17, tint: c.ink3)
                    Txt("Emergency info", T.row.with(size: 14.5, weight: 600, lineHeight: 21.75), c.ink)
                    Txt(sum, T.rowSub, c.ink3, maxLines: 1).frame(maxWidth: .infinity, alignment: .leading)
                    // summary chevron points down, and up when open
                    Ic("chev", size: 17, tint: c.ink3).rotationEffect(.degrees(open ? -90 : 90))
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
                .rowPress(label: "Emergency info") { withAnimation(.easeInOut(duration: 0.2)) { open.toggle() } }
                if open {
                    // A tray at the card's foot (Krishna, 12-13: the soft cells looked bad): one row each, grey tile,
                    // small label over the value, dashed lines between; the contact calls on tap.
                    VStack(spacing: 0) {
                        ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                            if i > 0 { Hairline().padding(.horizontal, 16) }
                            PcRow(row: r, call: r.1 == "Emergency contact" && !p.icePhone.isBlank ? { NavApps.dial(p.icePhone) } : nil)
                        }
                    }
                    .padding(.vertical, 4)
                    .frame(maxWidth: .infinity)
                    .trayBg()
                    .transition(.opacity)
                }
            }
        }
        .card(20)
    }
}

private struct PcRow: View {
    let row: (String, String, String)
    var call: (() -> Void)? = nil
    @Environment(\.w) private var c
    var body: some View {
        HStack(spacing: 12) {
            IconTile(row.0, size: Tile.size, radius: Tile.radius, iconSize: Tile.icon, bg: c.inkA(0.06), tint: c.ink2)
            VStack(alignment: .leading, spacing: 1) {
                Txt(row.1, T.rowSub, c.ink3, maxLines: 1)
                Txt(row.2, T.rowTitle, c.ink, maxLines: row.1 == "Medical notes" ? 3 : 1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if call != nil { Ic("phone", size: 17, tint: c.ink2).frame(width: 36, height: 36).background(c.inkA(0.06), in: Circle()) }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .contentShape(Rectangle())
        .if(call != nil) { $0.pressable(label: "Call \(row.2)", scale: 0.99) { call?() } }
    }
}

private func hexColor(_ h: String) -> Color {
    var v: UInt64 = 0
    Scanner(string: h.replacingOccurrences(of: "#", with: "")).scanHexInt64(&v)
    return Color(argb: 0xFF00_0000 | UInt32(v & 0xFFFFFF))
}

/// Themes, accents, and the "Sound, icons & fonts" row (.themecard).
struct LookCard: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c

    var body: some View {
        let s = m.s
        // Auto follows the phone: Paper and Paper dark for supporters, Light and Dark otherwise. Off, every theme is there to pick.
        let auto = s.settings.theme == "auto"
        let sysDark = UIScreen.main.traitCollection.userInterfaceStyle == .dark
        let sup = s.settings.supporter
        let pair = sup ? ["sketch", "sketchdark"] : ["paper", "obsidian"]
        let nowKey = sysDark ? pair[1] : pair[0]
        let nowName = THEMES.first { $0[0] == nowKey }?[1] ?? ""
        let accent = Accent.allCases.first { $0.rawValue == s.settings.accent }
        // Redesign (Krishna, 12-13: the Match-the-phone switch looked off): Auto is simply the first theme tile, beside
        // the others, in a 3-column grid of small previews with full names; then the accents.
        VStack(alignment: .leading, spacing: 0) {
            CardTitle("Theme") { HeadNote(auto ? "Auto · \(nowName) now" : (THEMES.first { $0[0] == s.settings.theme }?[1] ?? "")) }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 12) {
                ForEach(THEMES, id: \.self) { t in
                    let key = t[0]
                    let locked = PREMIUM_THEMES.contains(key) && !sup
                    let on = s.settings.theme == key
                    ThemeTile(t: t, pair: key == "auto" ? pair : nil, on: on, locked: locked)
                        .pressable(label: locked ? "\(t[1]), for supporters" : key == "auto" ? "Auto, follows the phone" : t[1], scale: 0.95) {
                            if locked { nav.openSheet("paper") } else { m.setTheme(key) }
                        }
                        .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            Hairline().padding(.vertical, 14)
            CardTitle("Accent", band: false) { Txt(accent?.label ?? "", T.rowSub, c.ink3, maxLines: 1) }
            HStack(spacing: 0) {
                ForEach(Accent.allCases, id: \.self) { a in
                    AccentDot(a: a, on: s.settings.accent == a.rawValue) { m.setAccent(a.rawValue) }
                    if a != Accent.allCases.last { Spacer(minLength: 0) }
                }
            }
        }
        .padding(16)
        .card(20)
    }
}

/// A theme as a tiny screen (Krishna, 12-13: the tiles needed more care): its page colour, a title bar, a card with
/// a tile and two lines, and an accent button; the name under it. The picked one gets a ring set off by a gap.
/// Auto shows its light and dark pair split on the diagonal.
private struct ThemeTile: View {
    let t: [String]
    var pair: [String]? = nil
    let on: Bool
    let locked: Bool
    @Environment(\.w) private var c
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        VStack(spacing: 8) {
            ZStack {
                if let pair, let a = THEMES.first(where: { $0[0] == pair[0] }), let b = THEMES.first(where: { $0[0] == pair[1] }) {
                    preview(a)
                    preview(b).mask(Diagonal())
                } else { preview(t) }
            }
            .frame(height: 86)
            .clipShape(shape)
            .overlay(shape.strokeBorder(c.inkA(0.08), lineWidth: 1))
            .padding(3)
            .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(on ? c.accent : .clear, lineWidth: 2))
            .overlay(alignment: .topTrailing) {
                if locked { Ic("lock", size: 10, tint: c.ink2).frame(width: 20, height: 20).background(c.raised, in: Circle()).padding(8) }
            }
            Txt(t[1], T.rowSub.with(size: 13, weight: on ? 650 : 400), on ? c.ink : c.ink2, maxLines: 1)
        }
    }
    private func preview(_ t: [String]) -> some View {
        let ink = hexColor(t[4])
        return VStack(alignment: .leading, spacing: 6) {
            RoundedRectangle(cornerRadius: 1.5).fill(ink.opacity(0.85)).frame(width: 24, height: 4)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 3, style: .continuous).fill(ink.opacity(0.12)).frame(width: 11, height: 11)
                    VStack(alignment: .leading, spacing: 3) {
                        RoundedRectangle(cornerRadius: 1).fill(ink.opacity(0.8)).frame(width: 22, height: 3)
                        RoundedRectangle(cornerRadius: 1).fill(ink.opacity(0.3)).frame(width: 15, height: 3)
                    }
                }
                Capsule().fill(c.accent).frame(width: 26, height: 6)
            }
            .padding(7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(hexColor(t[3]), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .padding(9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(hexColor(t[2]))
    }
}

private struct Diagonal: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.maxX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY)); p.closeSubpath()
        return p
    }
}

/// .accentopt .dot: a 32 glossy dot with a white inner ring; on, it shrinks to .92 inside a 1.5 accent ring.
private struct AccentDot: View {
    let a: Accent
    let on: Bool
    let action: () -> Void
    @Environment(\.w) private var c
    var body: some View {
        let col = c.dark ? a.dark : a.light
        ZStack {
            if on { Circle().strokeBorder(col, lineWidth: 1.5).frame(width: 36, height: 36) }
            Circle().fill(col)
                .overlay(Circle().fill(RadialGradient(stops: [.init(color: .white.opacity(0.45), location: 0), .init(color: .white.opacity(0), location: 0.55)],
                                                      center: UnitPoint(x: 0.32, y: 0.28), startRadius: 0, endRadius: 32)))
                .overlay(Circle().strokeBorder(.white.opacity(on ? 0.7 : 0.55), lineWidth: 2))
                .frame(width: 32, height: 32)
                .shadow(color: .black.opacity(on ? 0 : 0.2), radius: 1.5, y: 1)
                .scaleEffect(on ? 0.92 : 1)
                .animation(Motion.spring(200), value: on)
        }
        .frame(width: 46, height: 46)
        .pressable(label: a.label, scale: 0.9, action: action)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Settings' "Record a log" row: Off, or how long it has been recording. Both open the "log-record" sheet.
private struct RecordLogRow: View {
    @EnvironmentObject var nav: Shell
    @ObservedObject private var log = DiagLog.shared
    @Environment(\.w) private var c
    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { tl in
            let mins = Int(tl.date.timeIntervalSince(log.started) / 60)
            ListRow("Record a log", desc: log.on ? nil : "Catch errors to send our support team", icon: "list", end: log.on ? "Recording · \(mins) min" : nil, tone: c.amber) { nav.openSheet("log-record") }
        }
    }
}
