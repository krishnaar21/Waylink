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
        let field = HStack(spacing: 10) {
            HStack(spacing: 10) {
                Magnifier(color: c.ink3)
                ZStack(alignment: .leading) {
                    if q.isEmpty { Txt("Ask or search", T.input, c.ink4, maxLines: 1).allowsHitTesting(false) }
                    TextField("", text: $q)
                        .tstyle(T.input).foregroundStyle(c.ink).tint(c.accent)
                        .focused($focused).submitLabel(.search)
                        .autocorrectionDisabled()
                        .onSubmit { remember(q); if let h = groups.first?.hits.first { open(h) } else { focused = false } }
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
            // A plain word instead of the round x, the way iOS search closes (Krishna, 12-22: the circle looked odd).
            Txt("Cancel", T.body.with(weight: 560), c.ink, maxLines: 1)
                .frame(height: 48).padding(.horizontal, 4)
                .pressable(label: "Close search", scale: 0.94) { close() }
        }
        VStack(spacing: 0) {
            // A handle says the page swipes down to close.
            Capsule().fill(c.inkA(0.18)).frame(width: 38, height: 5).padding(.top, 8).padding(.bottom, 4)
                .frame(maxWidth: .infinity).contentShape(Rectangle())
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if q.isBlank {
                        if !recent.isEmpty {
                            Gap(12)
                            ListCard(title: "Recent") {
                                ForEach(Array(recent.enumerated()), id: \.offset) { i, r in
                                    if i > 0 { Hairline(start: 66) }
                                    ListRow(r, icon: "clock", chevron: false, onClick: { q = r }) {
                                        Ic("x", size: 15, tint: c.ink4).frame(width: 36, height: 36)
                                            .pressable(label: "Remove \(r)", scale: 0.9) { forget(r) }
                                    }
                                }
                            }
                            Gap(8)
                        }
                        Gap(12)
                        ListCard(title: "Try asking") {
                            ForEach(Array(Finder.SUGGESTIONS.enumerated()), id: \.offset) { i, e in
                                if i > 0 { Hairline(start: 66) }
                                ListRow(e.0, icon: e.1, chevron: false, onClick: { q = e.0 })
                            }
                        }
                        Gap(20)
                        ListCard(title: "Settings") {
                            ForEach(Array(shortcuts.enumerated()), id: \.offset) { i, h in
                                if i > 0 { Hairline(start: 66) }
                                ListRow(h.title, desc: h.sub, icon: h.icon, onClick: { open(h) })
                            }
                        }
                    } else if groups.isEmpty {
                        Gap(12)
                        VStack(alignment: .leading, spacing: 0) {
                            Txt("No results for “\(q.trimmed)”", T.rowTitle, c.ink)
                            Txt("Try a simpler word:", T.rowSub, c.ink3).padding(.top, 4)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) { ForEach(Finder.TRY, id: \.self) { w in Chip(w) { q = w } } }
                            }
                            .padding(.top, 12)
                        }
                        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                        .background(c.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    } else {
                        ForEach(Array(groups.enumerated()), id: \.offset) { i0, g in
                            Gap(i0 == 0 ? 12 : 20)
                            ListCard(title: g.name) {
                                ForEach(Array(g.hits.enumerated()), id: \.offset) { i, h in
                                    if i > 0 { Hairline(start: 66) }
                                    ListRow(h.title, desc: h.sub, icon: h.icon, onClick: { remember(q); open(h) })
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 16)
            }
            .trackScroll($top)
            .scrollDismissesKeyboard(.interactively)
            // The field sits at the foot, just above the keyboard, where the thumb is (Krishna, 12-22).
            field
                .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 10)
                .background(c.bg)
                .overlay(alignment: .top) { Rectangle().fill(c.line.opacity(0.6)).frame(height: 1) }
        }
        .background(c.bg.ignoresSafeArea())
        .offset(y: max(0, pull))
        // A long swipe down closes search (Krishna, 12-22); short ones spring back. Only from the top of the list.
        .simultaneousGesture(
            DragGesture(minimumDistance: 14)
                .onChanged { g in
                    guard top <= 1, g.translation.height > 0, abs(g.translation.width) < g.translation.height else { return }
                    if pull == 0 { focused = false }
                    pull = g.translation.height * 0.6
                }
                .onEnded { g in
                    let far = pull > 110 || (pull > 40 && g.predictedEndTranslation.height > 380)
                    if far { close() } else { withAnimation(Motion.spring(260)) { pull = 0 } }
                }
        )
        .onAppear { focused = true; recent = Self.loadRecent() }
    }

    @State private var pull: CGFloat = 0
    @State private var top: CGFloat = 0
    @State private var recent: [String] = []

    // The last 3 searches, kept on the phone (Krishna, 12-22).
    private static let recentKey = "recentSearches"
    static func loadRecent() -> [String] { Array((UserDefaults.standard.stringArray(forKey: recentKey) ?? []).prefix(3)) }
    private func remember(_ text: String) {
        let t = text.trimmed
        guard !t.isEmpty else { return }
        let next = Array(([t] + recent.filter { $0.caseInsensitiveCompare(t) != .orderedSame }).prefix(3))
        recent = next
        UserDefaults.standard.set(next, forKey: Self.recentKey)
    }
    private func forget(_ text: String) {
        recent.removeAll { $0 == text }
        UserDefaults.standard.set(recent, forKey: Self.recentKey)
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
