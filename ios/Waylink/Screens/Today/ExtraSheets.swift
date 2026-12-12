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
        return SheetSpec("Parking", nil) { ParkingBody() }
    case "rec-start":
        return SheetSpec("Start recording?", nil) { RecStartBody() }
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
        VStack(alignment: .leading, spacing: 0) {
            Gap(8)
            Txt("Logs your route with GPS. Keep the phone on you.", T.sheetLead.with(size: 15, lineHeight: 22), c.ink2).noteInset()
            Gap(22)
            Btn("Start recording", icon: "play", fill: true) { nav.close(); nav.beginRec() }
            Gap(8)
            Btn("Not now", kind: .line, fill: true) { nav.back() }
        }
    }
}

private struct ParkingBody: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    var body: some View {
        let f = m.fmt()
        if let p = m.s.vehicle.parking {
            VStack(alignment: .leading, spacing: 0) {
                Gap(8)
                MapPeek(lat: p.lat, lng: p.lng)
                Gap(14)
                Txt(p.address ?? coords(p.lat, p.lng), T.rowTitle, c.ink, maxLines: 2)
                Txt("Saved \(f.ago(p.ts)), at \(tShort(p.ts))", T.rowSub, c.ink3).padding(.top, 2)
                if let ph = p.photo { ParkingPhoto(path: ph).padding(.top, 14) }
                Gap(20)
                Btn("Walk back with \(MapsApp.name)", icon: "map", fill: true) { walk(p) }
                Gap(8)
                HStack(spacing: 8) {
                    Btn("Park again", kind: .line, icon: "pin", fill: true) { nav.open("parking:new") }
                    Btn("Clear", kind: .line, fill: true) { m.clearParking(); nav.close() }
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

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Gap(8)
            if let here = fix { MapPeek(lat: here.lat, lng: here.lng) }
            else {
                Txt("Finding where you are…", T.row, c.ink3)
                    .frame(maxWidth: .infinity).frame(height: 170)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(c.inkA(0.04)))
                    .pressable(label: "Try again") { tries += 1 }
            }
            Gap(14)
            Txt(street ?? fix.map { coords($0.lat, $0.lng) } ?? "Waiting for a location fix", T.rowTitle, c.ink, maxLines: 2)
            Txt(fix?.acc.map { "Accurate to about \(max(3, Int($0))) m" } ?? "Step outside if it takes long", T.rowSub, c.ink3).padding(.top, 2)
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
        VStack(alignment: .leading, spacing: 0) {
            Gap(8)
            Txt("Offline copies of your papers, for a quick check.", T.sheetLead, c.ink2).noteInset()
            Gap(16)
            ListCard(flat: true) {
                ForEach(Array(slots.enumerated()), id: \.offset) { i, sw in
                    if i > 0 { Hairline(start: 66) }
                    let d = s.glove.first { $0.slot == sw.0 }
                    let exp = d?.expiry
                    let desc: String = d == nil ? "Not added · \(sw.1)" : exp.map { ($0 < now ? "Expired " : "Valid till ") + dFull($0) } ?? "Added \(dShort(d!.added))"
                    ListRow(DOC_NAMES[sw.0.substringAfter(":")] ?? "Document", desc: desc, icon: "doc", onClick: { nav.open("doc:\(sw.0)") }) {
                        if d != nil { Circle().fill(exp != nil && exp! - now < 30 * DAY_MS ? c.red : c.sage).frame(width: 8, height: 8) }
                    }
                }
            }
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
    @State private var preview: URL? = nil

    var body: some View {
        let d = m.s.glove.first { $0.slot == slot }
        VStack(alignment: .leading, spacing: 0) {
            Gap(16)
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
        .quickLookPreview($preview)
    }

    /// Quick Look needs a file name with the right extension, so the stored copy is linked into a temp file.
    private func open(_ d: GloveDoc) {
        let ext = d.type == "application/pdf" ? "pdf" : (UTType(mimeType: d.type)?.preferredFilenameExtension ?? "jpg")
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("papers", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("\(DOC_NAMES[slot.substringAfter(":")] ?? "Document").\(ext)")
        try? FileManager.default.removeItem(at: url)
        do { try FileManager.default.copyItem(at: AppModel.docFile(slot), to: url); preview = url }
        catch { m.toast("Couldn’t open this file.") }
    }
}

private struct QuickBody: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c

    var body: some View {
        let s = m.s, f = m.fmt(), v = s.vehicle
        let lastFill = v.fuel.max { $0.ts < $1.ts }
        let rec = m.live.rec
        let due = sortedService(v).contains { $0.st.status != .OK }
        // Krishna's mix (2026-12-12): Log fuel and Record as rows with a live line on top (option B), then every other
        // action as a tinted icon tile with its name under it (option A).
        let left = fuelStats(v).litresLeft
        let since = lastFill.map { max(0, v.odo - $0.odo) }
        let fuelLine = since.map { "\(f.num($0)) km since the last fill" + (left.map { " · \(f.num($0, 1)) L left" } ?? "") } ?? "At the pump"
        let blue = c.dark ? Color(argb: 0xFF9DB6DC) : Color(argb: 0xFF3B5B8C)
        let rest: [(String, Color, String, () -> Void)] = [
            ("speed", c.accent, "Ride mode", { nav.close(); m.openRideMode(true) }),
            ("parking", blue, "Parking", { nav.open("parking") }),
            ("wrench", c.amber, "Service", { nav.close(); nav.goPage("logbook") }),
            ("fuel", c.red, "Pumps", { nav.open("nearby:fuel") }),
            ("wxPart", blue, "Weather", { nav.close(); nav.openKey("weather") }),
            ("alert", c.red, "Speed alert", { nav.open("speed") }),
            ("folder", c.sageInk, "Papers", { nav.open("glovebox") }),
            ("doc", c.accent, "Workshop", { nav.open("rec:new") }),
        ]
        VStack(alignment: .leading, spacing: 0) {
            Gap(20)
            VStack(spacing: 0) {
                TopAction(icon: "fuel", title: "Log fuel", desc: fuelLine, tone: c.amber) { nav.open("fuel:new") }
                if let rec {
                    TopAction(icon: "stop", title: "End ride", desc: "\(f.num(rec.km, 1)) km so far", tone: c.accent) { nav.open("rec-end") }
                } else {
                    TopAction(icon: "play", title: "Record a ride", desc: "Asks first, uses GPS", tone: c.sageInk) { nav.open("rec-start") }
                }
            }
            .padding(.vertical, 4)
            .card(20)
            Gap(22)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 4), spacing: 18) {
                ForEach(Array(rest.enumerated()), id: \.offset) { _, it in
                    VStack(spacing: 8) {
                        Ic(it.0, size: 22, tint: it.1)
                            .frame(width: 56, height: 56)
                            .background(it.1.opacity(c.dark ? 0.16 : 0.13), in: RoundedRectangle(cornerRadius: 18 * CORNER, style: .continuous))
                            .overlay(alignment: .topTrailing) {
                                if it.0 == "wrench" && due {
                                    Circle().fill(c.red).frame(width: 8, height: 8).padding(2).background(Circle().fill(c.sheet)).offset(x: 3, y: -3)
                                }
                            }
                        Txt(it.2, T.row.with(size: 12.5, weight: 500, lineHeight: 16), c.ink2, maxLines: 1)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                    .pressable(label: it.2, scale: 0.94, action: it.3)
                    .accessibilityIdentifier(it.0 == "speed" ? "quick-ride" : "quick-\(it.0)")
                }
            }
            // SOS isn't repeated here: the red button in Today's header is always one tap away.
            // An ad sits last, well clear of the actions above, so it can't be hit when reaching for one.
            if DummyAds.top(s) { AdBanner(slot: 4) { nav.open(DummyAds.REMOVE) }.padding(.top, 24) }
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
