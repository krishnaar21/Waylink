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
        List {
            Section {
                Picker("Show", selection: $tab) {
                    Text(needs.isEmpty ? "Status" : "Status (\(needs.count))").tag("needs")
                    let n = s.alerts.missed.count + s.alerts.wa.count
                    Text(n == 0 ? "Notifications" : "Notifications (\(n))").tag("recent")
                }
                .pickerStyle(.segmented)
                .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            }
            if tab == "needs" {
                Section {
                    if needs.isEmpty {
                        ContentUnavailableView("All clear", systemImage: "checkmark.seal",
                                               description: Text("Service, papers and fuel show up here when they need you."))
                    } else {
                        ForEach(Array(needs.enumerated()), id: \.offset) { _, x in
                            let hot = x.tone == "red"
                            NavRow(title: x.title, sub: x.desc, icon: x.icon, tint: hot ? .red : x.tone == "amber" ? .orange : .gray) { nav.openKey(x.go) }
                        }
                    }
                }
            } else {
                recent(s, live, f)
            }
        }
        .listStyle(.insetGrouped)
        .animation(.snappy, value: tab)
        .refreshable { m.pullRefresh(tab: "alerts") }
        .navigationTitle("Alerts")
        .navigationSubtitle(needs.isEmpty ? "Nothing needs you right now" : "\(plural(needs.count, "thing needs", "things need")) you")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Text("\(f.short(Double(s.alerts.sent))) sent").font(.footnote).foregroundStyle(.secondary).fixedSize()
            }
            .sharedBackgroundVisibility(.hidden)
        }
    }

    @ViewBuilder private func recent(_ s: AppState, _ live: Live, _ f: Fmt) -> some View {
        Section {
            CountRow27(icon: "phone.arrow.down.left.fill", tint: .red, label: "Missed calls", n: s.alerts.missed.count, f: f, open: nil) { nav.openSheet("clear:clear-missed") }
            CountRow27(icon: "message.fill", tint: .green, label: "WhatsApp", n: s.alerts.wa.count, f: f, open: { WhatsAppApp.open(nav) }) { nav.openSheet("clear:clear-wa") }
        }
        Section {
            let log = Array(s.alerts.log.prefix(30))
            if log.isEmpty {
                Text("No notifications yet.").foregroundStyle(.secondary)
            } else {
                ForEach(Array(log.enumerated()), id: \.offset) { _, x in
                    let nt = NT[x.kind] ?? NT["call"]!
                    let sub = x.kind == "call" && x.name == "Phone call" ? "Shown on your bike" : nt.2
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: nt.0).foregroundStyle(.tint).frame(width: 24).padding(.top, 2)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(x.kind == "button" ? "Handlebar" : shortName(x.name)).font(.body.weight(.semibold)).lineLimit(1)
                                Spacer()
                                Text(LocalDay.of(x.ts) == LocalDay.today() ? tShort(x.ts) : dShort(x.ts)).font(.footnote).foregroundStyle(.secondary)
                            }
                            Text("\(nt.1) · \(sub)").font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        } header: { Header27("Recent") }

        if !s.vehicle.display {
            Section {
                Text("\(vehicleTitle(s)) has no Bluetooth display, so calls, chats and the handlebar button stay on the phone. Turn it on in Garage if your bike has one.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        } else {
            let a = s.settings.alerts
            Section {
                ToggleRow(title: "Phone calls", sub: Platform.caps.callerNames ? "Caller name and missed calls" : "Ringing and missed calls", icon: "phone", tint: .green, on: a.calls) { m.toggleAlert("calls") }
                if Platform.caps.readMessages {
                    ToggleRow(title: "WhatsApp calls", sub: "Caller name while ringing", icon: "waCall", tint: .green, on: a.waCalls) { m.toggleAlert("waCalls") }
                    ToggleRow(title: "WhatsApp messages", sub: "Sender name and count", icon: "chat", tint: .green, on: a.waMsgs) { m.toggleAlert("waMsgs") }
                    ToggleRow(title: "Text messages", sub: "Sender name, never the text", icon: "mail", tint: .blue, on: a.sms) { m.toggleAlert("sms") }
                }
            } header: {
                Header27("Show on the bike", trailing: AnyView(Button("About", systemImage: "info.circle") { nav.help("showbike") }.labelStyle(.iconOnly)))
            } footer: {
                if !Platform.caps.readMessages {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("On iPhone your bike shows “Phone call”, not the caller’s name: iPhone keeps callers private from apps. WhatsApp and text alerts stay on the phone too.")
                        Button("About caller names") { nav.openSheet("ios-callers") }.font(.footnote.weight(.semibold))
                    }
                }
            }
            Section {
                NavRow(title: s.model.connect?.button ?? "Mode (M) button", sub: "Answers and declines calls", icon: "hand", tint: .indigo) { nav.openSheet("handlebar") }
            } header: { Header27("Handlebar button") }
            Section {
                TextField("Name", text: $name)
                    .onChange(of: name) { _, v in if v.count > 32 { name = String(v.prefix(32)) } }
                HStack {
                    Button("Ring") { m.relay("ring", name) }.frame(maxWidth: .infinity)
                    Button("Missed") { m.relay("missed", name) }.frame(maxWidth: .infinity)
                    Button("Chat") { m.relay("wa", name) }.frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
            } header: {
                Header27("Test the display", trailing: AnyView(Text(live.link == .connected ? "Linked" : "Not linked").foregroundStyle(.secondary)))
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
        HStack(spacing: 14) {
            Image(systemName: icon).foregroundStyle(.white).font(.subheadline.weight(.semibold))
                .frame(width: 30, height: 30).background(tint.gradient, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                Text(n > 0 ? "\(f.short(Double(n))) on your bike" : "None waiting").font(.footnote).foregroundStyle(.secondary)
            }
            Spacer()
            if n > 0 { Button("Clear", action: clear).buttonStyle(.borderless) }
            if let open {
                Button("Open WhatsApp", systemImage: "arrow.up.forward.app", action: open).labelStyle(.iconOnly).buttonStyle(.glass)
            }
        }
    }
}
