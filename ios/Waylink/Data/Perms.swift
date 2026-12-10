import CoreBluetooth
import CoreLocation
import Foundation
import Network
import UIKit
import UserNotifications
import WaylinkCore

/// A permission the app asks for, with why, whether it's given and whether the app needs it (Android Perms).
struct Perm: Identifiable { let key, title, desc, icon: String; let ok, required: Bool; var id: String { key } }

/// Phone permissions and connectivity, as the Android Perms object and attentionOf().
@MainActor
enum Perms {
    /// Notification permission, read on launch and each time the app comes back.
    static var notify: UNAuthorizationStatus = .notDetermined
    static var online = true
    private static var monitor: NWPathMonitor?

    static func refresh(_ then: (() -> Void)? = nil) {
        if monitor == nil {
            let m = NWPathMonitor()
            m.pathUpdateHandler = { p in DispatchQueue.main.async { online = p.status == .satisfied } }
            m.start(queue: .global(qos: .utility))
            monitor = m
        }
        UNUserNotificationCenter.current().getNotificationSettings { st in
            DispatchQueue.main.async { notify = st.authorizationStatus; then?() }
        }
    }

    static func list(_ s: AppState, _ m: AppModel) -> [Perm] {
        var out: [Perm] = []
        out.append(Perm(key: "location", title: "Location", desc: "Records your rides, saves where you parked and shows the weather where you are", icon: "pin", ok: Location.shared.allowed, required: true))
        out.append(Perm(key: "nearby", title: "Bluetooth", desc: "Finds your bike so turns and calls reach its display", icon: "bt", ok: CBCentralManager.authorization == .allowedAlways, required: true))
        out.append(Perm(key: "notify", title: "Notifications", desc: "Reminds you when service, papers or fuel are due", icon: "bell",
                        ok: notify == .authorized || notify == .provisional, required: s.settings.reminders))
        return out
    }

    static func needed(_ s: AppState, _ m: AppModel) -> Int { list(s, m).filter { $0.required && !$0.ok }.count }

    static func openAppSettings() {
        if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
    }
}

struct Attention: Equatable { let text, key: String }

@MainActor
func attentionOf(_ s: AppState, _ live: Live, _ m: AppModel) -> Attention? {
    if !live.simulated && s.vehicle.bike.id != nil && CBCentralManager.authorization == .allowedAlways && m.btSupported && !m.btEnabled { return Attention(text: "Bluetooth is off", key: "pair") }
    let need = Perms.needed(s, m)
    if need > 0 { return Attention(text: need == 1 ? "1 permission needed" : "\(need) permissions needed", key: "perms") }
    if !Perms.online { return Attention(text: "Offline · weather and search wait", key: "") }
    return nil
}
