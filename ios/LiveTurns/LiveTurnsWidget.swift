import ActivityKit
import SwiftUI
import WidgetKit

/// Waylink's live turn: the lock screen banner and the Dynamic Island while a ride is guided.
/// Built after Apple Maps and the food delivery trackers (Krishna, 12-21): the next turn at a glance in the compact
/// island, the turn plus arrival and a progress line when expanded, an "Arrived" state that stays a minute before it
/// goes by itself, and a tap anywhere opens the ride in Waylink.
@main
struct LiveTurnsBundle: WidgetBundle {
    var body: some Widget { LiveTurnsWidget() }
}

/// The colour of the arrow and the progress line: a clear green, like the turn banners in the maps apps.
let liveTurnGo = liveTurnGreen
private let openRide = URL(string: "waylink://ride")!

struct LiveTurnsWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LiveTurnAttributes.self) { ctx in
            LiveTurnCard(s: ctx.state, dest: ctx.attributes.dest, stale: ctx.isStale)
                .activityBackgroundTint(liveTurnTint)
                .activitySystemActionForegroundColor(.white)
                .widgetURL(openRide)
        } dynamicIsland: { ctx in
            let s = ctx.state, dest = ctx.attributes.dest
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Group {
                        if s.arrived { Image(systemName: "checkmark.circle.fill").font(.system(size: 40)).foregroundStyle(liveTurnGo) }
                        else { PlainTurnArrow(glyph: s.glyph, exit: s.exit, color: liveTurnGo, sw: 11) }
                    }
                    .frame(width: 48, height: 56).padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading, spacing: 1) {
                        if s.arrived {
                            Text("Arrived").font(.system(size: 26, weight: .bold, design: .rounded))
                            Text(dest).font(.system(size: 15, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1)
                        } else {
                            HStack(alignment: .firstTextBaseline, spacing: 3) {
                                Text(s.dist).font(.system(size: 28, weight: .bold, design: .rounded)).monospacedDigit()
                                Text(s.unit).font(.system(size: 15, weight: .semibold, design: .rounded)).foregroundStyle(.secondary)
                            }
                            Text(s.road.isEmpty ? s.lead : s.road).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if !s.arrived {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(s.arrive, style: .time).font(.system(size: 17, weight: .semibold)).monospacedDigit()
                            Text("arrival").font(.system(size: 12)).foregroundStyle(.secondary)
                        }
                        .padding(.trailing, 4)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    RouteProgress(s: s, dest: dest, stale: ctx.isStale).padding(.horizontal, 4).padding(.top, 10).padding(.bottom, 4)
                }
            } compactLeading: {
                if s.arrived { Image(systemName: "checkmark.circle.fill").foregroundStyle(liveTurnGo) }
                else { PlainTurnArrow(glyph: s.glyph, color: liveTurnGo, sw: 14).frame(width: 18, height: 22) }
            } compactTrailing: {
                Text(s.arrived ? "Arrived" : "\(s.dist) \(s.unit)")
                    .font(.system(size: 14, weight: .semibold, design: .rounded)).monospacedDigit()
                    .foregroundStyle(s.arrived ? liveTurnGo : .white)
            } minimal: {
                if s.arrived { Image(systemName: "checkmark").foregroundStyle(liveTurnGo) }
                else { PlainTurnArrow(glyph: s.glyph, color: liveTurnGo, sw: 14).frame(width: 16, height: 20) }
            }
            .widgetURL(openRide)
            .keylineTint(liveTurnGo)
        }
    }
}

/// The delivery-tracker line: how far along the route, the bike at the front, and what's left to the destination.
struct RouteProgress: View {
    let s: LiveTurnAttributes.ContentState
    let dest: String
    var stale = false
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            GeometryReader { g in
                let w = g.size.width, p = max(0.04, min(1, s.progress))
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.18)).frame(height: 6)
                    Capsule().fill(liveTurnGo).frame(width: w * p, height: 6)
                    Image(systemName: "flag.checkered").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
                        .position(x: w - 6, y: 2 - 9)
                }
                .frame(height: 6).frame(maxHeight: .infinity, alignment: .center)
            }
            .frame(height: 10)
            HStack {
                Text(dest).lineLimit(1)
                Spacer(minLength: 8)
                Text(s.arrived ? "You’re here" : stale ? "Updating…" : s.paused ? "Paused · \(s.left) left" : "\(s.left) left")
                    .monospacedDigit()
            }
            .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.7))
        }
    }
}
