import SwiftUI
import UIKit
import WaylinkCore

/// The Alerts tab: what needs you (Status) and what reached the bike (Notifications), then what to show on the bike.
/// iOS gap: apps can't read other apps' notifications, so phone calls are relayed without the caller's name
/// (CallKit) and WhatsApp and text messages stay on the phone.
struct AlertsScreen: View {
    var startTab = "needs"
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    @State private var tab: String? = nil
    @State private var from = 0
    @State private var shown = 1.0
    @State private var name = "Rohan"

    private func pick(_ k: String, _ dir: Int) {
        if cur == k { return }
        from = dir
        if dir == 0 { m.sound.click() } else { m.sound.swipe(dir) }
        tab = k
        if dir != 0 && !Motion.still {
            shown = 0
            withAnimation(.easeOut(duration: 0.28)) { shown = 1 }
        }
    }
    private var cur: String { tab ?? startTab }

    var body: some View {
        let s = m.s, live = m.live, f = m.fmt()
        let needs = inbox(s, f).filter { $0.icon != "missed" && $0.icon != "chat" }
        let n = s.alerts.missed.count + s.alerts.wa.count
        let tabs = AnyView(
            VStack(spacing: 0) {
                HStack(alignment: .bottom, spacing: 0) {
                    LTab(label: "Status", count: needs.count, on: cur == "needs") { pick("needs", 0) }
                    Spacer().frame(width: 22)
                    LTab(label: "Notifications", count: n, on: cur == "recent") { pick("recent", 0) }
                    Spacer(minLength: 0)
                    Txt("\(f.short(Double(s.alerts.sent))) sent", T.eyebrow.with(size: 14), c.ink3).padding(.bottom, 12)
                }
                c.line.frame(height: 1)
            }
            .padding(.leading, 10)
            .environment(\.w, c)
        )
        // Opened from the bell on Today, so it has a way back (Krishna, 2026-12-12).
        let back: () -> Void = { nav.goTab(nav.backTab) }
        Page(bottom: TABBAR_H) {
            HStack { CircleBtn("back", "Back", action: back); Spacer() }
                .frame(height: 44).padding(.top, 1).padding(.bottom, 14)
            Txt("Alerts", T.title, c.ink).accessibilityAddTraits(.isHeader)
            Txt(needs.isEmpty ? "Nothing needs you right now" : "\(plural(needs.count, "thing needs", "things need")) you", T.subtitle, c.ink3)
            Gap(26)
            tabs.stickyInfo("Alerts", onBack: back, below: tabs)
            Gap(24)
            Group {
                if cur == "needs" { status(needs) } else { recent(s, live, f) }
            }
            .opacity(shown)
            .offset(x: (1 - shown) * 24 * CGFloat(from))
        }
        .environment(\.bigRowIcons, true)
        .swipeSides(minDx: 50) { dir in pick(dir > 0 ? "recent" : "needs", dir) }
    }

