import Foundation
import UIKit
import UserNotifications
import WaylinkCore

/// Keeps a recording ride safe when the app goes away (Krishna, 12-21). iOS gives apps no way to stop or warn on a
/// swipe-away from the app switcher, so instead: the ride is saved to the phone as it goes, a closed app leaves a
/// notification saying the ride is paused, and the next launch picks the ride up again. A reminder comes after an
/// hour of recording, and a ride ends and is saved by itself after 3 hours.
enum RideKeeper {
    static let limit: TimeInterval = 3 * 60 * 60
    private static let key = "ride-in-progress"
    private static let navKey = "route-in-progress"

    /// Where a Waylink route was going, so it can carry on after the app was closed.
    struct Route: Codable { var lat: Double; var lng: Double; var name: String; var at: Int }

    static func saveRoute(lat: Double, lng: Double, name: String) {
        if let d = try? JSONEncoder().encode(Route(lat: lat, lng: lng, name: name, at: nowMs())) { UserDefaults.standard.set(d, forKey: navKey) }
        // The "Waylink stopped" notice needs notifications: ask once if the rider hasn't been asked.
        let c = UNUserNotificationCenter.current()
        c.getNotificationSettings { st in if st.authorizationStatus == .notDetermined { c.requestAuthorization(options: [.alert, .sound]) { _, _ in } } }
    }
    static func loadRoute() -> Route? {
        guard let d = UserDefaults.standard.data(forKey: navKey), let r = try? JSONDecoder().decode(Route.self, from: d) else { return nil }
        return nowMs() - r.at < Int(limit * 1000) ? r : nil
    }
    static func clearRoute() { UserDefaults.standard.removeObject(forKey: navKey) }

    /// The last places ridden to with Waylink, newest first (Krishna, 12-22: shown on Ride before the first ride).
    private static let recentKey = "recent-destinations"
    static func recents() -> [Route] {
        guard let d = UserDefaults.standard.data(forKey: recentKey), let r = try? JSONDecoder().decode([Route].self, from: d) else { return [] }
        return r
    }
    static func addRecent(lat: Double, lng: Double, name: String) {
        let next = [Route(lat: lat, lng: lng, name: name, at: nowMs())] + recents().filter { $0.name.caseInsensitiveCompare(name) != .orderedSame }
        if let d = try? JSONEncoder().encode(Array(next.prefix(5))) { UserDefaults.standard.set(d, forKey: recentKey) }
    }
    /// Erase: the ride and route being kept, and the recent places, go too.
    static func wipe() { for k in [key, navKey, recentKey] { UserDefaults.standard.removeObject(forKey: k) } }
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

    /// A safety fuse (Krishna, 12-22: a swipe-away still ended rides silently). iOS doesn't always say when it ends
    /// the app, so while a ride or route runs, a "paused" notice is set 3 minutes ahead and pushed back every
    /// minute. If Waylink is gone, nothing pushes it back and the notice arrives.
    static func armFuse(recording: Bool) {
        let n = UNMutableNotificationContent()
        n.title = "Waylink stopped"
        n.body = recording ? "Your ride stopped recording. What you rode is kept. Open Waylink to carry on."
            : "Turns to your bike stopped. Open Waylink to carry on to where you were going."
        n.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "ride-closed", content: n, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 180, repeats: false)))
    }
    static func disarmFuse() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["ride-closed"])
    }

    /// The app is being closed mid-ride or mid-route: keep it and say how to carry on.
    static func closing(_ r: Rec?, route: Bool) {
        guard r != nil || route else { return }
        if let r { save(r, now: true) }
        let n = UNMutableNotificationContent()
        n.title = "Your ride is paused"
        n.body = r != nil ? "Waylink was closed, so it stopped recording. Open Waylink to carry on. The ride so far is kept."
            : "Waylink was closed, so the turns stopped. Open Waylink to carry on to where you were going."
        n.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "ride-closed", content: n, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)))
        // iOS gives a moment here: wait briefly so the notification is handed over before the app goes.
        Thread.sleep(forTimeInterval: 0.3)
    }
}
