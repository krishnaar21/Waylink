import SwiftUI
import UIKit
import WaylinkCore

/// Settings in the system's own list style: profile, garage, riding, phone, look, data and help.
struct SettingsTab: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.scenePhase) private var phase
    @State private var taps = 0
    @State private var tick = 0

    private func unlockDev() {
        let on = !m.s.settings.devUnlocked
        m.toggleSetting("devUnlocked")
        m.toast(on ? "Developer tools are on, at the end of Settings." : "Developer tools are hidden.")
    }

    var body: some View {
        let _ = tick
        let s = m.s, live = m.live, f = m.fmt(), v = s.vehicle, st = s.settings, p = s.profile
        let conn = connText(s, live)
        let need = Perms.needed(s, m)
        GScreen("Settings", subtitle: "Waylink 27 · \(vehicleTitle(s))") {
            if let sc = live.scenario { PreviewBanner(kind: sc) { m.setScenario(nil) } }

            NavigationLink(value: Page27.profile) {
                HStack(spacing: 14) {
                    Avatar(key: p.avatar, size: 62, photo: p.photo)
                        .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(shortName(p.name).ifEmpty("Add your name")).font(.title3.weight(.semibold)).foregroundStyle(.primary)
                        Text(p.blood.isBlank && p.iceName.isBlank ? "Licence, blood group, SOS contact" : "Rider profile · Medical ID")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.tertiary)
                }
                .padding(14)
                .card27(GK.radius)
                .contentShape(Rectangle())
            }
            .buttonStyle(GPress(highlight: false))

            GTitle("Garage") { if s.vehicles.count > 1 { Button("Switch") { nav.openSheet("garage") } } }
            VStack(spacing: 0) {
                Button { nav.openSheet("garage") } label: {
                    HStack(spacing: 14) {
                        BikeArt(radius: 16, colour: v.colour, photo: v.photo).frame(width: 68, height: 68)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(vehicleTitle(s)).font(.headline).foregroundStyle(.primary).lineLimit(2)
                            Text((v.nickname.isBlank ? "" : modelName(s, s.model) + " · ") + v.plate.ifBlank("No plate")).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                            Text("\(f.short(v.odo)) km · \(conn)").font(.footnote).foregroundStyle(.tertiary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "chevron.up.chevron.down").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                    }
                    .padding(14)
                    .contentShape(Rectangle())
                }
                .buttonStyle(GPress())
                Rectangle().fill(Color.primary.opacity(0.09)).frame(height: 0.5).padding(.leading, 60)
                NavRow(title: "Edit vehicle", sub: "Name, plate, colour, photo", icon: "edit", tint: .blue) { nav.openSheet("vehicle:\(v.id)") }
                Rectangle().fill(Color.primary.opacity(0.09)).frame(height: 0.5).padding(.leading, 60)
                NavRow(title: "Spec sheet", sub: "Oil, tyres, chain, plugs", icon: "spec", tint: .gray) { nav.openSheet("specs") }
                Rectangle().fill(Color.primary.opacity(0.09)).frame(height: 0.5).padding(.leading, 60)
                NavRow(title: "Odometer", icon: "gauge", tint: .orange, value: "\(f.num(v.odo.rounded(.down))) km") { nav.openSheet("odo") }
                Rectangle().fill(Color.primary.opacity(0.09)).frame(height: 0.5).padding(.leading, 60)
                NavRow(title: "Bluetooth", sub: "Pair and check the link", icon: "bt", tint: .blue, value: conn) { nav.openSheet("pair") }
            }
            .padding(.vertical, 4)
            .card27(GK.rowRadius)

            Button { nav.openSheet("support") } label: {
                HStack(spacing: 14) {
                    GIcon(key: "love", tint: .pink)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Support Waylink").font(.body.weight(.semibold)).foregroundStyle(.primary)
                        Text("Chip in if it helps").font(.footnote).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.tertiary)
                }
                .padding(14)
                .card27(GK.rowRadius, tint: .pink)
                .contentShape(Rectangle())
            }
            .buttonStyle(GPress(highlight: false))

            GTitle("Riding") { InfoButton { nav.help("riding") } }
            GGroup {
                let autoOn = [st.autoRide, st.autoRecord, st.wakeLock].filter { $0 }.count
                NavRow(title: "Ride mode", sub: "What happens by itself", icon: "speed", tint: .indigo, value: autoOn == 0 ? "Off" : "\(autoOn) on") { nav.openSheet("ride-auto") }
                NavRow(title: "Speed alert", sub: "Buzz when you pass a speed", icon: "alert", tint: .orange, value: st.speedAlert > 0 ? "\(st.speedAlert) km/h" : "Off") { nav.openSheet("speed") }
                if Platform.caps.readMessages {
                    NavRow(title: "Auto-reply", sub: "Texts back while you ride", icon: "chat", tint: .green, value: st.autoReply ? "On" : "Off") { nav.openSheet("autoreply") }
                } else {
                    NavRow(title: "Auto-reply", sub: "Set up Driving Focus to text back", icon: "chat", tint: .green, value: "Guide") { nav.openSheet("ios-focus") }
                }
                NavRow(title: "Crash detection", sub: "A hard fall starts SOS", icon: "siren", tint: .red, value: st.crashDetect ? "On" : "Off") { nav.openSheet("crash") }
                ToggleRow(title: "Low fuel nudge", sub: "Pumps nearby when range is low", icon: "fuel", tint: .orange, on: st.fuelNudge) { m.toggleSetting("fuelNudge") }
            }

            if v.display {
                GTitle("On the bike")
                GGroup {
                    NavRow(title: "What the bike shows", sub: "Sample display and street names", icon: "bike", tint: .teal) { nav.openSheet("cluster:all") }
                }
            }

            GTitle("Phone")
            GGroup {
                NavRow(title: "Permissions", sub: "What Waylink can use", icon: "shield", tint: .green, value: need == 0 ? "All set" : "\(need) needed") { nav.openSheet("perms") }
                ToggleRow(title: "Phone reminders", sub: "Reserve fuel, service due, papers expiring", icon: "bell", tint: .red, on: st.reminders) {
                    m.toggleSetting("reminders")
                    if !st.reminders {
                        if Perms.notify == .notDetermined { Reminders.ask { _ in Perms.refresh { tick += 1 } } }
                        else if Perms.notify == .denied { nav.openSheet("perms") }
                    }
                }
                if !Platform.caps.readMessages {
                    NavRow(title: "Answer from the handlebar", sub: "Auto-Answer and a helmet headset", icon: "phone", tint: .green) { nav.openSheet("ios-answer") }
                    if WhatsAppApp.both {
                        NavRow(title: "WhatsApp opens", sub: "Regular or Business", icon: "chat", tint: .green, value: WhatsAppApp.choice == "business" ? "Business" : "WhatsApp") { nav.openSheet("wa-pick:set") }
                    }
                    NavRow(title: "Caller names", sub: "iPhone shows “Phone call” on the bike", icon: "info", tint: .gray) { nav.openSheet("ios-callers") }
                }
                if s.model.connect?.music == true {
                    ToggleRow(title: "Music from the handlebar", sub: "Tap plays or pauses, hold skips", icon: "volume", tint: .pink, on: st.handlebarMedia) { m.toggleSetting("handlebarMedia") }
                }
            }

            GTitle("Look & sound")
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) { GIcon(key: "palette", tint: .purple); Text("Appearance").font(.body.weight(.medium)) }
                GSegment(items: Appearance.allCases.map { ($0, $0.label) }, selection: Appearance.of(st.theme)) { m.setTheme($0.theme) }
                HStack(spacing: 14) { GIcon(key: "sparkles", tint: .orange); Text("Accent colour").font(.body.weight(.medium)) }
                    .padding(.top, 4)
                HStack {
                    ForEach(Accent.allCases, id: \.self) { a in
                        let on = st.accent == a.rawValue
                        Button { m.setAccent(a.rawValue) } label: {
                            Circle().fill(a.light.gradient)
                                .frame(width: 30, height: 30)
                                .shadow(color: a.light.opacity(on ? 0.6 : 0), radius: 6)
                                .overlay { if on { Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(.white) } }
                                .padding(4)
                                .overlay(Circle().strokeBorder(on ? a.light : .clear, lineWidth: 2))
                                .frame(minWidth: 44, minHeight: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(a.label)
                        .accessibilityAddTraits(on ? .isSelected : [])
                        .frame(maxWidth: .infinity)
                    }
                }
                .animation(GK.spring, value: st.accent)
            }
            .padding(16)
            .card27(GK.rowRadius)
            GGroup {
                ToggleRow(title: "Sounds", sub: "Clicks, swipes and the engine at launch", icon: "volume", tint: .pink, on: st.sounds) { m.toggleSetting("sounds") }
                NavRow(title: "App icon", sub: "Classic Waylink icons", icon: "layers", tint: .indigo) { nav.openSheet("pick-brand") }
            }

            GTitle("Data & region") { InfoButton { nav.help("backup") } }
            GGroup {
                NavRow(title: "Country", sub: "Currency and SOS", icon: "globe", tint: .blue, value: s.country.name) { nav.openSheet("country") }
                NavRow(title: "Backup & restore", sub: "Save, move or bring back your data", icon: "down", tint: .gray) { nav.openSheet("backup") }
                NavRow(title: "Linked computers", sub: "See your garage on a bigger screen", icon: "grid", tint: .indigo, value: m.computers.isEmpty ? "None" : "\(m.computers.count)") { nav.openSheet("computers") }
                NavRow(title: "Erase & reset", sub: s.sample ? "Clear the sample data, or start fresh" : "Clear your data, or start fresh", icon: "trash", destructive: true) { nav.openSheet("wipe") }
            }

            GTitle("Help & about")
            GGroup {
                NavRow(title: "Questions and answers", sub: "Pairing, fuel, weather, privacy", icon: "info", tint: .blue) { nav.openSheet("faq") }
                NavRow(title: "Report a problem", sub: "Copy your app details and tell us", icon: "flag", tint: .orange) { nav.openSheet("report") }
                NavRow(title: "About Waylink", sub: "Version \(APP_VERSION), credits and licences", icon: "heart", tint: .pink) { nav.openSheet("about") }
            }

            if st.devUnlocked || live.scenario != nil { DevSection27(unlock: unlockDev) }

            VStack(spacing: 4) {
                Text("Waylink 27").font(.headline)
                Text("Version \(APP_VERSION) · MIT licence").font(.footnote).foregroundStyle(.secondary)
                    .onTapGesture { taps += 1; if taps >= 7 { taps = 0; unlockDev() } }
                    .accessibilityAddTraits(.isButton)
                Text("Not affiliated with Bajaj Auto, OTC, Apple, Google or WhatsApp.").font(.caption).foregroundStyle(.tertiary).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 20)
        }
        .onAppear { Perms.refresh { tick += 1 } }
        .onChange(of: phase) { _, p in if p == .active { Perms.refresh { tick += 1 } } }
    }
}