    @ViewBuilder private func status(_ needs: [InboxItem]) -> some View {
        if needs.isEmpty {
            Txt("All clear.", T.row.with(size: 14.5), c.ink3)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 22).padding(.vertical, 30)
                .card(20)
        } else {
            ListCard {
                ForEach(Array(needs.enumerated()), id: \.offset) { i, x in
                    if i > 0 { Hairline(start: 66) }
                    NeedRow(x: x) { nav.openKey(x.go) }
                }
            }
        }
    }

    @ViewBuilder private func recent(_ s: AppState, _ live: Live, _ f: Fmt) -> some View {
        // Two compact rows: how many are waiting, open the app, clear.
        ListCard {
            CountRow(icon: "missed", label: "Missed calls", n: s.alerts.missed.count, f: f, open: nil) { nav.openSheet("clear:clear-missed") }
            Hairline(start: 66)
            CountRow(icon: "chat", label: "WhatsApp", n: s.alerts.wa.count, f: f, open: ("Open WhatsApp", "chat", "whatsapp://")) { nav.openSheet("clear:clear-wa") }
        }
        Gap(20)
        Feed(log: Array(s.alerts.log.prefix(30)))

        if !s.vehicle.display {
            SectionGap()
            Txt("\(vehicleTitle(s)) has no Bluetooth display. Turn it on in Garage if it has one.",
                T.row.with(size: 14.5, lineHeight: 22), c.ink3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20).padding(.vertical, 18)
                .card(20)
        } else {
            let a = s.settings.alerts
            SectionGap()
            SectionHead("Show on the bike", help: { nav.help("showbike") })
            ListCard {
                ListRow("Phone calls", desc: Platform.caps.callerNames ? "Caller name and missed calls" : "Ringing and missed calls", icon: "phone") {
                    WSwitch(on: a.calls, label: "Phone calls") { m.toggleAlert("calls") }
                }
                if Platform.caps.readMessages {
                    Hairline(start: 66)
                    ListRow("WhatsApp calls", desc: "Caller name while ringing", icon: "waCall") { WSwitch(on: a.waCalls, label: "WhatsApp calls") { m.toggleAlert("waCalls") } }
                    Hairline(start: 66)
                    ListRow("WhatsApp messages", desc: "Sender name and count", icon: "chat") { WSwitch(on: a.waMsgs, label: "WhatsApp messages") { m.toggleAlert("waMsgs") } }
                    Hairline(start: 66)
                    ListRow("Text messages", desc: "Sender name, never the text", icon: "mail") { WSwitch(on: a.sms, label: "Text messages") { m.toggleAlert("sms") } }
                }
            }
            if !Platform.caps.readMessages {
                VStack(alignment: .leading, spacing: 6) {
                    Txt("iPhone hides caller names from apps, so the bike shows “Phone call”.",
                        T.row.with(size: 13.5, lineHeight: 21), c.ink3)
                    LinkText("About caller names") { nav.openSheet("ios-callers") }
                }
                .padding(.top, 10).padding(.horizontal, 4)
            }

            SectionGap()
            SectionHead("Handlebar button", help: { nav.openSheet("handlebar") })
            ListCard {
                ListRow(s.model.connect?.button ?? "Mode (M) button", desc: "Answers and declines calls", icon: "hand") { nav.openSheet("handlebar") }
            }

            SectionGap()
            SectionHead("Test the display", help: { nav.help("send") }) {
                Txt(live.link == .connected ? "Linked" : "Not linked", T.eyebrow.with(size: 14), c.ink3)
            }
            VStack(alignment: .leading, spacing: 0) {
                Txt("Name", T.eyebrow, c.ink3)
                Gap(8)
                Input($name, placeholder: "Rohan", label: "Name", maxLength: 32)
                Gap(12)
                HStack(spacing: 8) {
                    Btn("Ring", kind: .ghost, small: true, fill: true) { m.relay("ring", name) }
                    Btn("Missed", kind: .ghost, small: true, fill: true) { m.relay("missed", name) }
                    Btn("Chat", kind: .ghost, small: true, fill: true) { m.relay("wa", name) }
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 18)
            .card(20)
        }
    }
}

/// .ltabs tab: label, a red count and a 2.5 pt underline when on.
private struct LTab: View {
    let label: String
    let count: Int
    let on: Bool
    let action: () -> Void
    @Environment(\.w) private var c
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Txt(label, T.body.with(size: 15, weight: 600, lineHeight: 15), on ? c.ink : c.ink3)
                if count > 0 {
                    Txt("\(count)", T.chip.with(size: 11, lineHeight: 11), c.dark ? c.bg : .white)
                        .padding(.horizontal, 5)
                        .frame(minWidth: 18, minHeight: 18)
                        .background(c.red, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
            }
            .padding(.top, 10).padding(.bottom, 12)
            RoundedRectangle(cornerRadius: 2).fill(on ? c.ink : .clear).frame(height: 2.5)
        }
        .fixedSize()
        .pressable(label: label, action: action)
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }
}

private struct NeedRow: View {
    let x: InboxItem
    let action: () -> Void
    @Environment(\.w) private var c
    var body: some View {
        let hot = x.tone == "red"
        let late = hot && x.desc.hasSuffix(" overdue")
        HStack(spacing: 0) {
            // Neutral tiles; the Overdue pill carries the colour.
            IconTile(x.icon, size: 44, radius: 13, iconSize: 24, bg: c.inkA(0.06), tint: c.ink2)
            Spacer().frame(width: 14)
            VStack(alignment: .leading, spacing: 0) {
                Txt(x.title, T.body.with(lineHeight: 22.4), c.ink, maxLines: 2)
                HStack(spacing: 6) {
                    if late { Opill() }
                    Txt(late ? String(x.desc.dropLast(" overdue".count)) + " late" : x.desc, T.row.with(lineHeight: 20.3), c.ink3, maxLines: 1)
                }
                .padding(.top, 3)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Ic("chev", size: 15, tint: c.ink3)
        }
        .padding(.horizontal, 16).padding(.vertical, 13)
        .rowPress(label: x.title, action: action)
    }
}

private struct CountRow: View {
    let icon: String
    let label: String
    let n: Int
    let f: Fmt
    let open: (String, String, String)?
    let onClear: () -> Void
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    var body: some View {
        ListRow(label, desc: n > 0 ? "\(f.short(Double(n))) on your bike" : "None waiting", icon: icon, chevron: false) {
            HStack(spacing: 0) {
                if n > 0 {
                    Txt("Clear", T.buttonSm, c.ink2)
                        .padding(.horizontal, 10).padding(.vertical, 8)
                        .pressable(label: "Clear \(label)", action: onClear)
                }
                if let open {
                    Ic(open.1, size: 16, tint: c.ink)
                        .frame(width: 40, height: 40)
                        .background(c.raised, in: Circle())
                        .overlay(Circle().strokeBorder(c.line, lineWidth: 1))
                        .pressable(label: open.0) {
                            if open.2 == "whatsapp://" { WhatsAppApp.open(nav) } else if let u = URL(string: open.2) { UIApplication.shared.open(u) }
                        }
                }
            }
        }
    }
}

private let NT: [String: (String, String, String)] = [
    "wa": ("chat", "WhatsApp message", "Shown on your bike"),
    "missed": ("missed", "Missed call", "Count sent to your bike"),
    "call": ("phone", "Incoming call", "Name shown on your bike"),
    "button": ("hand", "Handlebar button", "Pressed on the bike"),
    "sms": ("mail", "Text message", "Shown on your bike"),
    "reply": ("chat", "Auto-reply sent", "You were riding"),
]

/// What reached the bike, newest first, grouped by day.
private struct Feed: View {
    let log: [LogEvent]
    @Environment(\.w) private var c
    var body: some View {
        if log.isEmpty {
            Txt("No notifications yet.", T.row.with(size: 14.5), c.ink3)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 22).padding(.vertical, 30)
                .card(20)
        } else {
            let today = LocalDay.today()
            let days: [String] = log.map { x in
                let d = LocalDay.of(x.ts)
                return d == today ? "Today" : d == today.minusDays(1) ? "Yesterday" : dShort(x.ts)
            }
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(log.enumerated()), id: \.offset) { i, x in
                    if i == 0 || days[i] != days[i - 1] {
                        Txt(days[i], T.rowSub.with(weight: 600), c.ink3).padding(.horizontal, 4).padding(.top, i == 0 ? 0 : 8)
                    }
                    FeedRow(x: x)
                }
            }
        }
    }
}

