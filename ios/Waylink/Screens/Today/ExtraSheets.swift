import PhotosUI
import QuickLook
import SwiftUI
import UniformTypeIdentifiers
import WaylinkCore

private let DOC_NAMES = ["rc": "Registration (RC)", "insurance": "Insurance", "puc": "Pollution (PUC)", "licence": "Driving licence", "other": "Other"]

/// "parking[:new]", "rec-start", "glovebox", "doc:<slot>", "quick".
@MainActor
func extraSheet(_ key: String, _ x: SheetCtx) -> SheetSpec? {
    let arg = key.substringAfter(":", "")
    let s = x.s, v = s.vehicle
    switch key.substringBefore(":") {
    case "parking":
        if v.parking == nil || arg == "new" { return SheetSpec("Save parking", nil) { ParkingNew() } }
        return SheetSpec("Parking", clip(vehicleTitle(s), 18)) { ParkingBody() }
    case "rec-start":
        return SheetSpec("Start ride", clip(vehicleTitle(s), 18)) { RecStartBody() }
    case "glovebox":
        return SheetSpec("Papers", clip(vehicleTitle(s), 18)) { GloveBody() }
    case "doc":
        return SheetSpec(DOC_NAMES[arg.substringAfter(":")] ?? "Document", "Papers") { DocBody(slot: arg) }
    case "quick":
        return SheetSpec("Quick actions", "\(clip(vehicleTitle(s), 18)) · \(x.f.short(v.odo)) km") { QuickBody() }
    default: return nil
    }
}

private func coords(_ lat: Double, _ lng: Double) -> String { String(format: "%.5f, %.5f", lat, lng) }

private struct RecStartBody: View {
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // .recw (r35): a soft square with the record dot, the question, one line on what it does.
            VStack(alignment: .leading, spacing: 4) {
                Circle().fill(c.red).frame(width: 14, height: 14)
                    .frame(width: 48, height: 48)
                    .background(c.inkA(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                Txt("Start a ride?", T.body.with(size: 18, weight: 650), c.ink).padding(.top, 10)
                Txt("Records your route by GPS and opens the riding screen.", T.row.with(size: 13.5, lineHeight: 19), c.ink3)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(20)
            HStack(spacing: 8) {
                Btn("Not now", kind: .soft, fill: true) { nav.back() }
                Btn("Start ride", icon: "play", fill: true) { nav.close(); nav.beginRide() }
            }
        }
    }
}

private struct ParkingBody: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    @State private var showPhoto = false
    var body: some View {
        if let p = m.s.vehicle.parking {
            VStack(alignment: .leading, spacing: 12) {
                // .w-plan (r35): map inset 8 at the top of the card, then when and where, the photo, and Walk back.
                VStack(alignment: .leading, spacing: 0) {
                    MapPeek(lat: p.lat, lng: p.lng, height: 200).padding([.horizontal, .top], 8)
                    VStack(alignment: .leading, spacing: 0) {
                        Txt("Parked \(tShort(p.ts))", T.body.with(size: 17, weight: 650), c.ink)
                        Txt(p.address ?? coords(p.lat, p.lng), T.row.with(size: 13, lineHeight: 18), c.ink3, maxLines: 2).padding(.top, 2)
                        if let ph = p.photo {
                            if showPhoto { ParkingPhoto(path: ph).padding(.top, 12) }
                            HStack(spacing: 8) {
                                Ic("camera", size: 17, tint: c.ink3)
                                Txt(showPhoto ? "Hide the photo" : "Photo of the spot", T.row.with(size: 13.5, weight: 600), c.ink3, maxLines: 1)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 14).frame(height: 48)
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(c.inkA(0.18), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])))
                            .padding(.top, 12)
                            .pressable(label: showPhoto ? "Hide the photo" : "Show the photo of the spot", scale: 0.98) { withAnimation(.easeOut(duration: 0.2)) { showPhoto.toggle() } }
                        }
                        Btn("Walk back with \(MapsApp.name)", icon: "map", fill: true) { walk(p) }.padding(.top, 12)
                    }
                    .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 16)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card(20)
                HStack(spacing: 8) {
                    Btn("Park again", kind: .soft, icon: "pin", fill: true) { nav.open("parking:new") }
                    Btn("Clear", kind: .soft, icon: "x", fill: true) { m.clearParking(); nav.close() }
                }
            }
        }
    }

    private func walk(_ p: Parking) {
        let g = URL(string: "comgooglemaps://?daddr=\(p.lat),\(p.lng)&directionsmode=walking")!
        if UIApplication.shared.canOpenURL(g) { UIApplication.shared.open(g); return }
        UIApplication.shared.open(URL(string: "https://maps.apple.com/?daddr=\(p.lat),\(p.lng)&dirflg=w")!)
    }
}

