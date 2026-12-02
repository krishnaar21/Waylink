import SwiftUI
import WaylinkCore

/// Every sheet of the app as a system sheet: the first one is the root, the ones opened from it push inside,
/// with the system back button and a close button. The sheet sizes itself to what the top page holds.
struct SheetStack27: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @State private var heights: [String: CGFloat] = [:]
    @State private var detent: PresentationDetent = .medium

    var body: some View {
        let root = nav.stack.first ?? ""
        let top = nav.stack.last ?? ""
        let h = heights[top] ?? 0
        let screen = UIScreen.main.bounds.height
        let fit: PresentationDetent = h <= 0 ? .medium : h + 110 < screen * 0.86 ? .height(h + 110) : .large
        NavigationStack(path: Binding(
            get: { Array(nav.stack.dropFirst()) },
            set: { path in while nav.stack.count - 1 > path.count { nav.back() } }
        )) {
            SheetPage27(key: root) { heights[root] = $0 }
                .id(root)
                .navigationDestination(for: String.self) { k in SheetPage27(key: k) { heights[k] = $0 } }
        }
        .presentationDetents([fit, .large], selection: $detent)
        .presentationDragIndicator(.visible)
        .presentationContentInteraction(.scrolls)
        .onChange(of: fit, initial: true) { _, f in withAnimation(.spring(duration: 0.35)) { detent = f } }
    }
}

/// One sheet page: the shared sheet content in a scroll view, the title and eyebrow in the navigation bar.
struct SheetPage27: View {
    let key: String
    let onHeight: (CGFloat) -> Void
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell

    var body: some View {
        let ctx = SheetCtx(s: m.s, live: m.live, m: m, nav: nav)
        let spec = buildSheet(key, ctx)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                spec?.content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20).padding(.bottom, 28)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { onHeight($0) }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(spec?.title ?? "")
        .navigationSubtitle(spec?.eyebrow ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Close", systemImage: "xmark", role: .close) { nav.close() }
            }
        }
        // A sheet whose subject is gone (a deleted service item) closes itself.
        .task(id: spec == nil) { if spec == nil { if nav.stack.count > 1 { nav.back() } else { nav.close() } } }
    }
}

/// Search as a page of Today: a glass search field, suggestions when empty, results grouped by kind.
struct SearchPage27: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.dismiss) private var dismiss
    @State private var q = ""
    @FocusState private var focused: Bool

    var body: some View {
        let s = m.s
        let groups = Finder.search(s, q)
        GPage("Search") {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").font(.body.weight(.semibold)).foregroundStyle(.secondary)
                TextField("Service, fuel, papers…", text: $q)
                    .focused($focused)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                    .onSubmit { if let h = groups.first?.hits.first { open(h) } }
                if !q.isEmpty {
                    Button("Clear", systemImage: "xmark.circle.fill") { q = "" }
                        .labelStyle(.iconOnly).foregroundStyle(.tertiary).buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16).frame(minHeight: 52)
            .glassEffect(.regular.interactive(), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.accentColor.opacity(focused ? 0.6 : 0), lineWidth: 1.5))

            if q.isBlank {
                GTitle("Try asking")
                GGroup(inset: 52) {
                    ForEach(Array(Finder.SUGGESTIONS.enumerated()), id: \.offset) { _, e in
                        Button { q = e.0 } label: {
                            HStack(spacing: 12) {
                                SymbolIcon(e.1, color: .accentColor).frame(width: 26)
                                Text(e.0).foregroundStyle(.primary).frame(maxWidth: .infinity, alignment: .leading)
                                Image(systemName: "arrow.up.left").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                            }
                            .padding(.horizontal, 14).padding(.vertical, 13)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(GPress())
                    }
                }
                GTitle("Settings")
                GGroup {
                    ForEach(Array(Finder.settingsShortcuts(s).enumerated()), id: \.offset) { _, h in hit(h) }
                }
            } else if groups.isEmpty {
                GPanel {
                    VStack(spacing: 10) {
                        Image(systemName: "magnifyingglass").font(.largeTitle).foregroundStyle(.secondary)
                        Text("No results for “\(q.trimmed)”").font(.headline).multilineTextAlignment(.center)
                        Text("Search looks through Waylink’s screens, settings and what you’ve saved. Try a simpler word.")
                            .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        HStack { ForEach(Array(Finder.TRY.prefix(3)), id: \.self) { w in GButton(title: w, kind: .secondary, small: true) { q = w } } }
                            .padding(.top, 4)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                }
            } else {
                ForEach(Array(groups.enumerated()), id: \.offset) { _, g in
                    GTitle(g.name)
                    GGroup { ForEach(Array(g.hits.enumerated()), id: \.offset) { _, h in hit(h) } }
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .task { try? await Task.sleep(nanoseconds: 350_000_000); focused = true }
    }

    private func hit(_ h: Found) -> some View {
        GRow(title: h.title, sub: h.sub, icon: h.icon) { open(h) }
    }

    private func open(_ h: Found) {
        if h.go.hasPrefix("place-go:") {
            let id = h.go.substringAfter(":")
            if let p = m.s.places.first(where: { $0.id == id }) {
                let src = NavSource.of(m.s.settings.navSource)
                _ = NavApps.go(src.readsNotifications ? src : NavSource.of("gmaps"), p.address.ifBlank(p.name), p.lat, p.lng)
            }
            return
        }
        if h.go.hasPrefix("page:") || h.go.hasPrefix("tab:") { dismiss() }
        DispatchQueue.main.async { nav.openKey(h.go) }
    }
}
