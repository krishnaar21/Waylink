import SwiftUI
import WaylinkCore

/// "Your bikes": switch between vehicles. Each keeps its own fuel, rides and service.
struct GarageList: View {
    let onPick: (String) -> Void
    let onAdd: () -> Void
    @EnvironmentObject var m: AppModel
    @Environment(\.w) private var c

    var body: some View {
        let s = m.s, f = m.fmt()
        VStack(spacing: 0) {
            Gap(16)
            VStack(spacing: 0) {
                ForEach(Array(s.vehicles.enumerated()), id: \.element.id) { i, v in
                    if i > 0 { c.line.frame(height: 1).padding(.leading, 16) }
                    let on = v.id == s.active
                    HStack(spacing: 0) {
                        BikeArt(radius: 12, colour: v.colour, photo: v.photo).frame(width: 92, height: 60)
                        Spacer().frame(width: 14)
                        VStack(alignment: .leading, spacing: 3) {
                            Txt(vehicleTitle(s, v), T.body.with(lineHeight: T.row.lineHeight), c.ink, maxLines: 1)
                            Txt("\(modelName(s, Catalog.model(v.model))) · \(f.num(v.odo)) km", T.row, c.ink3, maxLines: 1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        if on {
                            Circle().fill(c.ink).frame(width: 20, height: 20).overlay(Ic("check", size: 12, tint: c.bg))
                        } else {
                            Ic("chev", size: 17, tint: c.ink4)
                        }
                    }
                    .padding(.horizontal, 16).padding(.vertical, 14)
                    .pressable(label: vehicleTitle(s, v)) { onPick(v.id) }
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .card(20, color: c.raised)
            Gap(16)
            Btn("Add a vehicle", icon: "plus", fill: true, action: onAdd)
            Gap(12)
            Txt("Each bike keeps its own fuel, rides and service.", T.note.with(size: T.rowSub.size), c.ink3)
                .multilineTextAlignment(.center).frame(maxWidth: .infinity)
        }
    }
}
