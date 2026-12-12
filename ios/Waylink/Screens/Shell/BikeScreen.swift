import SwiftUI
import WaylinkCore

/// The Bike tab (Krishna, 2026-12-12): the bike card from Settings, then its care in one list: Logbook, Fuel and
/// Papers. Logbook and Fuel open as pages with a back button, so the bar keeps Bike lit.
struct BikeScreen: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell

    var body: some View {
        let v = m.s.vehicle, f = m.fmt()
        let due = needsYou(v)
        let fs = fuelStats(v)
        Page(bottom: TABBAR_H) {
            PageHead("Bike", sub: "Care, fuel and papers")
            GarageCard(head: "This bike")

            SectionGap()
            SectionHead("Care")
            ListCard {
                ListRow("Logbook", desc: "Service and checks", icon: "wrench", end: due == 0 ? "On time" : "\(due) due") { nav.goPage("logbook") }
                Hairline(start: 66)
                ListRow("Fuel", desc: fs.onReserve ? "On reserve" : "Fill-ups and mileage", icon: "fuel", end: fs.avg.map { "\(f.num($0, 1)) km/L" }) { nav.goPage("fuel") }
                Hairline(start: 66)
                ListRow("Papers", desc: "RC, insurance, PUC", icon: "doc") { nav.openSheet("glovebox") }
            }
        }
        .environment(\.bigRowIcons, true)
    }
}