private struct FeedRow: View {
    let x: LogEvent
    @Environment(\.w) private var c
    var body: some View {
        let nt = NT[x.kind] ?? NT["call"]!
        // A real iPhone call carries no name, so its line says so.
        let sub = x.kind == "call" && x.name == "Phone call" ? "Shown on your bike" : nt.2
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        HStack(alignment: .top, spacing: 12) {
            IconTile(nt.0, size: 36, radius: 10)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Txt(x.kind == "button" ? "Handlebar" : shortName(x.name), T.body.with(size: 15, weight: 600, lineHeight: 22), c.ink, maxLines: 1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Txt(tShort(x.ts), T.rowSub.with(size: 12.5), c.ink3)
                }
                Txt("\(nt.1) · \(sub)", T.row.with(size: 13.5), c.ink3, maxLines: 1)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(c.card, in: shape)
        .overlay(shape.strokeBorder(c.line, lineWidth: 1))
    }
}

/// Which WhatsApp the Open button starts when the phone has both. Plain whatsapp:// goes to whichever app iOS picks,
/// so each app's own address is tried: the regular app answers to whatsapp-consumer://, Business to whatsapp-smb://
/// (or whatsapp-business://). When iOS can't tell them apart, it falls back to whatsapp://.
@MainActor
enum WhatsAppApp {
    private static let key = "waApp"
    private static func can(_ s: String) -> Bool { URL(string: s).map { UIApplication.shared.canOpenURL($0) } ?? false }
    static var personal: String? { can("whatsapp-consumer://") ? "whatsapp-consumer://" : nil }
    static var business: String? { can("whatsapp-smb://") ? "whatsapp-smb://" : can("whatsapp-business://") ? "whatsapp-business://" : nil }
    /// Both apps found by their own addresses, so the rider can choose.
    static var both: Bool { personal != nil && business != nil }
    /// "personal", "business", or nil before the rider chose.
    static var choice: String? {
        get { UserDefaults.standard.string(forKey: key) }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }

    static func open(_ nav: Shell) {
        if both && choice == nil { nav.openSheet("wa-pick"); return }
        let url = both ? (choice == "business" ? business : personal) : nil
        if let u = URL(string: url ?? "whatsapp://") { UIApplication.shared.open(u) }
    }

    static func pick(_ which: String, _ nav: Shell, open: Bool) {
        choice = which
        nav.close()
        guard open else { return }
        if let u = URL(string: (which == "business" ? business : personal) ?? "whatsapp://") { UIApplication.shared.open(u) }
    }
}

/// Asked once when both WhatsApps are on the phone; Settings can change it later.
struct WhatsAppPickBody: View {
    /// From the Open button (open the app after choosing) or from Settings (only save).
    let thenOpen: Bool
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Gap(8)
            Txt("Which WhatsApp should Waylink open? You can change it later.", T.sheetLead, c.ink2).noteInset()
            Gap(18)
            Btn("WhatsApp", kind: WhatsAppApp.choice == "business" ? .line : .ink, icon: "chat", fill: true) { WhatsAppApp.pick("personal", nav, open: thenOpen) }
            Gap(8)
            Btn("WhatsApp Business", kind: WhatsAppApp.choice == "business" ? .ink : .line, icon: "chat", fill: true) { WhatsAppApp.pick("business", nav, open: thenOpen) }
        }
    }
}
