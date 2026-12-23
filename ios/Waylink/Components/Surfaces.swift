import SwiftUI
import UIKit
import WaylinkCore

/// Paper grain over the whole app, like the web app's body::after overlay: a 160 pt noise tile, as is on light themes,
/// inverted at 45 % on dark ones.
struct Grain: View {
    @Environment(\.w) private var c
    var body: some View {
        Image("grain").resizable(resizingMode: .tile)
            .if(c.dark) { $0.colorInvert().opacity(0.45) }
            .blendMode(.normal)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .ignoresSafeArea()
    }
}

/// A bottom sheet in the web app's style: 28 pt top corners, grab handle, title row with a round close.
/// Drag the handle or title down to close. Its scrim and slide are drawn by the sheet host.
struct SheetFrame<Content: View>: View {
    let title: String
    /// Which sheet is on top; a new one starts from its own height.
    var key: String = ""
    var minH: CGFloat = 0
    var sub: String? = nil
    var onBack: (() -> Void)? = nil
    let onClose: () -> Void
    @ViewBuilder var content: () -> Content
    @State private var drag: CGFloat = 0
    @State private var y: CGFloat = 0
    @State private var contentH: CGFloat = 0
    /// The tallest this sheet has been: it grows up as results come in but never drops back while it's open, so it
    /// doesn't jump (Krishna, 12-19).
    @State private var floorH: CGFloat = 0
    @Environment(\.w) private var c

