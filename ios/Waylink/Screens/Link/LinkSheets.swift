import SwiftUI
import WaylinkCore

/// The link sheets: "pair" (the link's state and what to do) and "pick" / "pick-all" (choose a bike from a scan).
@MainActor
func linkSheet(_ key: String, _ x: SheetCtx) -> SheetSpec? {
    let s = x.s, live = x.live
    switch key {
    case "pair":
        let known = s.vehicle.bike.id != nil
        let title: String
        switch live.link {
        case .connected: title = "Connected"
        case .connecting: title = "Connecting"
        case .scanning, .reconnecting: title = "Searching"
        default: title = known ? "Paired" : "Not paired"
        }
        return SheetSpec(title, "Bluetooth · \(vehicleTitle(s))") { BikeSheetBody() }
    case "pick", "pick-all":
        return SheetSpec("Choose your bike", "Bluetooth") { PickBody(all: key == "pick-all") }
    default: return nil
    }
}

private struct BikeSheetBody: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c

    var body: some View {
        let s = m.s, live = m.live, f = m.fmt()
        let known = s.vehicle.bike.id != nil
        let st = live.link
        let lead: String = {
            switch st {
            case .connected:
                let name = live.simulated ? "Simulated cluster" : (live.linkName ?? s.vehicle.bike.name ?? "Bike cluster")
                return "\(name). \(f.num(Double(live.frameCount))) frames sent. Status every 5 s, turns every 0.8 s."
            case .connecting: return "Linking with \(live.linkName ?? s.vehicle.bike.name ?? "your bike"). Keep the ignition on."
            case .reconnecting: return "The bike went quiet. Waylink keeps trying, so switch on the ignition and it links by itself."
            default:
                if !m.btSupported { return "This phone has no Bluetooth LE. Try the simulated bike to see how it works." }
                return "Switch on the ignition first, so the display is awake. Then pick your bike from the list."
            }
        }()
        VStack(alignment: .leading, spacing: 0) {
            Gap(12)
            Txt(lead, T.sheetLead, c.ink2)
            Gap(24)
            VStack(spacing: 8) {
                switch st {
                case .connected:
                    Btn("Disconnect", kind: .line, fill: true) { m.disconnect(); nav.close() }
                case .connecting, .scanning, .reconnecting:
                    Btn(st == .connecting ? "Cancel" : "Stop", kind: .line, fill: true) { m.disconnect() }
                default:
                    if m.btSupported {
                        Btn("Pair a bike", icon: "bt", fill: true) { nav.open("pick") }
                        if known { Btn("Reconnect", kind: .line, fill: true) { m.reconnect(); nav.close() } }
                    }
                }
                if !live.simulated || st != .connected {
                    Btn("Use the simulated bike", kind: .line, fill: true) { m.simOn(); nav.close() }
                }
                if known || live.simulated {
                    Btn("Forget this bike", kind: .danger, fill: true) { m.forgetBike(); nav.close() }
                }
            }
            Gap(20)
            Hairline()
            HStack {
                Txt("Connection log", T.body.with(size: 16, weight: 500), c.ink).frame(maxWidth: .infinity, alignment: .leading)
                Ic("chev", size: 16, tint: c.ink3)
            }
            .padding(.vertical, 16)
            .contentShape(Rectangle())
            .pressable(label: "Connection log", scale: 1) { nav.open("log") }
        }
    }
}

/// iOS's take on the browser's Bluetooth chooser: the first scan asks for Bluetooth, then lists what answers in 15 s.
private struct PickBody: View {
    let all: Bool
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    @State private var started = false

    var body: some View {
        let live = m.live
        let scanning = live.link == .scanning
        VStack(alignment: .leading, spacing: 0) {
            Gap(12)
            if m.btDenied {
                Txt("Waylink needs Bluetooth to find your bike. Nothing else is looked at, and your location is never used for this.", T.sheetLead, c.ink2)
                Gap(20)
                Btn("Open iPhone Settings", icon: "bt", fill: true) { Perms.openAppSettings() }
            } else if started && !m.btEnabled && !scanning {
                Txt("Bluetooth is off. Switch it on in Control Centre to look for your bike.", T.sheetLead, c.ink2)
                Gap(20)
                Btn("Search again", icon: "btSearch", fill: true) { m.pair(all) }
            } else {
                Txt(all ? "Every Bluetooth device nearby. Your bike's cluster may show under a short code." : "Switch on the ignition, so the display is awake. Bikes appear here as they answer.", T.sheetLead, c.ink2)
                Gap(16)
                ListCard(flat: true) {
                    ForEach(Array(live.found.enumerated()), id: \.element.id) { i, b in
                        if i > 0 { Hairline(start: 66) }
                        ListRow(b.name, desc: signal(b.rssi), icon: "bt", onClick: { m.connectTo(b); nav.close() }) { EmptyView() }
                    }
                    if !live.found.isEmpty && scanning { Hairline(start: 66) }
                    if scanning { SearchingRow() }
                    else if live.found.isEmpty { ListRow("No bike found", desc: "Ignition on? Then search again.", icon: "btSearch", chevron: false) { EmptyView() } }
                }
                Gap(20)
                if !scanning { Btn("Search again", icon: "btSearch", fill: true) { m.pair(all) } }
            }
        }
        .onAppear { guard !started else { return }; started = true; m.pair(all) }
        .onDisappear { if m.live.link == .scanning { m.stopScan() } }
    }

    private func signal(_ rssi: Int) -> String { rssi >= -60 ? "Strong signal" : rssi >= -75 ? "Good signal" : "Weak signal" }
}

private struct SearchingRow: View {
    @Environment(\.w) private var c
    @State private var dim = false
    var body: some View {
        ListRow("Looking for bikes…", desc: "Up to 15 seconds", icon: "btSearch", chevron: false) {
            Txt("●", T.rowSub, c.accent).opacity(dim ? 0.35 : 1).padding(.leading, 8)
        }
        .onAppear {
            guard !Motion.still else { return }
            withAnimation(.linear(duration: 0.7).repeatForever(autoreverses: true)) { dim = true }
        }
    }
}
