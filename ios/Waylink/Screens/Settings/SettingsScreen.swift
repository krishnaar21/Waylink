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
    default: return s.vehicle.bike.id != nil ? "Paired" : "Not paired"
    }
}

/// The Settings tab, a port of settings() in web-v0/js/views.js.
struct SettingsScreen: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    @State private var flash = 0.0
    @State private var taps = 0

    private func unlockDev() {
        let on = !m.s.settings.devUnlocked
        m.toggleSetting("devUnlocked")
        m.toast(on ? "Developer tools are on, at the end of Settings." : "Developer tools are hidden.")
    }

    var body: some View {
        let s = m.s, live = m.live, f = m.fmt(), v = s.vehicle, st = s.settings
        let conn = connText(s, live)
        Page(bottom: TABBAR_H) {
            PageHead("Settings", sub: "Profile, bikes and look")
            if let sc = live.scenario { PreviewBar(kind: sc) { m.setScenario(nil) }; Gap(12) }
            ProfileCard { nav.goPage("profile") }

            SectionGap()
            SectionHead("Garage") { if s.vehicles.count > 1 { LinkText("Switch") { nav.openSheet("garage") } } }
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

            // .support-card: card, 44 heart tile in ink 7 %, bold title, ink-2 line.
            Gap(30)
            HStack(spacing: 14) {
                Ic("love", size: 22, tint: c.ink)
                    .frame(width: 44, height: 44)
                    .background(c.inkA(0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Txt("Support Waylink", T.body.with(size: 16.5, weight: 700, lineHeight: 24.75), c.ink)
                    Txt("Chip in if it helps", T.row, c.ink2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Ic("chev", size: 18, tint: c.ink3)
            }
            .padding(.leading, 14).padding(.trailing, 16).padding(.vertical, 16)
            .card(20)
            .pressable(label: "Support Waylink") { nav.openSheet("support") }

            SectionGap()
            // #sec-riding: the ride mode hint lands here (goto-riding), then a 1.6 s accent ring (secFlash).
            VStack(alignment: .leading, spacing: 0) {
                SectionHead("Riding", help: { nav.help("riding") })
                ListCard {
                    // The three ride-mode switches live together in one sheet.
                    let autoOn = [st.autoRide, st.autoRecord, st.wakeLock].filter { $0 }.count
                    ListRow("Ride mode", desc: "What happens by itself", icon: "speed", end: autoOn == 0 ? "Off" : "\(autoOn) on") { nav.openSheet("ride-auto") }
                    Hairline(start: 66)
                    ListRow("Speed alert", desc: "Buzz when you pass a speed", icon: "alert", end: st.speedAlert > 0 ? "\(st.speedAlert) km/h" : "Off") { nav.openSheet("speed") }
                    if Platform.caps.readMessages {
                        Hairline(start: 66)
                        ListRow("Auto-reply", desc: "Texts back while you ride", icon: "chat", end: st.autoReply ? "On" : "Off") { nav.openSheet("autoreply") }
                    } else {
                        // iPhone: Driving Focus does the replying; the guide shows how to set it up.
                        Hairline(start: 66)
                        ListRow("Auto-reply", desc: "Set up Driving Focus to text back", icon: "chat", end: "Guide") { nav.openSheet("ios-focus") }
                    }
                    Hairline(start: 66)
                    ListRow("Crash detection", desc: "A hard fall starts SOS", icon: "siren", end: st.crashDetect ? "On" : "Off") { nav.openSheet("crash") }
                    Hairline(start: 66)
                    ListRow("Low fuel nudge", desc: "Pumps nearby when range is low", icon: "fuel") {
                        WSwitch(on: st.fuelNudge, label: "Low fuel nudge") { m.toggleSetting("fuelNudge") }
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 21.5, style: .continuous)
                        .strokeBorder(c.accent.opacity(0.45 * flash), lineWidth: 3)
                        .padding(-1.5)
                        .allowsHitTesting(false)
                )
            }
            .task(id: live.focus) {
                guard live.focus == "riding" else { return }
                try? await Task.sleep(nanoseconds: 450_000_000)
                flash = 1
                try? await Task.sleep(nanoseconds: 960_000_000)
                withAnimation(.easeOut(duration: 0.64)) { flash = 0 }
                m.clearFocus()
            }

            // Only for a bike with the Bluetooth display; older bikes skip the section.
            if v.display {
                SectionGap()
                SectionHead("On the bike")
                ListCard { ListRow("What the bike shows", desc: "Sample display and street names", icon: "bike") { nav.openSheet("cluster:all") } }
            }

            SectionGap()
            SectionHead("Phone")
            PhoneCard()

            SectionGap()
            SectionHead("Look & sound")
            LookCard()

            SectionGap()
            SectionHead("Data & region", help: { nav.help("backup") })
            ListCard {
                ListRow("Country", desc: "Currency and SOS", icon: "globe", end: s.country.name) { nav.openSheet("country") }
                Hairline(start: 66)
                ListRow("Backup & restore", desc: "Save, move or bring back your data", icon: "down") { nav.openSheet("backup") }
                Hairline(start: 66)
                ListRow("Linked computers", desc: "See your garage on a bigger screen", icon: "grid", end: m.computers.isEmpty ? "None" : "\(m.computers.count)") { nav.openSheet("computers") }
                Hairline(start: 66)
                // One row; the sheet offers the two strengths (data only, or a fresh install).
                ListRow("Erase & reset", desc: s.sample ? "Clear the sample data, or start fresh" : "Clear your data, or start fresh", icon: "trash", danger: true) { nav.openSheet("wipe") }
            }

            SectionGap()
            SectionHead("Help & about")
            ListCard {
                ListRow("Questions and answers", desc: "Pairing, fuel, weather, privacy", icon: "info") { nav.openSheet("faq") }
                Hairline(start: 66)
                ListRow("Report a problem", desc: "Copy your app details and tell us", icon: "flag") { nav.openSheet("report") }
                Hairline(start: 66)
                ListRow("About Waylink", desc: "Version \(APP_VERSION), credits and licences", icon: "heart") { nav.openSheet("about") }
                Hairline(start: 66)
                ListRow("Refresh the app", desc: "Latest version, data kept", icon: "refresh") {
                    // iPhone has no cached web build to fetch; reloading keeps every bit of data.
                    m.showLoading("Refreshing"); m.refreshWeather()
                }
            }

            if st.devUnlocked || live.scenario != nil { DevCard(unlock: unlockDev) }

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
    }
}

private struct PhoneCard: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.scenePhase) private var phase
    @State private var tick = 0
    var body: some View {
        let _ = tick
        let s = m.s, st = s.settings
        let need = Perms.needed(s, m)
        ListCard {
            ListRow("Permissions", desc: "What Waylink can use", icon: "shield", end: need == 0 ? "All set" : "\(need) needed") { nav.openSheet("perms") }
            Hairline(start: 66)
            ListRow("Phone reminders", desc: "Reserve fuel, service due, papers expiring", icon: "bell") {
                WSwitch(on: st.reminders, label: "Phone reminders") {
                    m.toggleSetting("reminders")
                    // Turning them on without iOS's OK asks, or leads to the permissions list.
                    if !st.reminders {
                        if Perms.notify == .notDetermined { Reminders.ask { _ in Perms.refresh { tick += 1 } } }
                        else if Perms.notify == .denied { nav.openSheet("perms") }
                    }
                }
            }
            // iPhone keeps callers and answering to itself; these say so and show the iPhone's own way.
            if !Platform.caps.readMessages {
                Hairline(start: 66)
                ListRow("Answer from the handlebar", desc: "Auto-Answer and a helmet headset", icon: "phone") { nav.openSheet("ios-answer") }
                if WhatsAppApp.both {
                    Hairline(start: 66)
                    ListRow("WhatsApp opens", desc: "Regular or Business", icon: "chat", end: WhatsAppApp.choice == "business" ? "Business" : "WhatsApp") { nav.openSheet("wa-pick:set") }
                }
                Hairline(start: 66)
                ListRow("Caller names", desc: "iPhone shows “Phone call” on the bike", icon: "info") { nav.openSheet("ios-callers") }
            }
            // Only displays that Bajaj says control music (the NS400Z) send presses outside a call.
            if s.model.connect?.music == true {
                Hairline(start: 66)
                ListRow("Music from the handlebar", desc: "Tap plays or pauses, hold skips", icon: "volume") {
                    WSwitch(on: st.handlebarMedia, label: "Music from the handlebar") { m.toggleSetting("handlebarMedia") }
                }
            }
        }
        .onAppear { Perms.refresh { tick += 1 } }
        .onChange(of: phase) { _, p in if p == .active { Perms.refresh { tick += 1 } } }
    }
}

private struct DevCard: View {
    let unlock: () -> Void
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
                ListRow("Show Bluetooth messages", desc: "Raw bytes on the Route tab", icon: "btMsgs") { WSwitch(on: st.devFrames, label: "Show Bluetooth messages") { m.toggleSetting("devFrames") } }
                Hairline(start: 66)
                ListRow("Pair from all devices", desc: "If your bike isn’t listed", icon: "bt") { nav.openSheet("pick-all") }
                Hairline(start: 66)
                ListRow("Connection log", desc: "Each step of the Bluetooth link", icon: "list", end: "\(live.linkLog.count)") { nav.openSheet("log") }
                Hairline(start: 66)
                ListRow("Protocol", desc: "Service, frames and timings", icon: "protocol") { nav.openSheet("protocol") }
            }
            // Preview states: a made-up garage; the real one is put aside and comes back on Exit.
            Gap(12)
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Txt("Preview states", T.msT, c.ink).frame(maxWidth: .infinity, alignment: .leading)
                    Txt("Your data is safe", T.eyebrow, c.ink3)
                }
                Gap(12)
                SegPills(items: [("real", "My data"), ("empty", "Empty"), ("edge", "Edge cases")], on: live.scenario ?? "real") { k in m.setScenario(k == "real" ? nil : k) }
                Hint("Empty shows a brand-new rider. Edge cases shows long names, huge numbers and everything overdue. Nothing is saved while previewing.")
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
        let half = rows.filter { $0.1 != "Medical notes" }, wide = rows.filter { $0.1 == "Medical notes" }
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
                    // .pc-grid: two columns of soft cells, medical notes full width
                    VStack(spacing: 8) {
                        ForEach(Array(stride(from: 0, to: half.count, by: 2)), id: \.self) { i in
                            HStack(spacing: 8) {
                                PcCell(row: half[i])
                                if i + 1 < half.count { PcCell(row: half[i + 1]) } else { Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                            }
                            .fixedSize(horizontal: false, vertical: true)
                        }
                        ForEach(Array(wide.enumerated()), id: \.offset) { _, r in PcCell(row: r) }
                    }
                    .padding(.horizontal, 12).padding(.bottom, 12)
                    .transition(.opacity)
                }
            }
        }
        .card(20)
    }
}

