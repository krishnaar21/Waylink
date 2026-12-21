import Foundation
import UIKit
import UserNotifications

/// Keeps a recording ride safe when the app goes away (Krishna, 12-21). iOS gives apps no way to stop or warn on a
/// swipe-away from the app switcher, so instead: the ride is saved to the phone as it goes, a closed app leaves a
/// notification saying the ride is paused, and the next launch picks the ride up again. A reminder comes after an
/// hour of recording, and a ride ends and is saved by itself after 3 hours.
enum RideKeeper {
    static let limit: TimeInterval = 3 * 60 * 60
    private static let key = "ride-in-progress"
    private static let remindId = "ride-hour"
    private static var lastSave = Date.distantPast

    struct Saved: Codable { var start: Int; var km: Double; var top: Int; var pts: [[Double]]; var auto: Bool }

    /// Called as the ride moves; writes at most every 15 s unless [now].
    static func save(_ r: Rec, now: Bool = false) {
        guard now || Date().timeIntervalSince(lastSave) > 15 else { return }
        lastSave = Date()
        let s = Saved(start: r.start, km: r.km, top: r.top, pts: r.pts, auto: r.auto)
        if let d = try? JSONEncoder().encode(s) { UserDefaults.standard.set(d, forKey: key) }
    }

    static func load() -> Saved? {
        guard let d = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(Saved.self, from: d)
    }

    static func clear() { UserDefaults.standard.removeObject(forKey: key) }

    /// Ride started: a reminder in an hour, asking for notifications first if the rider hasn't been asked.
    static func started(at ms: Int) {
        let c = UNUserNotificationCenter.current()
        c.getNotificationSettings { st in
            let go = {
                let n = UNMutableNotificationContent()
                n.title = "Still riding?"
                n.body = "Waylink has been recording your ride for an hour. Stop it in the app when you’re done."
                n.sound = .default
                let fire = max(60, Date(timeIntervalSince1970: Double(ms) / 1000 + 3600).timeIntervalSinceNow)
                c.add(UNNotificationRequest(identifier: remindId, content: n, trigger: UNTimeIntervalNotificationTrigger(timeInterval: fire, repeats: false)))
            }
            switch st.authorizationStatus {
            case .authorized, .provisional, .ephemeral: go()
            case .notDetermined: c.requestAuthorization(options: [.alert, .sound]) { ok, _ in if ok { go() } }
            default: break
            }
        }
    }

    static func stopped() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [remindId])
        clear()
    }

    /// The app is being closed mid-ride: keep the ride and say how to carry on.
    static func closing(_ r: Rec?) {
        guard let r else { return }
        save(r, now: true)
        let n = UNMutableNotificationContent()
        n.title = "Your ride is paused"
        n.body = "Waylink was closed, so it stopped recording. Open Waylink to carry on. The ride so far is kept."
        n.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "ride-closed", content: n, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)))
        // iOS gives a moment here: wait briefly so the notification is handed over before the app goes.
        Thread.sleep(forTimeInterval: 0.3)
    }
}
