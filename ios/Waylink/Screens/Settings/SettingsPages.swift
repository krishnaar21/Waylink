import SwiftUI
import WaylinkCore

/// The Settings sub-pages ("set:riding", "set:calls"…), each opened from a row on the Settings tab.
struct SettingsPage: View {
    let key: String
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell

    var body: some View {
        Page(bottom: TABBAR_H) {
            switch key {
            case "set:riding": RidingPage()
            case "set:phone": PhonePage()
            case "set:look": LookPage()
            case "set:data": DataPage()
            default: HelpPage()
            }
        }
        .environment(\.bigRowIcons, true)
    }
}

/// Back to Settings.
private struct SubHead: View {
    let title: String
    let sub: String
    var help: String? = nil
    @EnvironmentObject var nav: Shell
    var body: some View {
        if let help {
            PageHead(title, sub: sub, onBack: { nav.goPage(nil) }) { CircleBtn("info", "About \(title)") { nav.help(help) } }
        } else {
            PageHead(title, sub: sub, onBack: { nav.goPage(nil) })
        }
    }
}

private struct RidingPage: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    @State private var flash = 0.0

    var body: some View {
        let s = m.s, live = m.live, st = s.settings
        SubHead(title: "Riding", sub: "What happens on a ride", help: "riding")
        // The ride mode hint lands here (goto-riding), then a 1.6 s accent ring (secFlash).
        ListCard(title: "By itself") {
            // The three ride-mode switches live together in one sheet.
            let autoOn = [st.autoRide, st.autoRecord, st.wakeLock].filter { $0 }.count
            ListRow("Ride mode", desc: "What happens by itself", icon: "speed", end: autoOn == 0 ? "Off" : "\(autoOn) on") { nav.openSheet("ride-auto") }
            Hairline(start: 66)
            ListRow("Speed alert", desc: st.speedAlert > 0 ? "Buzz when you pass \(st.speedAlert) km/h" : "Buzz when you pass a speed", icon: "alert", end: st.speedAlert > 0 ? "\(st.speedAlert) km/h" : "Off") { nav.openSheet("speed") }
            Hairline(start: 66)
            ListRow("Crash detection", desc: "A hard fall starts SOS", icon: "siren", end: st.crashDetect ? "On" : "Off") { nav.openSheet("crash") }
            Hairline(start: 66)
            ListRow("Low fuel nudge", desc: "Pumps nearby when range is low", icon: "fuel") {
                WSwitch(on: st.fuelNudge, label: "Low fuel nudge") { m.toggleSetting("fuelNudge") }
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 17.5, style: .continuous)
                .strokeBorder(c.accent.opacity(0.45 * flash), lineWidth: 3)
                .padding(-1.5)
                .allowsHitTesting(false)
        )
        .task(id: live.focus) {
            guard live.focus == "riding" else { return }
            try? await Task.sleep(nanoseconds: 450_000_000)
            flash = 1
            try? await Task.sleep(nanoseconds: 960_000_000)
            withAnimation(.easeOut(duration: 0.64)) { flash = 0 }
            m.clearFocus()
        }

        // The Bluetooth display switch lives here (Krishna, 12-13: it looked forced into the bike sheet). It starts from
        // what the model has; a bike built before its model got Bluetooth turns it off. The rest needs the display.
        Gap(20)
        let cx = Catalog.model(s.vehicle.model).connect
        ListCard(title: "On the bike") {
            ListRow("Bluetooth display", desc: cx.map { "\($0.since) models onward" } ?? "Not confirmed for this bike", icon: "bt", chevron: false) {
                WSwitch(on: s.vehicle.display, label: "Bluetooth display") { m.setDisplay(!s.vehicle.display) }
            }
            if s.vehicle.display {
                Hairline()
                ListRow("What the bike shows", desc: "Sample display and street names", icon: "bike") { nav.openSheet("cluster:all") }
            }
        }
    }
}

/// Calls, messages, reminders and permissions on one page.
private struct PhonePage: View {
    var body: some View {
        SubHead(title: "Phone & alerts", sub: "Calls, messages and reminders")
        CallsPage()
        Gap(20)
        AlertsPage()
    }
}

private struct CallsPage: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell

    var body: some View {
        let s = m.s, st = s.settings
        ListCard(title: "Calls & messages") {
            if Platform.caps.readMessages {
                ListRow("Auto-reply", desc: "Texts back while you ride", icon: "chat", end: st.autoReply ? "On" : "Off") { nav.openSheet("autoreply") }
            } else {
                // iPhone: Driving Focus does the replying; the guide shows how to set it up.
                ListRow("Auto-reply", desc: "Set up Driving Focus to text back", icon: "chat", end: "Guide") { nav.openSheet("ios-focus") }
            }
            // iPhone keeps callers and answering to itself; these say so and show the iPhone's own way.
            if !Platform.caps.readMessages {
                Hairline(start: 66)
                ListRow("Answer from the handlebar", desc: "Auto-Answer and a helmet headset", icon: "phone") { nav.openSheet("ios-answer") }
                Hairline(start: 66)
                ListRow("Caller names", desc: "iPhone shows “Phone call” on the bike", icon: "info") { nav.openSheet("ios-callers") }
                if WhatsAppApp.both {
                    Hairline(start: 66)
                    ListRow("WhatsApp opens", desc: "Regular or Business", icon: "chat", end: WhatsAppApp.choice == "business" ? "Business" : "WhatsApp") { nav.openSheet("wa-pick:set") }
                }
            }
            // Only displays that Bajaj says control music (the NS400Z) send presses outside a call.
            if s.model.connect?.music == true {
                Hairline(start: 66)
                ListRow("Music from the handlebar", desc: "Tap plays or pauses, hold skips", icon: "volume") {
                    WSwitch(on: st.handlebarMedia, label: "Music from the handlebar") { m.toggleSetting("handlebarMedia") }
                }
            }
        }
    }
}