private struct PcCell: View {
    let row: (String, String, String)
    @Environment(\.w) private var c
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Ic(row.0, size: 14, tint: c.ink3)
                Txt(row.1, T.rowSub.with(size: 12, lineHeight: 18), c.ink3, maxLines: 1)
            }
            Txt(row.2, T.row.with(size: 14.5, lineHeight: 19.6), c.ink)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(c.inkA(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private func hexColor(_ h: String) -> Color {
    var v: UInt64 = 0
    Scanner(string: h.replacingOccurrences(of: "#", with: "")).scanHexInt64(&v)
    return Color(argb: 0xFF00_0000 | UInt32(v & 0xFFFFFF))
}

/// Themes, accents, and the "Sound, icons & fonts" row (.themecard).
private struct LookCard: View {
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
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 0) {
                        Txt("Match the phone", T.body.with(weight: 600), c.ink, maxLines: 1)
                        Txt(!auto ? "Off. Pick a theme below" : sup ? "Paper by day, Paper dark at night" : "Light by day, Dark at night", T.rowSub, c.ink3, maxLines: 2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    WSwitch(on: auto, label: "Match the phone") { m.setTheme(auto ? (sysDark ? pair[1] : pair[0]) : "auto") }
                }
                // Compact swatches: page colour with a card chip and an ink line. Auto on shows its pair, read-only.
                Gap(16)
                HStack(spacing: 0) {
                    ForEach(THEMES.filter { $0[0] != "auto" }, id: \.self) { t in
                        let key = t[0], label = t[1]
                        let locked = PREMIUM_THEMES.contains(key) && !sup
                        let on = auto ? key == (sysDark ? pair[1] : pair[0]) : s.settings.theme == key
                        let dim = auto && !pair.contains(key)
                        VStack(spacing: 6) {
                            ThemeDot(t: t, on: on, locked: locked)
                            Txt(label, T.rowSub.with(size: 12, weight: on ? 600 : 400, lineHeight: 16), on ? c.ink : c.ink3, maxLines: 1)
                        }
                        .frame(width: 58)
                        .opacity(dim ? 0.4 : 1)
                        .pressable(label: locked ? "\(label), for supporters" : label, scale: 0.9) { if locked { nav.openSheet("paper") } else { m.setTheme(key) } }
                        .accessibilityAddTraits(on ? .isSelected : [])
                        if t != THEMES.last { Spacer(minLength: 0) }
                    }
                }
                Gap(24)
                Txt("Accent", T.eyebrow, c.ink3)
                Gap(12)
                HStack(spacing: 0) {
                    ForEach(Accent.allCases, id: \.self) { a in
                        AccentDot(a: a, on: s.settings.accent == a.rawValue) { m.setAccent(a.rawValue) }
                        if a != Accent.allCases.last { Spacer(minLength: 0) }
                    }
                }
            }
            .padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 20)
            Hairline()
            // Sound, icons, fonts and chart styles open in one sheet, so this card stays short.
            HStack {
                Txt("Sound, icons & fonts", T.body.with(size: 15, weight: 600, lineHeight: 22.5), c.ink, maxLines: 1).frame(maxWidth: .infinity, alignment: .leading)
                Ic("chev", size: 15, tint: c.ink3)
            }
            .padding(.horizontal, 18).padding(.vertical, 14)
            .rowPress(label: "Sound, icons & fonts") { nav.openSheet("look-more") }
        }
        .card(20)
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