/// A new parking spot: finds where you are, shows it on a small map with the street, lets you add a photo of the
/// spot (level, pillar number), and saves only when you say so. A photo you don't keep is deleted.
private struct ParkingNew: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    @State private var fix: (lat: Double, lng: Double, acc: Double?)? = nil
    @State private var street: String? = nil
    @State private var photo: String? = nil
    @State private var saved = false
    @State private var tries = 0
    @State private var camera = false
    /// The map grows to most of the screen for a closer look (Krishna, 12-19); the sheet grows up with it.
    @State private var tall = false
    /// The rider dragged the map to place the pin themselves.
    @State private var moved = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Gap(8)
            if let here = fix {
                // 40% of the screen, so the sheet still fits with its buttons and bottom gap (Krishna, 12-20).
                MapPeek(lat: here.lat, lng: here.lng, height: tall ? (UIScreen.main.bounds.height * 0.40).rounded() : 170, onMove: { la, ln in
                    guard let f = fix, abs(f.lat - la) > 0.000005 || abs(f.lng - ln) > 0.000005 else { return }
                    fix = (la, ln, f.acc); moved = true
                    m.streetOf(la, ln) { street = $0 }
                })
                    .overlay(alignment: .topLeading) {
                        Ic(tall ? "collapse" : "expand", size: 18, tint: c.ink)
                            .frame(width: 40, height: 40)
                            .background(c.raised, in: Circle())
                            .shadow(color: .black.opacity(0.12), radius: 4, y: 1)
                            .padding(10)
                            .pressable(label: tall ? "Smaller map" : "Bigger map", scale: 0.9) { withAnimation(Motion.spring(420)) { tall.toggle() } }
                    }
            }
            else {
                Txt("Finding where you are…", T.row, c.ink3)
                    .frame(maxWidth: .infinity).frame(height: 170)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(c.inkA(0.04)))
                    .pressable(label: "Try again") { tries += 1 }
            }
            Gap(14)
            Txt(street ?? fix.map { coords($0.lat, $0.lng) } ?? "Waiting for a location fix", T.rowTitle, c.ink, maxLines: 2)
            Txt(moved ? "Pin placed by you. Drag the map to adjust." : fix?.acc.map { "Accurate to about \(max(3, Int($0))) m. Drag the map to adjust." } ?? "Step outside if it takes long", T.rowSub, c.ink3).padding(.top, 2)
            Gap(14)
            if let ph = photo {
                ParkingPhoto(path: ph)
                HStack(spacing: 8) {
                    Chip("Retake", icon: "camera") { shoot() }
                    Chip("Remove") { m.discardParkingPhoto(ph); photo = nil }
                }
                .padding(.top, 8)
            } else {
                Btn("Add a photo of the spot", kind: .line, icon: "camera", fill: true) { shoot() }
            }
            Gap(20)
            Btn(fix == nil ? "Finding you…" : "Save parking", icon: "pin", fill: true) {
                guard let h = fix else { return }
                saved = true
                m.confirmParking(h.lat, h.lng, address: street, photo: photo)
                nav.close()
            }
            Gap(8)
            Btn("Cancel", kind: .line, fill: true) { nav.back() }
        }
        .task(id: tries) {
            nav.needLocation {
                m.locateOnce { la, ln, acc in
                    fix = (la, ln, acc)
                    m.streetOf(la, ln) { street = $0 }
                }
            }
        }
        .onDisappear { if !saved { m.discardParkingPhoto(photo) } }
        .fullScreenCover(isPresented: $camera) {
            CameraPicker { img in
                camera = false
                guard let img, let name = m.saveParkingPhoto(img) else { return }
                m.discardParkingPhoto(photo); photo = name
            }
            .ignoresSafeArea()
        }
    }

    private func shoot() {
        if CameraPicker.available { camera = true } else { m.toast("This iPhone has no camera.") }
    }
}

/// The parking photo, filling a 180-tall box.
private struct ParkingPhoto: View {
    let path: String
    @Environment(\.w) private var c
    var body: some View {
        ZStack {
            c.raised
            if let img = Photos.load(path) { Image(uiImage: img).resizable().scaledToFill() }
            else { Txt("Photo missing", T.row, c.ink3) }
        }
        .frame(maxWidth: .infinity).frame(height: 180)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityLabel("Photo of the parking spot")
    }
}

