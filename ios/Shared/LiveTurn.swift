import ActivityKit
import SwiftUI

/// The live turn on the lock screen and in the Dynamic Island while Waylink guides a ride, like Google Maps.
/// The app sends ready-made words so the widget needs none of the app's code.
struct LiveTurnAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// Arrow shape from Maneuver.glyph ("left", "roundabout-right", "destination"…).
        var glyph: String
        var exit: Int
        /// Distance to the turn as the bike shows it: "340" + "m", or "1.4" + "km".
        var dist: String
        var unit: String
        /// "Turn left onto" in grey, then the road ("7th Cross Road") in full white.
        var lead: String
        var road: String
        var arrive: Date
        /// Distance still to ride, "12 km".
        var left: String
        /// Stopped for a moment: the turn stays, distances wait.
        var paused: Bool
        /// Turns are going to the bike's display.
        var bike: Bool
    }
    /// Where the ride goes ("Nandi Hills").
    var dest: String
}

/// The lock screen banner: arrow, distance, the road, and when you'll arrive.
struct LiveTurnCard: View {
    let s: LiveTurnAttributes.ContentState
    let dest: String

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            PlainTurnArrow(glyph: s.glyph, exit: s.exit, color: .white, sw: 11)
                .frame(width: 52, height: 64)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(s.dist).font(.system(size: 34, weight: .bold, design: .rounded)).monospacedDigit()
                    Text(s.unit).font(.system(size: 17, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.7))
                }
                if !s.lead.isEmpty { Text(s.lead).font(.system(size: 14)).foregroundStyle(.white.opacity(0.7)).lineLimit(1) }
                if !s.road.isEmpty { Text(s.road).font(.system(size: 17, weight: .semibold)).lineLimit(1) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 3) {
                Text(s.arrive, style: .time).font(.system(size: 17, weight: .semibold)).monospacedDigit()
                Text(s.left).font(.system(size: 13)).foregroundStyle(.white.opacity(0.7))
                Text(s.paused ? "Paused" : s.bike ? "On bike" : "Phone only")
                    .font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.6))
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 18).padding(.vertical, 14)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(s.lead) \(s.road), in \(s.dist) \(s.unit == "m" ? "metres" : "kilometres"). \(s.left) to \(dest).")
    }
}

/// The background behind the lock screen banner: near black, so the white arrow and distance read at a glance.
let liveTurnTint = Color(red: 0.07, green: 0.07, blue: 0.08)
