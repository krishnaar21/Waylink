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
        /// How much of the route is done, 0 to 1, for the progress line (like the delivery apps' tracker).
        var progress: Double = 0
        /// The ride reached its destination: the last state stays a short while, then goes by itself.
        var arrived: Bool = false
    }
    /// Where the ride goes ("Nandi Hills").
    var dest: String
}

/// The lock screen banner: arrow, distance and road, the arrival time, then the route's progress line.
struct LiveTurnCard: View {
    let s: LiveTurnAttributes.ContentState
    let dest: String
    var stale = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 14) {
                Group {
                    if s.arrived { Image(systemName: "checkmark.circle.fill").font(.system(size: 44)).foregroundStyle(liveTurnGreen) }
                    else { PlainTurnArrow(glyph: s.glyph, exit: s.exit, color: liveTurnGreen, sw: 11) }
                }
                .frame(width: 52, height: 60)
                VStack(alignment: .leading, spacing: 2) {
                    if s.arrived {
                        Text("You’ve arrived").font(.system(size: 26, weight: .bold, design: .rounded))
                        Text(dest).font(.system(size: 15)).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                    } else {
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text(s.dist).font(.system(size: 34, weight: .bold, design: .rounded)).monospacedDigit()
                            Text(s.unit).font(.system(size: 17, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.7))
                        }
                        if !s.lead.isEmpty { Text(s.lead).font(.system(size: 14)).foregroundStyle(.white.opacity(0.7)).lineLimit(1) }
                        if !s.road.isEmpty { Text(s.road).font(.system(size: 17, weight: .semibold)).lineLimit(1) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !s.arrived {
                    VStack(alignment: .trailing, spacing: 3) {
                        Text(s.arrive, style: .time).font(.system(size: 17, weight: .semibold)).monospacedDigit()
                        Text("arrival").font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
                        Text(s.bike ? "On bike" : "Phone only").font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.6))
                    }
                }
            }
            // The tracker line from the delivery apps: how far along, what's left.
            VStack(alignment: .leading, spacing: 10) {
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.18))
                        Capsule().fill(liveTurnGreen).frame(width: g.size.width * max(0.04, min(1, s.progress)))
                    }
                }
                .frame(height: 6)
                HStack {
                    Text("Waylink · \(dest)").lineLimit(1)
                    Spacer(minLength: 8)
                    Text(s.arrived ? "Done" : stale ? "Updating…" : s.paused ? "Paused · \(s.left) left" : "\(s.left) left").monospacedDigit()
                }
                .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.65))
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 18).padding(.vertical, 14)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(s.arrived ? "Arrived at \(dest)." : "\(s.lead) \(s.road), in \(s.dist) \(s.unit == "m" ? "metres" : "kilometres"). \(s.left) to \(dest).")
    }
}

/// The arrow and progress green, like the turn banners in the maps apps.
let liveTurnGreen = Color(red: 0.36, green: 0.82, blue: 0.52)

/// The background behind the lock screen banner: near black, so the white arrow and distance read at a glance.
let liveTurnTint = Color(red: 0.07, green: 0.07, blue: 0.08)