/// A theme swatch: the page colour, a card chip and an ink line; a lock badge when it is for supporters.
private struct ThemeDot: View {
    let t: [String]
    let on: Bool
    let locked: Bool
    @Environment(\.w) private var c
    var body: some View {
        ZStack {
            if on { Circle().strokeBorder(c.accent, lineWidth: 2).frame(width: 46, height: 46) }
            Circle().fill(hexColor(t[2]))
                .overlay(Circle().strokeBorder(c.line, lineWidth: 1))
                .overlay(alignment: .bottomTrailing) {
                    RoundedRectangle(cornerRadius: 4).fill(hexColor(t[3])).frame(width: 22, height: 14)
                        .overlay(RoundedRectangle(cornerRadius: 1).fill(hexColor(t[4])).frame(width: 12, height: 2))
                        .offset(x: -5, y: -7)
                }
                .clipShape(Circle())
                .frame(width: 38, height: 38)
            if locked {
                Ic("lock", size: 10, tint: c.ink2)
                    .frame(width: 18, height: 18)
                    .background(c.raised, in: Circle())
                    .overlay(Circle().strokeBorder(c.line, lineWidth: 1))
                    .frame(width: 46, height: 46, alignment: .topTrailing)
            }
        }
        .frame(width: 46, height: 46)
    }
}
