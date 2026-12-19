import ActivityKit
import SwiftUI
import WidgetKit

/// Waylink's live turn: the lock screen banner and the Dynamic Island while a ride is guided.
@main
struct LiveTurnsBundle: WidgetBundle {
    var body: some Widget { LiveTurnsWidget() }
}

struct LiveTurnsWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LiveTurnAttributes.self) { ctx in
            LiveTurnCard(s: ctx.state, dest: ctx.attributes.dest)
                .activityBackgroundTint(liveTurnTint)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { ctx in
            let s = ctx.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    PlainTurnArrow(glyph: s.glyph, exit: s.exit, color: .white, sw: 11).frame(width: 44, height: 54).padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text(s.dist).font(.system(size: 28, weight: .bold, design: .rounded)).monospacedDigit()
                            Text(s.unit).font(.system(size: 15, weight: .semibold, design: .rounded)).foregroundStyle(.secondary)
                        }
                        Text(s.road.isEmpty ? s.lead : s.road).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(s.arrive, style: .time).font(.system(size: 15, weight: .semibold)).monospacedDigit()
                        Text(s.left).font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                    .padding(.trailing, 4)
                }
            } compactLeading: {
                PlainTurnArrow(glyph: s.glyph, color: .white, sw: 14).frame(width: 18, height: 22)
            } compactTrailing: {
                Text("\(s.dist) \(s.unit)").font(.system(size: 14, weight: .semibold, design: .rounded)).monospacedDigit()
            } minimal: {
                PlainTurnArrow(glyph: s.glyph, color: .white, sw: 14).frame(width: 16, height: 20)
            }
            .keylineTint(.white)
        }
    }
}