private struct GloveBody: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    var body: some View {
        let s = m.s, v = s.vehicle, title = vehicleTitle(s), now = nowMs()
        let slots: [(String, String)] = [("\(v.id):rc", title), ("\(v.id):insurance", title), ("\(v.id):puc", title), ("rider:licence", "You"), ("\(v.id):other", title)]
        // Needs you first (Krishna's pick, 2026-12-13): a paper ending within 30 days, or expired, leads with its own card.
        let hot = slots.first { sw in s.glove.first { $0.slot == sw.0 }?.expiry.map { $0 - now < 30 * DAY_MS } ?? false }
        let rest = slots.filter { sw in sw.0 != hot?.0 && s.glove.contains { $0.slot == sw.0 } }
        let missing = slots.first { sw in !s.glove.contains { $0.slot == sw.0 } }
        VStack(alignment: .leading, spacing: 0) {
            Gap(20)
            if let hot, let d = s.glove.first(where: { $0.slot == hot.0 }), let e = d.expiry {
                let days = Int((Double(e - now) / Double(DAY_MS)).rounded(.up))
                let name = DOC_NAMES[hot.0.substringAfter(":")] ?? "Document"
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 6) { Ic("alert", size: 15, tint: e < now ? c.red : c.amber); Txt(e < now ? "Expired" : "Needs you", T.rowSub.with(weight: 600), e < now ? c.red : c.amber) }
                    Txt(name, T.title.with(size: 24, lineHeight: 30), c.ink, maxLines: 1).padding(.top, 8)
                    Txt(e < now ? "Ended \(dFull(e))" : "Ends \(dFull(e)) · \(days == 1 ? "1 day" : "\(days) days") left", T.rowSub, c.ink3, maxLines: 1)
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(c.inkA(0.08))
                            Capsule().fill(e < now ? c.red : c.amber).frame(width: g.size.width * max(0.04, min(1, 1 - Double(max(0, days)) / 365)))
                        }
                    }
                    .frame(height: 6).padding(.top, 12)
                    HStack(spacing: 8) {
                        Btn("Renew", fill: true) { nav.open("doc:\(hot.0)") }
                        Btn("View copy", kind: .soft, fill: true) { if !DocPreview.open(slot: hot.0, type: d.type, name: name) { m.toast("Couldn’t open this file.") } } // straight to the file (Krishna, 12-13)
                    }
                    .padding(.top, 14)
                }
                .padding(16)
                .card(20)
                Gap(12)
            }
            if !rest.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                CardTitle(hot == nil ? "Your papers" : "All good")
                ForEach(Array(rest.enumerated()), id: \.offset) { i, sw in
                    if i > 0 { Hairline() }
                    let d = s.glove.first { $0.slot == sw.0 }
                    let exp = d?.expiry
                    let desc: String = d == nil ? "Not added · \(sw.1)" : exp.map { ($0 < now ? "Expired " : "Valid till ") + dFull($0) } ?? "Added \(dShort(d!.added))"
                    HStack(spacing: 12) {
                        IconTile("doc", size: Tile.size, radius: Tile.radius, iconSize: Tile.icon, bg: c.inkA(0.06), tint: c.ink2)
                        VStack(alignment: .leading, spacing: 0) {
                            Txt(DOC_NAMES[sw.0.substringAfter(":")] ?? "Document", T.rowTitle, c.ink, maxLines: 1)
                            Txt(desc, T.rowSub, c.ink3, maxLines: 1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Ic("chev", size: 15, tint: c.ink4)
                    }
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                    .pressable(label: "\(DOC_NAMES[sw.0.substringAfter(":")] ?? "Document"), \(desc)", scale: 0.99) { nav.open("doc:\(sw.0)") }
                }
            }
            .padding(16)
            .card(20)
            }
            // Papers not added yet: one dashed button (r35).
            if let missing {
                HStack(spacing: 6) {
                    Ic("plus", size: 16, tint: c.ink3)
                    Txt("Add a paper", T.rowTitle.with(size: 14.5), c.ink3)
                }
                .frame(maxWidth: .infinity).frame(height: 52)
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(c.inkA(0.18), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
                .padding(.top, 12)
                .pressable(label: "Add a paper", scale: 0.98) { nav.open("doc:\(missing.0)") }
            }
            Txt("Offline copies of your papers, for a quick check.", T.note, c.ink3).padding(.top, 12).noteInset()
        }
    }
}

private struct DocBody: View {
    let slot: String
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    @State private var choose = false
    @State private var files = false
    @State private var camera = false
    @State private var library: PhotosPickerItem? = nil
    @State private var libraryOpen = false