/// The small “About” info button next to a section title.
struct InfoButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "info.circle").font(.body.weight(.medium)).foregroundStyle(.secondary)
                .frame(width: 32, height: 32).contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("About")
    }
}

private struct DevSection27: View {
    let unlock: () -> Void
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    var body: some View {
        let s = m.s, live = m.live, st = s.settings
        let simOn = live.simulated && live.link == .connected
        GTitle("Developer") { Button("Hide", action: unlock) }
        GGroup {
            Menu {
                Button("Onboarding") { m.showOnboarding(true) }
                Button("Splash") { m.showSplash() }
                Button("Loading") { m.showLoading() }
            } label: { GRowBody(title: "Show a screen", icon: "sparkles", tint: .purple) { Image(systemName: "chevron.up.chevron.down").font(.footnote.weight(.bold)).foregroundStyle(.tertiary) } }
            .buttonStyle(.plain)
            Menu {
                ForEach(Support.TIERS) { t in Button(t.name) { nav.openSheet("thanks:\(t.id)") } }
            } label: { GRowBody(title: "Thank-you sheet", icon: "love", tint: .pink) { Image(systemName: "chevron.up.chevron.down").font(.footnote.weight(.bold)).foregroundStyle(.tertiary) } }
            .buttonStyle(.plain)
            ToggleRow(title: "Friend", sub: "Unlocks extras, as if you’d paid", icon: "palette", tint: .orange, on: st.supporter) { m.toggleSetting("supporter") }
            ToggleRow(title: "Patron", sub: "As if you’d given ₹520", icon: "sparkles", tint: .yellow, on: st.supporterPlus) { m.toggleSetting("supporterPlus") }
            ToggleRow(title: "Ads at the top", sub: AdMobHost.status, icon: "image", tint: .gray, on: !st.hideAds) { m.toggleSetting("hideAds") }
            ToggleRow(title: "Ads under Rides", icon: "image", tint: .gray, on: st.adRides) { m.toggleSetting("adRides") }
            ToggleRow(title: "Ads in lists", icon: "image", tint: .gray, on: st.adLists) { m.toggleSetting("adLists") }
            ToggleRow(title: "No ads", icon: "image", tint: .gray, on: st.adFree) { m.toggleSetting("adFree") }
            ToggleRow(title: "Simulated bike", sub: "Try it all without a bike", icon: "bolt", tint: .green, on: simOn) { if simOn { m.simOff() } else { m.simOn() } }
            ToggleRow(title: "Show Bluetooth messages", sub: "Raw bytes on the Route tab", icon: "btMsgs", tint: .blue, on: st.devFrames) { m.toggleSetting("devFrames") }
            NavRow(title: "Pair from all devices", sub: "If your bike isn’t listed", icon: "bt", tint: .blue) { nav.openSheet("pick-all") }
            NavRow(title: "Connection log", sub: "Each step of the Bluetooth link", icon: "list", tint: .gray, value: "\(live.linkLog.count)") { nav.openSheet("log") }
            NavRow(title: "Protocol", sub: "Service, frames and timings", icon: "protocol", tint: .gray) { nav.openSheet("protocol") }
        }
        GSegment(items: [("real", "My data"), ("empty", "Empty"), ("edge", "Edge cases")], selection: live.scenario ?? "real") {
            m.setScenario($0 == "real" ? nil : $0)
        }
        Text("Empty shows a brand-new rider. Edge cases shows long names, huge numbers and everything overdue. Nothing is saved while previewing.")
            .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 4)
    }
}
