import SwiftUI
import UIKit
import WaylinkCore

/// Ride sheets: "trip-detail:<id>", "trip-rename:<id>", "rec-end".
@MainActor
func rideSheet(_ key: String, _ x: SheetCtx) -> SheetSpec? {
    let arg = key.substringAfter(":", "")
    let s = x.s, v = s.vehicle
    switch key.substringBefore(":") {
    case "trip-detail":
        guard let t = v.trips.first(where: { $0.id == arg }) else { return nil }
        return SheetSpec(t.title, nil) { TripBody(id: t.id) }
    case "rides-all":
        // Every ride in one sheet, opened from the Last ride card (Krishna, 12-13: room for the charts on the page).
        return SheetSpec("Your rides", "\(plural(v.trips.count, "ride", "rides")) · newest first") { AllRidesBody() }
    case "trip-rename":
        guard let t = v.trips.first(where: { $0.id == arg }) else { return nil }
        return SheetSpec("Name this ride", "Ride") { RenameBody(trip: t) }
    case "rec-end":
        guard x.live.rec != nil else { return nil }
        return SheetSpec("End this ride?", "\(clip(vehicleTitle(s), 18)) · recording") { RecEndBody() }
    default: return nil
    }
}

/// .stat3 on a raised background: three label / value / unit cells.
struct Stat3: View {
    let cells: [(String, String, String)]
    @Environment(\.w) private var c
    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(cells.enumerated()), id: \.offset) { i, cell in
                if i > 0 { c.line.frame(width: 1) }
                VStack(alignment: .leading, spacing: 0) {
                    Txt(cell.0, T.eyebrow, c.ink3, maxLines: 1)
                    Gap(10)
                    Txt(cell.1, T.big(cell.1.count > 5 ? 26 : 30), c.ink, maxLines: 1)
                    Gap(6)
                    Txt(cell.2.ifEmpty(" "), T.unit, c.ink3, maxLines: 1)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .background(c.raised)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(c.line, lineWidth: 1))
    }
}

private struct RecEndBody: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    var body: some View {
        let f = m.fmt()
        if let r = m.live.rec {
            let short = r.km < 0.1
            VStack(alignment: .leading, spacing: 0) {
                Gap(16)
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    Stat3(cells: [("Distance", f.num(r.km, 1), "km"),
                                  ("Time", clock(Double(nowMs() - r.start) / 1000), ""),
                                  ("Top", f.num(r.top), "km/h")])
                }
                Gap(14)
                Txt(short ? "This ride is under 100 m, so it won’t be kept." : "Saving adds \(f.num(r.km, 1)) km to the odometer and both trips.", T.sheetLead, c.ink2).noteInset()
                Gap(20)
                Btn(short ? "End ride" : "Save ride", kind: .accent, icon: "check", fill: true) { m.stopRecording(keep: true); nav.close() }
                Gap(8)
                Btn("Keep riding", kind: .line, fill: true) { nav.close() }
                if !short {
                    Gap(8)
                    Btn("Discard ride", kind: .danger, fill: true) { m.stopRecording(keep: false); nav.close() }
                }
            }
        }
    }
}

private struct TripBody: View {
    let id: String
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c

    var body: some View {
        let s = m.s, f = m.fmt()
        if let t = s.vehicle.trips.first(where: { $0.id == id }) {
            // r35 Ride detail: the map in a card with six numbers under it, then Share and Save GPX.
            let fs = fuelStats(s.vehicle)
            let litres = fs.avg.map { t.km / $0 }
            let cur = s.country.cur
            VStack(alignment: .leading, spacing: 0) {
                Txt("№\(String(format: "%03d", t.n)) · \(dMed(t.start)) · \(tShort(t.start)) to \(tShort(t.end))", T.rowSub, c.ink3, maxLines: 1)
                    .padding(.horizontal, 6).padding(.top, 4)
                Gap(12)
                VStack(alignment: .leading, spacing: 0) {
                    RouteMap(pts: t.pts, interactive: true).frame(height: 210)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .padding(8)
                    let cells: [(String, String, String)] = [
                        ("Distance", f.num(t.km, 1), "km"),
                        ("Time", t.sec < 3600 ? "\(Int((t.sec / 60).rounded()))" : dur(t.sec), t.sec < 3600 ? "min" : ""),
                        ("Average", f.num(t.avg), "km/h"),
                        ("Top speed", f.num(t.top), "km/h"),
                        ("Fuel", litres.map { f.num($0, 1) } ?? "—", "L"),
                        ("Cost", litres.map { "\(cur)\(f.num($0 * fuelPriceOf(s)))" } ?? "—", ""),
                    ]
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .leading), count: 3), alignment: .leading, spacing: 12) {
                        ForEach(Array(cells.enumerated()), id: \.offset) { _, x in
                            VStack(alignment: .leading, spacing: 2) {
                                Txt(x.0, T.rowSub.with(size: 12.5), c.ink3, maxLines: 1)
                                BigValue(value: x.1, unit: x.2.isEmpty ? nil : x.2, size: 18)
                            }
                        }
                    }
                    .padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 16)
                }
                .card(20)
                Gap(12)
                HStack(spacing: 8) {
                    Btn("Share", kind: .soft, icon: "copy", fill: true) {
                        if !RideCard.share(t, bike: vehicleTitle(s), f: f, accent: UIColor(c.accent)) { m.toast("Couldn’t make the picture.") }
                    }
                    Btn("Save GPX", kind: .soft, icon: "down", fill: true) {
                        if !Share.file(Data(toGPX(t).utf8), name: "waylink-ride-\(t.n).gpx") { m.toast("Couldn’t save the file.") }
                    }
                }
                Gap(8)
                HStack(spacing: 8) {
                    Btn("Rename", kind: .soft, icon: "edit", fill: true) { nav.open("trip-rename:\(t.id)") }
                    Btn("Delete", kind: .danger, icon: "trash", fill: true) { m.deleteTrip(t.id); nav.close() }
                }
            }
        }
    }
}

private struct RenameBody: View {
    let trip: Trip
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @State private var name = ""
    @State private var loaded = false
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Input($name, placeholder: trip.title, label: "Ride name", maxLength: 60).padding(.top, 18)
            Gap(24)
            Btn("Save", fill: true) { m.renameTrip(trip.id, name); nav.back() }
        }
        .onAppear { guard !loaded else { return }; loaded = true; name = trip.title }
    }
}

private struct AllRidesBody: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @State private var shown = 24
    var body: some View {
        let v = m.s.vehicle, f = m.fmt()
        ListCard(rows: true) {
            LazyVStack(spacing: 0) {
                ForEach(Array(v.trips.prefix(shown).enumerated()), id: \.element.id) { i, t in
                    if i > 0 { Hairline() }
                    EarlierRow(t: t, f: f) { nav.open("trip-detail:\(t.id)") }
                }
            }
        }
        .task(id: v.trips.count) {
            while shown < v.trips.count { try? await Task.sleep(nanoseconds: 16_000_000); shown += 24 }
        }
    }
}