    var body: some View {
        let d = m.s.glove.first { $0.slot == slot }
        VStack(alignment: .leading, spacing: 0) {
            Gap(20)
            if let d {
                if d.type.hasPrefix("image/") {
                    ZStack {
                        c.raised
                        if let img = UIImage(contentsOfFile: AppModel.docFile(slot).path) { Image(uiImage: img).resizable().scaledToFit() }
                        else { Txt("Loading…", T.row, c.ink3) }
                    }
                    .frame(maxWidth: .infinity, minHeight: 160)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .pressable(label: "Open \(d.name)", scale: 1) { open(d) }
                } else {
                    HStack(spacing: 12) {
                        Ic("doc", size: 20, tint: c.ink2)
                        Txt(d.name, T.body, c.ink, maxLines: 1).frame(maxWidth: .infinity, alignment: .leading)
                        Txt("Open", T.link, c.ink2)
                    }
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(c.raised))
                    .pressable(label: "Open \(d.name)") { open(d) }
                }
            } else {
                Txt("Add a clear photo or a PDF.", T.sheetLead, c.ink2).noteInset()
            }
            Gap(16)
            Btn(d != nil ? "Replace" : "Choose photo or PDF", kind: d != nil ? .line : .ink, icon: "up", fill: true) { choose = true }
            if let d {
                FormField("Valid till") {
                    if let e = d.expiry {
                        VStack(alignment: .leading, spacing: 0) {
                            DateField(e, label: "Valid till") { m.setDocExpiry(slot, $0) }
                            LinkText("Remove the date", color: c.ink3) { m.setDocExpiry(slot, nil) }.padding(.top, 6)
                        }
                    } else {
                        Btn("Add the date", kind: .line, icon: "plus", fill: true) { m.setDocExpiry(slot, nowMs() + 365 * DAY_MS) }
                    }
                }
                Gap(16)
                Btn("Remove", kind: .danger, fill: true) { m.deleteDoc(slot); nav.back() }
            }
        }
        .confirmationDialog("Add a copy", isPresented: $choose, titleVisibility: .visible) {
            if CameraPicker.available { Button("Take a photo") { camera = true } }
            Button("Choose from Photos") { libraryOpen = true }
            Button("Choose a PDF or file") { files = true }
            Button("Cancel", role: .cancel) {}
        }
        .photosPicker(isPresented: $libraryOpen, selection: $library, matching: .images)
        .onChange(of: library) { _, item in
            guard let item else { return }
            library = nil
            Task {
                guard let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data)?.upright(),
                      let jpg = img.scaled(maxSide: 2400)?.jpegData(compressionQuality: 0.85) else { m.toast("Couldn’t read that photo."); return }
                m.addDoc(slot, data: jpg, name: "Photo.jpg", type: "image/jpeg")
            }
        }
        .fileImporter(isPresented: $files, allowedContentTypes: [.pdf, .image]) { r in
            guard case .success(let url) = r else { return }
            let ok = url.startAccessingSecurityScopedResource()
            defer { if ok { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url) else { m.toast("Couldn’t read that file."); return }
            let type = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? (url.pathExtension.lowercased() == "pdf" ? "application/pdf" : "image/jpeg")
            m.addDoc(slot, data: data, name: url.lastPathComponent, type: type)
        }
        .fullScreenCover(isPresented: $camera) {
            CameraPicker { img in
                camera = false
                guard let jpg = img?.scaled(maxSide: 2400)?.jpegData(compressionQuality: 0.85) else { return }
                m.addDoc(slot, data: jpg, name: "Photo.jpg", type: "image/jpeg")
            }
            .ignoresSafeArea()
        }
    }

    private func open(_ d: GloveDoc) {
        if !DocPreview.open(slot: slot, type: d.type, name: DOC_NAMES[slot.substringAfter(":")] ?? "Document") { m.toast("Couldn’t open this file.") }
    }
}

