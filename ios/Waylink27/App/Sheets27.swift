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

/// Search as a page of Today: the system search field, suggestions when empty, results grouped by kind.
struct SearchPage27: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.dismiss) private var dismiss
    @State private var q = ""
    @State private var active = true

    var body: some View {
        let s = m.s
        let groups = Finder.search(s, q)
        List {
            if q.isBlank {
                Section("Try asking") {
                    ForEach(Array(Finder.SUGGESTIONS.enumerated()), id: \.offset) { _, e in
                        Button { q = e.0 } label: { Label { Text(e.0) } icon: { SymbolIcon(e.1, color: .accentColor) } }
                            .foregroundStyle(.primary)
                    }
                }
                Section("Settings") {
                    ForEach(Array(Finder.settingsShortcuts(s).enumerated()), id: \.offset) { _, h in hit(h) }
                }
            } else if groups.isEmpty {
                ContentUnavailableView {
                    Label("No results for “\(q.trimmed)”", systemImage: "magnifyingglass")
                } description: {
                    Text("Search looks through Waylink’s screens, settings and what you’ve saved. Try a simpler word.")
                } actions: {
                    HStack { ForEach(Array(Finder.TRY.prefix(3)), id: \.self) { w in Button(w) { q = w }.buttonStyle(.glass) } }
                }
                .listRowBackground(Color.clear)
            } else {
                ForEach(Array(groups.enumerated()), id: \.offset) { _, g in
                    Section(g.name) { ForEach(Array(g.hits.enumerated()), id: \.offset) { _, h in hit(h) } }
                }
            }
        }
        .navigationTitle("Search")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $q, isPresented: $active, placement: .navigationBarDrawer(displayMode: .always), prompt: "Service, fuel, papers…")
        .onSubmit(of: .search) { if let h = groups.first?.hits.first { open(h) } }
    }

    private func hit(_ h: Found) -> some View {
        Button { open(h) } label: {
            HStack(spacing: 14) {
                RowIcon(key: h.icon)
                VStack(alignment: .leading, spacing: 1) {
                    Text(h.title).foregroundStyle(.primary)
                    if let sub = h.sub { Text(sub).font(.footnote).foregroundStyle(.secondary) }
                }
            }
        }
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