    var body: some View {
        GeometryReader { g in
            let maxH = min(760, g.size.height)
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                VStack(spacing: 0) {
                    header
                    ScrollView(.vertical) {
                        VStack(alignment: .leading, spacing: 0) { content() }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            // r35 sheets: 22 at the sides, no extra room under the last card (Krishna, 2026-12-13).
                            .padding(.horizontal, 22).padding(.bottom, 8)
                            .background(GeometryReader { h in Color.clear.preference(key: SheetHKey.self, value: h.size.height) })
                            .readScroll("sheet", $y)
                    }
                    .coordinateSpace(name: "sheet")
                    .trackScroll($y)
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollDismissesKeyboard(.interactively)
                    .frame(height: max(0, min(max(contentH, floorH, minH), maxH - 80)))
                    .onPreferenceChange(SheetHKey.self) { h in
                        contentH = h
                        // Only list sheets hold their height; others follow their content (a map that folds back).
                        if minH > 0 && h > floorH { withAnimation(Motion.spring(380)) { floorH = h } }
                    }
                    .onChange(of: key) { _, _ in floorH = 0 }
                }
                .environment(\.cardBase, c.dark ? c.sheet : c.bg)
                .padding(.bottom, max(g.safeAreaInsets.bottom, 16))
                .background(c.dark ? c.sheet : c.bg)
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 22, topTrailingRadius: 22, style: .continuous))
                .shadow(color: .black.opacity(0.35), radius: 24)
                .contentShape(Rectangle())
                .onTapGesture {}
                .offset(y: drag)
            }
            .ignoresSafeArea(.container, edges: .bottom)
        }
    }

    private var header: some View {
        VStack(spacing: 0) {
            // More room under the handle (Krishna, 12-13).
            Capsule().fill(c.segOff).frame(width: 36, height: 5).padding(.top, 10).padding(.bottom, 12)
            HStack(spacing: 12) {
                if let onBack { CircleBtn("back", "Back", size: 40, flat: true, iconSize: 20, action: onBack) }
                VStack(alignment: .leading, spacing: 2) {
                    Txt(title, T.sheetTitle.with(lineHeight: 26.4), c.ink, maxLines: 2)
                    if let sub { Txt(sub, T.subtitle.with(size: 14, lineHeight: 19), c.ink3, maxLines: 2) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                // Without a back button the title starts where card content starts (22 + 16).
                .padding(.leading, onBack == nil ? 16 : 0)
                .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                CircleBtn("x", "Close", size: 40, flat: true, iconSize: 20, action: onClose)
            }
            .frame(minHeight: 42)
            // One header row edge to edge with the cards (Krishna, 12-13, round 2): title and round buttons line up with the
            // cards' edges at 22, with a smaller gap down to the content.
            .padding(.horizontal, 22).padding(.bottom, 6) // round buttons on the card edges (Krishna, 12-13)
            (y > 0 ? c.line : Color.clear).frame(height: 1)
        }
        .contentShape(Rectangle())
        .gesture(
            // Measured on the screen, not on the header: the header moves with the finger, and reading the drag in its
            // own space fed the movement back in, so a slow drag jumped up and down (Krishna, 2026-12-12).
            DragGesture(minimumDistance: 4, coordinateSpace: .global)
                .onChanged { v in drag = max(0, v.translation.height) }
                .onEnded { _ in
                    if drag > 120 { onClose() }
                    withAnimation(Motion.spring(300)) { drag = 0 }
                }
        )
    }
}

private struct SheetHKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// A rider's photo from app storage, decoded once per path; nil when there's none or it can't be read.
enum Photos {
    private static var cache = NSCache<NSString, UIImage>()
    static func load(_ path: String?) -> UIImage? {
        guard let path, !path.isEmpty else { return nil }
        let full = resolve(path)
        if let i = cache.object(forKey: full as NSString) { return i }
        guard let i = UIImage(contentsOfFile: full) else { return nil }
        cache.setObject(i, forKey: full as NSString)
        return i
    }
    /// Photos live in Application Support/photos; a stored path is just its file name (or an absolute path from an older
    /// build). Only Waylink's own picture names are looked up, always in that folder, so a doctored backup can't point elsewhere.
    static func resolve(_ path: String) -> String {
        guard let own = Vault.ownPhoto(path) else { return dir.appendingPathComponent("missing").path }
        return dir.appendingPathComponent((own as NSString).lastPathComponent).path
    }
    static func delete(_ path: String) { forget(path); try? FileManager.default.removeItem(atPath: resolve(path)) }
    static func deleteAll() { cache.removeAllObjects(); try? FileManager.default.removeItem(at: dir) }
    static var dir: URL {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("photos", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }
    static func isSticker(_ path: String?) -> Bool { (path as NSString?)?.lastPathComponent.hasPrefix("sticker-") ?? false }
    static func forget(_ path: String) { cache.removeObject(forKey: resolve(path) as NSString) }
}

/// The one Waylink bike picture, or the rider's own photo or sticker. Sits on the page colour with a soft ground shadow.
struct BikeArt: View {
    var radius: CGFloat
    var colour: String? = nil
    var photo: String? = nil
    /// No page-colour box behind the bike (the Today and Bike cards, 2026-12-13).
    var bare = false
    @Environment(\.w) private var c

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let back = bare ? Color.clear : c.bg
        if let pic = Photos.load(photo) {
            if Photos.isSticker(photo) {
                Image(uiImage: pic).resizable().scaledToFit().padding(4).frame(maxWidth: .infinity, maxHeight: .infinity).background(back).clipShape(shape)
            } else {
                Color.clear.overlay(Image(uiImage: pic).resizable().scaledToFill()).background(back).clipShape(shape)
            }
        } else {
            let paint = colour.flatMap { Color(hex: $0) }
            ZStack(alignment: .bottom) {
                back
                Ellipse()
                    .fill(RadialGradient(colors: [Color.black.opacity(c.dark ? 0.35 : 0.22), .clear], center: .center, startRadius: 0, endRadius: 80))
                    .frame(height: 6).scaleEffect(x: 0.64, y: 1).padding(.bottom, 8)
                ZStack(alignment: .bottom) {
                    Image("rider_street").resizable().scaledToFit()
                    if paint != nil {
                        Image("rider_paint").resizable().scaledToFit().colorMultiply(paint ?? Color(argb: 0xFFB3261E))
                            .animation(.linear(duration: Motion.still ? 0 : 0.25), value: colour)
                        Image("rider_paint_hi").resizable().scaledToFit()
                    }
                }
                .padding(.horizontal, 6).padding(.top, 8).padding(.bottom, 10)
            }
            .clipShape(shape)
            .accessibilityHidden(true)
        }
    }
}

/// a1..a11 → asset.
func avatarAsset(_ key: String) -> String {
    let n = min(max(Int(key.hasPrefix("a") ? String(key.dropFirst()) : key) ?? 1, 1), 11)
    return "avatar_a\(n)"
}

struct Avatar: View {
    let key: String
    var size: CGFloat = 52
    var photo: String? = nil
    var body: some View {
        Group {
            if let pic = Photos.load(photo) { Image(uiImage: pic).resizable().scaledToFill() } else { Image(avatarAsset(key)).resizable().scaledToFit() }
        }
        .frame(width: size, height: size)
        .background(Color.white)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}