private struct AlertsPage: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.scenePhase) private var phase
    @State private var tick = 0

    var body: some View {
        let _ = tick
        let s = m.s, st = s.settings
        let need = Perms.needed(s, m)
        ListCard(title: "Alerts & permissions") {
            ListRow("Phone reminders", desc: "Fuel, service and papers due", icon: "bell", end: st.reminders ? "On" : "Off") {
                WSwitch(on: st.reminders, label: "Phone reminders") {
                    m.toggleSetting("reminders")
                    // Turning them on without iOS's OK asks, or leads to the permissions list.
                    if !st.reminders {
                        if Perms.notify == .notDetermined { Reminders.ask { _ in Perms.refresh { tick += 1 } } }
                        else if Perms.notify == .denied { nav.openSheet("perms") }
                    }
                }
            }
            Hairline(start: 66)
            ListRow("Permissions", desc: "What Waylink can use", icon: "shield", end: need == 0 ? "All set" : "\(need) needed") { nav.openSheet("perms") }
        }
        .onAppear { Perms.refresh { tick += 1 } }
        .onChange(of: phase) { _, p in if p == .active { Perms.refresh { tick += 1 } } }
    }
}

private struct LookPage: View {
    var body: some View {
        SubHead(title: "Look & sound", sub: "Theme, accent, sound and icons")
        LookCard()
        LookMoreBody(flat: false)
    }
}

private struct DataPage: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c

    var body: some View {
        let s = m.s
        SubHead(title: "Data & region", sub: "Currency, backup and SOS", help: "backup")
        // Every card on a page has a header band (Krishna, 12-19).
        ListCard(title: "Region & backup") {
            ListRow("Country", desc: "Currency and SOS numbers", icon: "globe", end: s.country.name) { nav.openSheet("country") }
            Hairline(start: 66)
            ListRow("Backup & restore", desc: "Save, move or bring back your data", icon: "down") { nav.openSheet("backup") }
            Hairline(start: 66)
            ListRow("Linked computers", desc: "Waylink on the web", icon: "grid", end: m.computers.isEmpty ? "None" : "\(m.computers.count)") { nav.openSheet("computers") }
        }
        // Kept apart so it can't be tapped by mistake. One row; the sheet offers data only, or a fresh install.
        Gap(20)
        ListCard(title: "Reset") {
            ListRow("Erase & reset", desc: s.sample ? "Clear the sample data, or start fresh" : "Clear your data, or start fresh", icon: "trash", danger: true) { nav.openSheet("wipe") }
        }
        Txt("Your data is private and never sold.", T.row.with(size: 13.5, lineHeight: 20), c.ink3)
            .padding(.horizontal, 16).padding(.top, 12)
    }
}

private struct HelpPage: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c

    var body: some View {
        let demo = m.live.scenario == "demo"
        SubHead(title: "Help & about", sub: "Version, credits and licences")
        ListCard(title: "Help") {
            ListRow("Questions and answers", desc: "Pairing, fuel, weather, privacy", icon: "info") { nav.openSheet("faq") }
            Hairline()
            ListRow("Report a problem", desc: "Copy your app details and tell us", icon: "flag") { nav.openSheet("report") }
            Hairline()
            ListRow("Refresh the app", desc: "Latest version, data kept", icon: "refresh") {
                // iPhone has no cached web build to fetch; reloading keeps every bit of data.
                m.showLoading("Refreshing"); m.refreshWeather()
            }
            Hairline()
            ListRow("About Waylink", desc: "Version \(APP_VERSION) · MIT licence", icon: "heart") { nav.openSheet("about") }
            Hairline()
            // A full made-up garage to try every screen; your own data comes back on Exit (Krishna, 2026-12-13).
            ListRow("Try with demo data", desc: demo ? "On · tap to go back to yours" : "Two bikes, rides, papers, alerts", icon: "play") {
                m.setScenario(demo ? nil : "demo"); nav.goPage(nil); nav.goTab(.today)
            }
        }
        Gap(20)
        TroubleshootCard()
        Gap(20)
        // .w.sup: a small ask with one button to the plans.
        VStack(alignment: .leading, spacing: 0) {
            CardTitle("Support Waylink")
            Txt("Paper themes thank our supporters.", T.row.with(size: 13.5, lineHeight: 19), c.ink3)
            Btn("See plans", icon: "love") { nav.openSheet("support") }.padding(.top, 14)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(20)
    }
}

/// Record a log (Krishna, 12-21): start it, reproduce the problem, then Stop and share sends the file.
private struct TroubleshootCard: View {
    @EnvironmentObject var m: AppModel
    @ObservedObject private var log = DiagLog.shared
    @Environment(\.w) private var c
    var body: some View {
        ListCard(title: "Troubleshooting") {
            if log.on {
                ListRow("Recording a log", desc: "\(log.count) lines so far. Do what went wrong, then stop.", icon: "list", chevron: false) {
                    Circle().fill(c.red).frame(width: 10, height: 10)
                }
                VStack(spacing: 8) {
                    Btn("Stop and share", icon: "share", fill: true) {
                        if !log.stopAndShare() { m.toast("Couldn’t open the share sheet.") }
                    }
                    Btn("Discard", kind: .soft, fill: true) { log.discard() }
                }
                .padding(.vertical, 12)
            } else {
                ListRow("Record a log", desc: "Collects what the app does while you repeat a problem, to send us", icon: "list", chevron: false, onClick: { log.start() })
            }
        }
    }
}
