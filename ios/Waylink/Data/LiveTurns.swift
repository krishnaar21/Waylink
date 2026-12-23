import ActivityKit
import Foundation
import UIKit
import WaylinkCore

/// Keeps the lock screen's live turn (a Live Activity) in step with the ride. Started when a guided ride starts (the
/// app is open then, as iOS requires), updated from the background as the turn or its distance changes, ended on arrival.
@MainActor
final class LiveTurns {
    private var activity: Activity<LiveTurnAttributes>?
    private var last: LiveTurnAttributes.ContentState?
    private var lastAt = Date.distantPast
    /// The route's length when the live turn started, for the progress line.
    private var startTotal: Double = 0
    /// An arrived live turn left up for a minute; later clean-ups leave it alone.
    private var arrivedId: String?
    private(set) var note = ""

    /// Off in Settings > Notifications > Waylink > Live Activities, or never offered on this phone.
    var allowed: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    init() {
        // A live turn left from a run of the app that was closed mid-ride goes at launch: no ride is guiding yet.
        for a in Activity<LiveTurnAttributes>.activities { Task { await a.end(nil, dismissalPolicy: .immediate) } }
        // Swiping Waylink away from the app switcher ends the live turn too, so the Dynamic Island doesn't keep
        // showing a ride nobody is guiding (Krishna, 12-21). iOS gives a moment here, so wait for the end briefly.
        NotificationCenter.default.addObserver(forName: UIApplication.willTerminateNotification, object: nil, queue: nil) { _ in
            LiveTurns.endAllNow()
        }
    }

    /// Ends every live turn before returning, waiting at most 2 s. For the app's last moments only.
    nonisolated static func endAllNow() {
        let done = DispatchSemaphore(value: 0)
        Task.detached {
            for a in Activity<LiveTurnAttributes>.activities { await a.end(nil, dismissalPolicy: .immediate) }
            done.signal()
        }
        _ = done.wait(timeout: .now() + 2)
    }

    func sync(_ nav: Nav?, dest: String, bike: Bool, paused: Bool) {
        guard let nav, ["apple", "rehearse"].contains(nav.mode) else { end(); return }
        let st = state(nav, bike: bike, paused: paused)
        if activity == nil || activity?.activityState == .ended || activity?.activityState == .dismissed {
            start(st, dest: dest)
            return
        }
        // A new turn or a paused/linked change goes at once; the distance at most every 2 s, and only when it reads
        // differently, so the lock screen stays calm and the battery isn't spent redrawing the same "340 m".
        guard st != last else { return }
        let urgent = st.glyph != last?.glyph || st.road != last?.road || st.paused != last?.paused || st.bike != last?.bike
        if !urgent && Date().timeIntervalSince(lastAt) < 2 { return }
        last = st; lastAt = Date()
        let a = activity
        Task { await a?.update(ActivityContent(state: st, staleDate: Date().addingTimeInterval(120))) }
    }

    private func start(_ st: LiveTurnAttributes.ContentState, dest: String) {
        guard allowed else { note = "Live Activities are off for Waylink"; return }
        // One live turn at a time: an old one from a ride that ended oddly goes first.
        for a in Activity<LiveTurnAttributes>.activities { Task { await a.end(nil, dismissalPolicy: .immediate) } }
        startTotal = 0
        do {
            activity = try Activity.request(attributes: LiveTurnAttributes(dest: dest.take(40)),
                                            content: ActivityContent(state: st, staleDate: Date().addingTimeInterval(120)))
            last = st; lastAt = Date(); note = ""
        } catch {
            // Not in the foreground, or iOS said no: the ride still guides on the phone and the bike.
            note = "Couldn’t show the live turn: \(error.localizedDescription)"
        }
    }

    func end() {
        // Arrived (like a delivery app's "Delivered"): the island shows it for a minute, then it goes by itself.
        if let a = activity, var st = last, st.glyph == "destination" || st.progress > 0.97 {
            st.arrived = true; st.progress = 1; st.paused = false
            arrivedId = a.id
            let done = st
            Task { await a.end(ActivityContent(state: done, staleDate: nil), dismissalPolicy: .after(Date().addingTimeInterval(60))) }
        }
        activity = nil; last = nil; startTotal = 0
        // Every other one, not just ours: a live turn from an earlier run of the app must not linger.
        for a in Activity<LiveTurnAttributes>.activities where a.id != arrivedId { Task { await a.end(nil, dismissalPolicy: .immediate) } }
    }

    private func state(_ n: Nav, bike: Bool, paused: Bool) -> LiveTurnAttributes.ContentState {
        let m = Maneuvers.of(n.maneuver)
        let (d, u) = distText(n.stepMeters)
        let p = ShortTurn.parts(n.say, maneuver: n.maneuver, exit: n.exit)
        let (ld, lu) = distText(n.totalMeters)
        let total = Double(n.totalMeters)
        if total > startTotal { startTotal = total }
        let progress = startTotal > 0 ? min(1, max(0, 1 - total / startTotal)) : 0
        return .init(glyph: m.glyph, exit: n.exit, dist: d, unit: u, lead: p.name.isEmpty ? "" : p.lead, road: p.name.isEmpty ? p.lead : p.name,
                     arrive: Date(timeIntervalSince1970: Double(n.eta) / 1000), left: "\(ld) \(lu)", paused: paused, bike: bike, progress: progress)
    }
}
