import SwiftUI
import WaylinkCore

/// Search as a page of its own. Empty, it offers questions to ask and settings worth a tap; typing shows results
/// grouped by kind; nothing found offers words to try. The matching is [Finder], all on the phone.
struct SearchPage: View {
    let onClose: () -> Void
    let go: (String) -> Void
    @EnvironmentObject var m: AppModel
    @Environment(\.w) private var c
    @State private var q = ""
    @FocusState private var focused: Bool

    var body: some View {
        let s = m.s
        let groups = Finder.search(s, q)
        let shortcuts = Finder.settingsShortcuts(s)
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                HStack(spacing: 10) {
                    Magnifier(color: c.ink3)
                    ZStack(alignment: .leading) {
                        if q.isEmpty { Txt("Ask or search", T.input, c.ink4, maxLines: 1).allowsHitTesting(false) }
                        TextField("", text: $q)
                            .tstyle(T.input).foregroundStyle(c.ink).tint(c.accent)
                            .focused($focused).submitLabel(.search)
                            .autocorrectionDisabled()
                            .onSubmit { if let h = groups.first?.hits.first { open(h) } else { focused = false } }
                            .onChange(of: q) { _, v in if v.count > 80 { q = String(v.prefix(80)) } }
                            .accessibilityLabel("Search Waylink")
                    }
                    if !q.isEmpty {
                        Ic("x", size: 16, tint: c.ink3).frame(width: 32, height: 32)
                            .pressable(label: "Clear search", scale: 0.9) { q = ""; focused = true }
                    }
                }
                .padding(.leading, 14).padding(.trailing, 8).frame(height: 48)
                .background(c.card, in: shape)
                .overlay(shape.strokeBorder(focused ? c.ink.opacity(0.5) : c.line, lineWidth: focused ? 1.5 : 1))
                CircleBtn("x", "Close search", flat: true) { close() }
            }
            .padding(.leading, 16).padding(.trailing, 10).padding(.top, 12).padding(.bottom, 4)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if q.isBlank {
                        SearchLabel("Try asking")
                        ListCard {
                            ForEach(Array(Finder.SUGGESTIONS.enumerated()), id: \.offset) { i, e in
                                if i > 0 { Hairline(start: 66) }
                                ListRow(e.0, icon: e.1, chevron: false, onClick: { q = e.0 })
                            }
                        }
                        SearchLabel("Settings")
                        ListCard {
                            ForEach(Array(shortcuts.enumerated()), id: \.offset) { i, h in
                                if i > 0 { Hairline(start: 66) }
                                ListRow(h.title, desc: h.sub, icon: h.icon, onClick: { open(h) })
                            }
                        }
                    } else if groups.isEmpty {
                        Gap(12)
                        VStack(alignment: .leading, spacing: 0) {
                            Txt("No results for “\(q.trimmed)”", T.rowTitle, c.ink)
                            Txt("Search looks through Waylink’s screens, settings and what you’ve saved. Try a simpler word:", T.rowSub, c.ink3).padding(.top, 4)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) { ForEach(Finder.TRY, id: \.self) { w in Chip(w) { q = w } } }
                            }
                            .padding(.top, 12)
                        }
                        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                        .background(c.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    } else {
                        ForEach(Array(groups.enumerated()), id: \.offset) { _, g in
                            SearchLabel(g.name)
                            ListCard {
                                ForEach(Array(g.hits.enumerated()), id: \.offset) { i, h in
                                    if i > 0 { Hairline(start: 66) }
                                    ListRow(h.title, desc: h.sub, icon: h.icon, onClick: { open(h) })
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(c.bg.ignoresSafeArea())
        .onAppear { focused = true }
    }

    private func close() { focused = false; onClose() }

    private func open(_ h: Found) {
        focused = false
        if h.go.hasPrefix("place-go:") {
            onClose()
            let id = h.go.substringAfter(":")
            if let p = m.s.places.first(where: { $0.id == id }) {
                let src = NavSource.of(m.s.settings.navSource)
                _ = NavApps.go(src.readsNotifications ? src : NavSource.of("gmaps"), p.address.ifBlank(p.name), p.lat, p.lng)
            }
        } else { go(h.go) }
    }
}

private struct SearchLabel: View {
    let text: String
    @Environment(\.w) private var c
    init(_ text: String) { self.text = text }
    var body: some View {
        Txt(text, T.eyebrow, c.ink3).padding(.leading, 6).padding(.top, 16).padding(.bottom, 8).accessibilityAddTraits(.isHeader)
    }
}