private struct QuickBody: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c

    var body: some View {
        let s = m.s, f = m.fmt(), v = s.vehicle, live = m.live
        // Krishna's pick (2026-12-13, r35 C): only what Today's tray doesn't already hold (Fuel, Record, Park, Ride),
        // and nothing rare or set once in Settings. Soft tiles three to a row: icon, name, a live line.
        let vd = verdictOf(sortedService(v))
        let papers = s.glove.filter { $0.slot.hasPrefix(v.id) || $0.slot.hasPrefix("rider:") }.count
        let wx: String = { if case .ready(let d) = live.weather { return "\(Int(d.temp.rounded()))° · \(Weather.wmo(d.code, day: d.day).0.lowercased())" }; return "Next hours" }()
        let fs = fuelStats(v)
        let road: [QTile] = [
            QTile(icon: "fuel", name: "Pumps", sub: "Nearest first") { nav.open("nearby:fuel") },
            QTile(icon: "wxPart", name: "Weather", sub: wx) { nav.close(); nav.openKey("weather") },
            QTile(icon: "alert", name: "Speed alert", sub: s.settings.speedAlert > 0 ? "\(s.settings.speedAlert) km/h" : "Off") { nav.open("speed") },
            QTile(icon: "sos", name: "SOS", sub: s.country.name) { nav.open("sos") },
            QTile(icon: "hospital", name: "Hospitals", sub: "Nearest first") { nav.open("nearby:hospital") },
            QTile(icon: "route", name: "Plan a ride", sub: live.nav != nil ? "En route" : "Where to?") { nav.close(); nav.goTab(.ride) },
        ]
        let bike: [QTile] = [
            QTile(icon: "wrench", name: "Add visit", sub: vd.over > 0 ? "\(vd.over) overdue" : "Service log", dot: vd.over > 0) { nav.open("rec:new") },
            QTile(icon: "fuel", name: "Fuel log", sub: fs.avg.map { "\(f.num($0, 1)) km/L" } ?? "No fills yet") { nav.close(); nav.goPage("fuel") },
            QTile(icon: "folder", name: "Papers", sub: papers > 0 ? "\(papers) saved" : "RC, insurance") { nav.open("glovebox") },
        ]
        VStack(alignment: .leading, spacing: 0) {
            Gap(18)
            VStack(alignment: .leading, spacing: 0) {
                Txt("On the road", T.rowSub.with(weight: 600), c.ink3).padding(.bottom, 8)
                QGrid(tiles: road)
                Txt("Bike", T.rowSub.with(weight: 600), c.ink3).padding(.top, 16).padding(.bottom, 8)
                QGrid(tiles: bike)
            }
            .padding(16)
            .card(20)
            Txt("Fuel, Record, Park and Ride mode are on Today.", T.note, c.ink3).padding(.top, 12).noteInset()
            if DummyAds.top(s) { AdBanner(slot: 4) { nav.open(DummyAds.REMOVE) }.padding(.top, 24) }
        }
    }
}

private struct QTile {
    let icon, name, sub: String
    var dot = false
    let go: () -> Void
}

private struct QGrid: View {
    let tiles: [QTile]
    @Environment(\.w) private var c
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            ForEach(Array(tiles.enumerated()), id: \.offset) { _, t in
                VStack(alignment: .leading, spacing: 0) {
                    Ic(t.icon, size: 20, tint: c.ink)
                        .overlay(alignment: .topTrailing) { if t.dot { Circle().fill(c.red).frame(width: 7, height: 7).offset(x: 4, y: -2) } }
                    Spacer(minLength: 12)
                    Txt(t.name, T.rowTitle.with(size: 14, lineHeight: 18), c.ink, maxLines: 1)
                    Txt(t.sub, T.rowSub.with(size: 12, lineHeight: 16), c.ink3, maxLines: 1)
                }
                .padding(12)
                .frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading)
                .background(c.inkA(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .contentShape(Rectangle())
                .pressable(label: "\(t.name), \(t.sub)", scale: 0.95, action: t.go)
                .accessibilityIdentifier("quick-\(t.icon)")
            }
        }
    }
}

/// A main action as a row: a tinted icon, its name and a live line (Log fuel, Record a ride).
private struct TopAction: View {
    let icon: String
    let title: String
    let desc: String
    let tone: Color
    let action: () -> Void
    @Environment(\.w) private var c
    var body: some View {
        HStack(spacing: 12) {
            Ic(icon, size: 21, tint: tone)
                .frame(width: 44, height: 44)
                .background(tone.opacity(c.dark ? 0.16 : 0.13), in: RoundedRectangle(cornerRadius: 13 * CORNER, style: .continuous))
            VStack(alignment: .leading, spacing: 0) {
                Txt(title, T.body.with(size: 15.5, weight: 600, lineHeight: 21), c.ink, maxLines: 1)
                Txt(desc, T.row.with(size: 13, lineHeight: 18), c.ink3, maxLines: 1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Ic("chev", size: 15, tint: c.ink4)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .contentShape(Rectangle())
        .pressable(label: "\(title), \(desc)", scale: 0.98, action: action)
    }
}

/// Sheet A's top tiles: the app's card on the sheet colour, skipped for the accent-filled running ride.
private struct SoftCard: ViewModifier {
    let on: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if on { content.card(20) } else { content }
    }
}
