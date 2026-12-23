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
        default: title = known ? "Not connected" : "Not paired"
        }
        return SheetSpec(title, "Bluetooth · \(vehicleTitle(s))") { BikeSheetBody() }
    case "bike-more":
        // The rarely used tools, out of the main sheet (Krishna, 12-20).
        return SheetSpec("More", "Bluetooth") {
            Gap(12)
            ListCard(rows: true) {
                if !live.simulated || live.link != .connected {
                    ListRow("Use the simulated bike", desc: "Try Waylink without the bike", icon: "sparkles", chevron: false) { x.m.simOn(); x.nav.close() }
                    Hairline()
                }
                ListRow("Connection log", icon: "list") { x.nav.open("log") }
            }
        }
    case "bike-forget":
        return SheetSpec("Forget this bike?", "Bluetooth") {
            Gap(12)
            Lead("Waylink unlinks \(s.vehicle.bike.name ?? "your bike") and stops reconnecting to it. You can pair it again any time.")
            Gap(24)
            Btn("Forget bike", kind: .danger, fill: true) { x.m.forgetBike(); x.nav.close() }
            Gap(8)
            Btn("Keep it", kind: .soft, fill: true) { x.nav.back() }
        }
    case "pick", "pick-all":
        return SheetSpec("Pair a bike", "Bluetooth", minHeight: SheetSpec.listHeight) { PickBody(all: key == "pick-all") }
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
            case .reconnecting: return "Bike went quiet. Switch on the ignition to reconnect."
            default:
                if !m.btSupported { return "No Bluetooth LE here. Try the simulated bike." }
                // Paired before: say so, and lead with Reconnect, not "Pair a bike" (Krishna, 12-13: mixed labels).
                if known { return "Paired with \(s.vehicle.bike.name ?? "your bike"). Switch on the ignition, then reconnect." }
                return "Switch on the ignition, then pick your bike."
            }
        }()
        VStack(alignment: .leading, spacing: 0) {
            Gap(12)
            Txt(lead, T.sheetLead, c.ink2).noteInset()
            Gap(20)
            // One main button; everything else is a quieter row (Krishna, 12-13: every button looked the same).
            switch st {
            case .connected:
                Btn("Disconnect", kind: .line, fill: true) { m.disconnect(); nav.close() }
            case .connecting, .scanning, .reconnecting:
                Btn(st == .connecting ? "Cancel" : "Stop", kind: .line, fill: true) { m.disconnect() }
            default:
                if m.btSupported {
                    if known { Btn("Reconnect", icon: "bt", fill: true) { m.reconnect(); nav.close() } }
                    else { Btn("Pair a bike", icon: "bt", fill: true) { nav.open("pick") } }
                }
            }
            Gap(20)
            ListCard(rows: true) {
                if known && m.btSupported && st == .idle {
                    ListRow("Pair another bike", icon: "bt") { nav.open("pick") }
                    Hairline()
                }
                // The simulated bike and the connection log sit behind More (Krishna, 12-20).
                ListRow("More", icon: "more") { nav.open("bike-more") }
                if known || live.simulated {
                    Hairline()
                    // Forgetting asks first (Krishna, 12-20).
                    ListRow("Forget this bike", icon: "trash", danger: true, chevron: false) { nav.open("bike-forget") }
                }
            }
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
                Txt("Bluetooth is used only to find your bike.", T.sheetLead, c.ink2).noteInset()
                Gap(20)
                Btn("Open iPhone Settings", icon: "bt", fill: true) { Perms.openAppSettings() }
            } else if started && !m.btEnabled && !scanning {
                Txt("Bluetooth is off. Switch it on in Control Centre to look for your bike.", T.sheetLead, c.ink2).noteInset()
                Gap(20)
                Btn("Search again", icon: "btSearch", fill: true) { m.pair(all) }
            } else {
                // r35: a scan card with a soft pulse, the devices in a titled card, then the simulated bike.
                ScanCard(scanning: scanning, all: all, none: live.found.isEmpty)
                if !live.found.isEmpty {
                    Gap(20)
                    ListCard(flat: true, title: "Nearby devices") {
                        ForEach(Array(live.found.enumerated()), id: \.element.id) { i, b in
                            if i > 0 { Hairline() }
                            ListRow(b.name, desc: signal(b.rssi), icon: "bt", onClick: { m.connectTo(b); nav.close() }) { EmptyView() }
                        }
                    }
                }
                Gap(20)
                ListCard(flat: true, rows: true) {
                    ListRow("Use the simulated bike", desc: "Try Waylink without the bike", icon: "bolt") { m.simOn(); nav.close() }
                }
                if !scanning {
                    Gap(12)
                    Btn("Search again", kind: .soft, icon: "btSearch", fill: true) { m.pair(all) }
                }
            }
        }
        .onAppear { guard !started else { return }; started = true; m.pair(all) }
        .onDisappear { if m.live.link == .scanning { m.stopScan() } }
    }

    private func signal(_ rssi: Int) -> String { rssi >= -60 ? "Strong signal" : rssi >= -75 ? "Good signal" : "Weak signal" }
}

/// .scan: an icon tile that breathes while looking, then what to do.
private struct ScanCard: View {
    let scanning: Bool
    let all: Bool
    let none: Bool
    @Environment(\.w) private var c
    @State private var pulse = false
    var body: some View {
        HStack(spacing: 14) {
            // The same 44 tile as every other row (Krishna, 12-19: the big circle made it look oversized); it breathes
            // while looking.
            IconTile(scanning ? "btSearch" : "bt", size: Tile.size, radius: Tile.radius, iconSize: Tile.icon, bg: c.inkA(scanning && pulse ? 0.11 : 0.06), tint: c.ink2)
            VStack(alignment: .leading, spacing: 1) {
                Txt(scanning ? "Looking for bikes…" : none ? "No bike found" : "Done looking", T.body.with(size: 15.5, weight: 600, lineHeight: 21), c.ink, maxLines: 1)
                Txt(scanning ? (all ? "All nearby devices. Up to 15 seconds." : "Switch on the ignition. Up to 15 seconds.") : "Ignition on? Then search again.",
                    T.row.with(size: 13, lineHeight: 18), c.ink3, maxLines: 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(16)
        .onAppear {
            guard !Motion.still else { return }
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { pulse = true }
        }
    }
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
