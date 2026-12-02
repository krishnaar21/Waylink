import SwiftUI
import UIKit
import WaylinkCore

private let NT: [String: (String, String, String)] = [
    "wa": ("message.fill", "WhatsApp message", "Shown on your bike"),
    "missed": ("phone.arrow.down.left.fill", "Missed call", "Count sent to your bike"),
    "call": ("phone.fill", "Incoming call", "Name shown on your bike"),
    "button": ("hand.tap.fill", "Handlebar button", "Pressed on the bike"),
    "sms": ("envelope.fill", "Text message", "Shown on your bike"),
    "reply": ("arrowshape.turn.up.left.fill", "Auto-reply sent", "You were riding"),
]

/// Alerts: what needs you (Status) and what reached the bike (Notifications), then what to show on the bike.
struct AlertsTab: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @State private var tab = "needs"
    @State private var name = "Rohan"

    var body: some View {
        let s = m.s, live = m.live, f = m.fmt()
        let needs = inbox(s, f).filter { $0.icon != "missed" && $0.icon != "chat" }
        let n = s.alerts.missed.count + s.alerts.wa.count
        GScreen("Alerts", subtitle: needs.isEmpty ? "Nothing needs you right now" : "\(plural(needs.count, "thing needs", "things need")) you",
                refresh: { m.pullRefresh(tab: "alerts") }) {
            GChip(text: "\(f.short(Double(s.alerts.sent))) sent", icon: "paperplane.fill")
        } content: {
            GSegment(items: [("needs", needs.isEmpty ? "Status" : "Status · \(needs.count)"),
                             ("recent", n == 0 ? "Notifications" : "Notifications · \(n)")],
                     selection: tab) { t in withAnimation(GK.spring) { tab = t } }
            if tab == "needs" {
                if needs.isEmpty {
                    GEmpty(title: "All clear", text: "Service, papers and fuel show up here when they need you.", icon: "checkmark.seal")
                } else {
                    GGroup {
                        ForEach(Array(needs.enumerated()), id: \.offset) { _, x in
                            let hot = x.tone == "red"
                            NavRow(title: x.title, sub: x.desc, icon: x.icon, tint: hot ? .red : x.tone == "amber" ? .orange : .gray) { nav.openKey(x.go) }
                        }
                    }
                    .transition(.opacity.combined(with: .move(edge: .leading)))
                }
            } else {
                recent(s, live, f).transition(.opacity.combined(with: .move(edge: .trailing)))
            }
        }
    }

    @ViewBuilder private func recent(_ s: AppState, _ live: Live, _ f: Fmt) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            GGroup {
                CountRow27(icon: "missed", tint: .red, label: "Missed calls", n: s.alerts.missed.count, f: f, open: nil) { nav.openSheet("clear:clear-missed") }
                CountRow27(icon: "chat", tint: .green, label: "WhatsApp", n: s.alerts.wa.count, f: f, open: { WhatsAppApp.open(nav) }) { nav.openSheet("clear:clear-wa") }
            }

            GTitle("Recent")
            let log = Array(s.alerts.log.prefix(30))
            if log.isEmpty {
                GEmpty(title: "No notifications yet", text: "Calls and chats that reach your bike are listed here.", icon: "bell.slash")
            } else {
                GGroup(inset: 62) {
                    ForEach(Array(log.enumerated()), id: \.offset) { _, x in
                        let nt = NT[x.kind] ?? NT["call"]!
                        let sub = x.kind == "call" && x.name == "Phone call" ? "Shown on your bike" : nt.2
                        HStack(alignment: .center, spacing: 14) {
                            Image(systemName: nt.0).font(.subheadline.weight(.semibold)).foregroundStyle(.tint)
                                .frame(width: 34, height: 34)
                                .background(Color.accentColor.opacity(0.14), in: Circle())
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text(x.kind == "button" ? "Handlebar" : shortName(x.name)).font(.body.weight(.semibold)).lineLimit(1)
                                    Spacer()
                                    Text(LocalDay.of(x.ts) == LocalDay.today() ? tShort(x.ts) : dShort(x.ts)).font(.footnote).foregroundStyle(.secondary)
                                }
                                Text("\(nt.1) · \(sub)").font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        .padding(.horizontal, 14).padding(.vertical, 11)
                        .accessibilityElement(children: .combine)
                    }
                }
            }

            if !s.vehicle.display {
                GPanel {
                    Text("\(vehicleTitle(s)) has no Bluetooth display, so calls, chats and the handlebar button stay on the phone. Turn it on in Garage if your bike has one.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            } else {
                let a = s.settings.alerts
                GTitle("Show on the bike") { InfoButton { nav.help("showbike") } }
                GGroup {
                    ToggleRow(title: "Phone calls", sub: Platform.caps.callerNames ? "Caller name and missed calls" : "Ringing and missed calls", icon: "phone", tint: .green, on: a.calls) { m.toggleAlert("calls") }
                    if Platform.caps.readMessages {
                        ToggleRow(title: "WhatsApp calls", sub: "Caller name while ringing", icon: "waCall", tint: .green, on: a.waCalls) { m.toggleAlert("waCalls") }
                        ToggleRow(title: "WhatsApp messages", sub: "Sender name and count", icon: "chat", tint: .green, on: a.waMsgs) { m.toggleAlert("waMsgs") }
                        ToggleRow(title: "Text messages", sub: "Sender name, never the text", icon: "mail", tint: .blue, on: a.sms) { m.toggleAlert("sms") }
                    }
                }
                if !Platform.caps.readMessages {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("On iPhone your bike shows “Phone call”, not the caller’s name: iPhone keeps callers private from apps. WhatsApp and text alerts stay on the phone too.")
                        Button("About caller names") { nav.openSheet("ios-callers") }.font(.footnote.weight(.semibold))
                    }
                    .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 4)
                }
                GTitle("Handlebar button")
                GGroup {
                    NavRow(title: s.model.connect?.button ?? "Mode (M) button", sub: "Answers and declines calls", icon: "hand", tint: .indigo) { nav.openSheet("handlebar") }
                }
                GTitle("Test the display") {
                    GChip(text: live.link == .connected ? "Linked" : "Not linked", tint: live.link == .connected ? .green : nil)
                }
                GPanel {
                    VStack(spacing: 12) {
                        HStack(spacing: 10) {
                            Image(systemName: "person.fill").foregroundStyle(.secondary)
                            TextField("Name", text: $name)
                                .onChange(of: name) { _, v in if v.count > 32 { name = String(v.prefix(32)) } }
                        }
                        .padding(.horizontal, 14).frame(minHeight: 46)
                        .background(Color.primary.opacity(0.06), in: Capsule())
                        HStack(spacing: 8) {
                            GButton(title: "Ring", icon: "phone.fill", kind: .secondary, full: true, small: true) { m.relay("ring", name) }
                            GButton(title: "Missed", icon: "phone.arrow.down.left", kind: .secondary, full: true, small: true) { m.relay("missed", name) }
                            GButton(title: "Chat", icon: "message.fill", kind: .secondary, full: true, small: true) { m.relay("wa", name) }
                        }
                    }
                }
            }
        }
    }
}

private struct CountRow27: View {
    let icon: String
    let tint: Color
    let label: String
    let n: Int
    let f: Fmt
    let open: (() -> Void)?
    let clear: () -> Void
    var body: some View {
        GRowBody(title: label, sub: n > 0 ? "\(f.short(Double(n))) on your bike" : "None waiting", icon: icon, tint: tint) {
            if n > 0 { GButton(title: "Clear", kind: .secondary, small: true, action: clear) }
            if let open { GCircle(icon: "arrow.up.forward.app", label: "Open WhatsApp", size: 36, action: open) }
        }
    }
}
