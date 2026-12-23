import SwiftUI
import UIKit
import WaylinkCore

/// Three tabs in the bar (Krishna, 2026-12-12): Today, Ride (Route and Rides on one page) and Bike (Logbook, Fuel,
/// Garage). Alerts opens from the bell on Today; Settings from the round button at the bar's end.
enum Tab: String, CaseIterable, Identifiable {
    case today, ride, bike, alerts, settings
    var id: String { rawValue }
    var label: String { ["today": "Today", "ride": "Ride", "bike": "Bike", "alerts": "Alerts", "settings": "Settings"][rawValue]! }
    var icon: String { self == .ride ? "route" : rawValue }
    var inBar: Bool { self == .today || self == .ride || self == .bike }
    /// The tabs in the bar, in order. Pill and Classic add Settings at the end, as they have no round button.
    static let bar: [Tab] = [.today, .ride, .bike]
    /// A tab by key; the old Route and Rides keys both open Ride.
    static func of(_ key: String) -> Tab? {
        switch key {
        case "route", "trips", "rides": return .ride
        case "logbook", "fuel", "garage": return .bike
        default: return Tab(rawValue: key)
        }
    }
}

/// Room the tab bar takes at the bottom of every page.
let TABBAR_H: CGFloat = 88
/// Floating bar sizes, 10 % up from 64 / 54 / 68 (Krishna, 12-13).
let BAR_H: CGFloat = 70
let BAR_CIRCLE: CGFloat = 60
let BAR_ITEM: CGFloat = 75

let PAGES: Set<String> = ["logbook", "fuel", "profile"]

/// A sheet: its headline, a small eyebrow, and what it shows.
struct SheetSpec {
    let title: String
    let eyebrow: String?
    let content: AnyView
    /// A floor for the content's height, for sheets whose lists load in (Krishna, 12-19: they jumped as results came).
    var minHeight: CGFloat = 0
    init<V: View>(_ title: String, _ eyebrow: String? = nil, minHeight: CGFloat = 0, @ViewBuilder content: () -> V) {
        self.title = title; self.eyebrow = eyebrow; self.minHeight = minHeight; self.content = AnyView(VStack(alignment: .leading, spacing: 0) { content() })
    }
    /// The floor for a sheet with a list that loads or filters: about half the screen.
    @MainActor static var listHeight: CGFloat { (UIScreen.main.bounds.height * 0.42).rounded() }
}

/// Where the app is: tab, pushed page, open sheets (newest last) and search. The Android AppRoot's remembered state.
@MainActor
final class Shell: ObservableObject {
    @Published var tab: Tab = .today
    /// The last bar tab, so closing Settings or Alerts goes back to it.
    @Published var backTab: Tab = .today
    @Published var page: String? = nil
    @Published private(set) var stack: [String] = []
    @Published var searching = false
    /// The last screen change was a push onto an inner page (slides in from the side) rather than a tab change.
    @Published private(set) var pushed = false
    weak var m: AppModel?

    // SheetNav
    func open(_ key: String) { withAnimation(Motion.spring(400)) { stack.append(key) } }
    func back() { withAnimation(Motion.spring(400)) { _ = stack.popLast() } }
    func close() { withAnimation(Motion.easeIn(300)) { stack = [] } }
    /// Back to [key] if it's in the stack (a list under an editor), else closes every sheet.
    func backTo(_ key: String) {
        if let i = stack.firstIndex(of: key) { withAnimation(Motion.spring(400)) { stack = Array(stack.prefix(i + 1)) } } else { close() }
    }
    func openSheet(_ key: String) { withAnimation(Motion.spring(500)) { stack = [key] } }
    func help(_ key: String) { openSheet("help:\(key)") }

    func goPage(_ key: String?) {
        let push = key != nil && page == nil
        pushed = push
        withAnimation(push ? Motion.spring(450) : Motion.ease(200)) { page = key }
    }
    func goTab(_ t: Tab) {
        pushed = false
        withAnimation(Motion.ease(200)) { page = nil; tab = t }
        if t.inBar { backTab = t }
    }
    /// Back from an inner page or Alerts with no animation of its own: the interactive back slide has already moved it.
    func popNow() {
        pushed = false
        if page != nil { page = nil } else if tab == .alerts { tab = backTab }
    }
    /// From an extra sheet: close the sheets and show an inner page.
    func showPage(_ key: String) { stack = []; goPage(key) }

    /// Recording and parking ask for location the first time; the simulated bike needs none.
    func needLocation(_ then: @escaping () -> Void) {
        let loc = Location.shared
        if m?.live.simulated == true || loc.allowed { then(); return }
        if loc.undetermined {
            loc.ask { [weak self] in
                if loc.allowed { then() } else { self?.m?.toast("Location is off. Allow it in iOS Settings, or use the simulated bike.") }
            }
        } else {
            m?.toast("Location is off. Allow it in iOS Settings, or use the simulated bike.")
        }
    }

    func beginRec() { needLocation { [weak self] in self?.m?.startRecording() } }
    /// Start ride (Krishna, 12-13): records the ride and opens the riding screen.
    func beginRide() { needLocation { [weak self] in self?.m?.startRecording(); self?.m?.openRideMode(true) } }

    /// Quick Actions and search targets: "tab:<key>", "page:<key>", "record", "ride", "weather", "search", else a sheet key.
    func openKey(_ key: String) {
        guard let m else { return }
        if key.hasPrefix("tab:") { if let t = Tab.of(String(key.dropFirst(4))) { goTab(t) } }
        else if key.hasPrefix("page:") { goPage(String(key.dropFirst(5))) }
        else if key == "record" { beginRec() }
        else if key == "ride" { m.openRideMode(true) }
        else if key == "weather" { openWeather() }
        else if key == "search" { withAnimation(Motion.spring(260)) { searching = true } }
        else if key == "fuel-go" { needLocation { m.goNearestPump() } }
        else if key.hasPrefix("layout:") { m.setTileLayout(String(key.dropFirst(7))) }
        else { openSheet(key) }
    }

    func openWeather() {
        guard let m else { return }
        if case .ready = m.live.weather {} else { m.refreshWeather() }
        openSheet("weather")
    }
}

/// What every sheet builder gets: the state, the live readings, the model for actions and the shell for moving around.
struct SheetCtx {
    let s: AppState
    let live: Live
    let m: AppModel
    let nav: Shell
    var f: Fmt { Fmt(s.country.locale) }
}

/// The app's root: onboarding or the main screens, with the developer previews, loading screen, splash and toasts over them.
struct RootView: View {
    @EnvironmentObject var m: AppModel
    @StateObject private var nav = Shell()
    @Environment(\.w) private var c
    @Environment(\.scenePhase) private var phase

    var body: some View {
        let s = m.s, live = m.live
        ZStack {
            c.bg.ignoresSafeArea()
            Grain().ignoresSafeArea()
            Group {
                if !s.onboarded {
                    Onboarding(s: s, preview: false).transition(.opacity)
                } else {
                    MainView().environmentObject(nav).transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.26), value: s.onboarded)
            // Developer: onboarding as a preview over the app. Nothing it asks is saved.
            if live.onbTest && s.onboarded {
                ZStack { c.bg.ignoresSafeArea(); Grain().ignoresSafeArea(); Onboarding(s: freshState(), preview: true) }
                    .transition(.opacity.animation(.easeInOut(duration: 0.26)))
            }
            if let text = live.loading {
                LoadingScreen(text: text).transition(.opacity.animation(.easeInOut(duration: 0.25)))
                    .task(id: text) { try? await Task.sleep(nanoseconds: 3_200_000_000); m.hideLoading() }
            }
            // The splash: 2 s at launch, 6 s (or a tap) from Developer; fades out over .35 s.
            if live.splash > 0 {
                Splash(replay: live.splash) { m.hideSplash() }
                    .transition(.asymmetric(insertion: .identity, removal: .opacity.animation(.easeOut(duration: 0.35))))
                    .task(id: live.splash) { try? await Task.sleep(nanoseconds: live.splash == 1 ? 2_050_000_000 : 6_000_000_000); m.hideSplash() }
                    .zIndex(5)
            }
            ToastHost(toast: live.toast) { m.clearToast() }.zIndex(6)
        }
        .onAppear { nav.m = m }
        // Free riders and Friends: Google's consent check, then AdMob. Never during CI screenshots.
        .task(id: s.onboarded && !s.settings.adFree) {
            if s.onboarded && !s.settings.adFree && Launch.shot == nil { AdMobHost.shared.consentAndStart() }
            if s.settings.adFree { AdMobHost.shared.clear() }
        }
        // A ride or route cut short by closing the app: ask whether to carry on.
        .task {
            guard Launch.shot == nil else { return }
            try? await Task.sleep(for: .seconds(2.4))
            if m.s.onboarded && m.keptRide != nil { nav.openSheet("ride-resume") }
        }
        // A tap on the live turn (lock screen or Dynamic Island) opens the ride (waylink://ride).
        .onOpenURL { u in if u.scheme == "waylink" && u.host == "ride" { nav.page = nil; nav.goTab(.ride) } }
        // CI screenshots: open the screen or sheet asked for at launch.
        .onReceive(NotificationCenter.default.publisher(for: .waylinkShot)) { n in
            guard let k = n.object as? String else { return }
            if k == "sheet:svc" { if let it = m.s.vehicle.service.last { nav.openSheet("svc:\(it.id)") } }
            else if k == "sheet:trip" { if let t = m.s.vehicle.trips.max(by: { $0.start < $1.start }) { nav.openSheet("trip-detail:\(t.id)") } }
            else if k == "sheet:trip-delete" { if let t = m.s.vehicle.trips.max(by: { $0.start < $1.start }) { nav.openSheet("trip-detail:\(t.id)"); nav.open("trip-delete:\(t.id)") } }
            else if k == "search" { nav.openKey("search") }
            else if k.hasPrefix("sheet:") { nav.openSheet(String(k.dropFirst(6))) } else { nav.openKey(k.contains(":") ? k : "tab:" + k) }
        }
        .onChange(of: phase) { _, p in m.onForeground(p == .active) }
    }
}

private struct MainView: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    @State private var wasSlow = true
    @State private var tapTab: Tab? = nil
    @State private var lastTap: TimeInterval = 0
    @StateObject private var fold = BarFold()
    /// The home indicator's room, read by SwiftUI itself. Asking UIKit for the window's insets while SwiftUI draws
    /// froze every redraw after launch (taps landed, the screen never changed).
    @State private var safeBottom: CGFloat = 0
    /// The interactive back slide (iOS style): how far the top page has moved right, following the finger.
    @State private var backDx: CGFloat = 0
    /// Phones with a home indicator: the tab bar and + sit 20 pt into its room, as on Android's gesture bar.
    private var tabDrop: CGFloat { safeBottom > 0 ? 20 : 0 }

    var body: some View {
        let s = m.s, live = m.live
        let key = nav.page ?? nav.tab.rawValue
        let riding = nav.tab == .ride && nav.page == nil && live.nav != nil
        let shownTab: Tab = nav.page == "logbook" || nav.page == "fuel" ? .bike : nav.page == "profile" || nav.page?.hasPrefix("set:") == true ? .settings : nav.tab
        // Alerts has no tab of its own: the bar shows Today, where its bell lives.
        let barTab: Tab = shownTab == .alerts ? .today : shownTab
        let order: [Tab] = s.settings.tabBar == "float" ? Tab.bar : Tab.bar + [.settings]
        // Inner pages and Alerts show only the back circle (Krishna, 2026-12-13).
        let inner = nav.page != nil || nav.tab == .alerts
        ZStack {
            PullToRefresh(enabled: nav.stack.isEmpty && !live.rideMode, onRefresh: { if nav.page == nil { m.pullRefresh(tab: nav.tab.rawValue) } }) {
                ZStack {
                    // Under the page while it slides back: the page you go back to, 30 % behind and lightly shaded,
                    // like UINavigationController's pop (Krishna, 12-13: the back gesture didn't follow the system).
                    if backDx > 0, let prev = prevKey {
                        let w = UIScreen.main.bounds.width
                        screen(prev).id("under-\(prev)")
                            .background { ZStack { c.bg; Grain() }.ignoresSafeArea() }
                            .overlay(Color.black.opacity(0.06 * Double(1 - backDx / w)).ignoresSafeArea())
                            .offset(x: -(w - backDx) * 0.3)
                            .allowsHitTesting(false)
                            .transition(.identity)
                    }
                    screen(key).id(key)
                        .background { ZStack { c.bg; Grain() }.ignoresSafeArea() }
                        .shadow(color: .black.opacity(backDx > 0 ? 0.1 : 0), radius: 12, x: -3)
                        .offset(x: backDx)
                        .zIndex(nav.pushed ? 1 : 0)
                        .transition(nav.pushed ? .pushIn : .fadeIn)
                }
                .overlay(alignment: .leading) {
                    if canPop {
                        Color.clear.frame(width: 24).contentShape(Rectangle())
                            .gesture(
                                DragGesture(minimumDistance: 6, coordinateSpace: .global)
                                    .onChanged { v in
                                        guard v.translation.width > abs(v.translation.height) || backDx > 0 else { return }
                                        if backDx == 0 { PageRise.skip() }
                                        backDx = max(0, v.translation.width)
                                    }
                                    .onEnded { v in
                                        let w = UIScreen.main.bounds.width
                                        if backDx > w * 0.33 || (backDx > 0 && v.predictedEndTranslation.width > w * 0.5) { popAnimated(fast: true) }
                                        else { withAnimation(Motion.spring(320)) { backDx = 0 } }
                                    }
                            )
                            .accessibilityHidden(true)
                    }
                }
                .environment(\.barFold, s.settings.tabBar == "float" ? fold : nil)
                .environment(\.barBack, s.settings.tabBar == "float" && inner)
            }
            .onChange(of: key) { _, _ in fold.set(false) }
            VStack { Spacer(); TabBar(current: tapTab ?? barTab, fold: fold, sub: inner, onBack: { popAnimated() }, onSwipe: { dir in
                if let t = order.getOrNull((order.firstIndex(of: barTab) ?? -1) + dir) { m.uiSwipe(dir); select(t) }
            }, onCircle: {
                // The round button: + opens Quick actions on Today; elsewhere it opens Settings, and closes it again.
                if barTab == .today && nav.page == nil { withAnimation(Motion.spring(260)) { nav.searching = true } }
                else if barTab == .settings { nav.goTab(nav.backTab) }
                else { nav.goTab(.settings) }
            }, onCircleLong: { nav.goTab(.settings) }, fab: pageFab, quiet: nav.tab == .ride && nav.page == nil && live.nav != nil) { t in
                let now = Date().timeIntervalSince1970
                // Tap Today twice to search (Krishna, 2026-12-12).
                if t == .today && barTab == .today && nav.page == nil && now - lastTap < 0.35 { withAnimation(Motion.spring(260)) { nav.searching = true } }
                else if t != barTab || nav.tab != t { select(t) }
                else if nav.page != nil { nav.goPage(nil) }
                lastTap = now
            } }
            // Laid out inside the safe area (so it stays tappable), then nudged down into the home indicator's room.
            // The keyboard covers it rather than lifting it up the page.
            .offset(y: tabDrop)
            .ignoresSafeArea(.keyboard, edges: .bottom)
            // Riding (Krishna, 12-21): no tab bar, just a floating back button and End in the bottom corners.
            .opacity(riding ? 0 : 1).allowsHitTesting(!riding)
            if riding {
                VStack {
                    Spacer()
                    HStack {
                        CircleBtn("back", "Back to Today", size: 56, iconSize: 24) { nav.goTab(.today) }
                            .shadow(color: c.dark ? .clear : c.ink.opacity(0.14), radius: 12, y: 5)
                        Spacer()
                        // The back button's look, with End in the theme's red: readable in light and dark (Krishna, 12-21).
                        HStack(spacing: 6) {
                            Ic("stop", size: 18, tint: c.red)
                            Txt("End", T.body.with(size: 16, weight: 650), c.red)
                        }
                        .padding(.horizontal, 20).frame(height: 56)
                        .background(c.card, in: Capsule())
                        .overlay(Capsule().strokeBorder(c.line, lineWidth: 1))
                        .shadow(color: c.dark ? .clear : c.ink.opacity(0.14), radius: 12, y: 5)
                        .pressable(label: "End route", scale: 0.92) { nav.openSheet("nav-end") } // asks first
                    }
                    .padding(.horizontal, 20).padding(.bottom, 8)
                }
                .offset(y: tabDrop)
                .transition(.opacity)
            }
            livePill
            if nav.searching && !live.rideMode {
                SearchPage(onClose: { withAnimation(.easeOut(duration: 0.14)) { nav.searching = false } }) { k in
                    nav.searching = false; nav.openKey(k)
                }
                .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 24)).animation(Motion.spring(260)), removal: .opacity.animation(.easeOut(duration: 0.14))))
                .zIndex(2)
            }
            SheetHost().zIndex(3)
            if live.rideMode {
                RideMode(s: s, live: live, onSettings: { m.gotoRiding(); nav.goTab(.settings); nav.goPage("set:riding") }) { m.openRideMode(false) }
                    .transition(.opacity.animation(.easeInOut(duration: 0.2))).zIndex(4)
            }
            if let call = live.call {
                CallOverlay(call: call, onAnswer: m.answerCall, onDecline: m.declineCall, onEnd: m.endCall)
                    .transition(.opacity.animation(.easeInOut(duration: 0.2))).zIndex(4)
            }
            // The crash countdown sits over everything, calls included.
            if let since = live.crash { CrashOverlay(s: s, since: since, test: live.crashTest, ok: m.crashOk, callNow: m.callForHelp).zIndex(5) }
        }
        // Swipe in from the left edge to go back: a sheet first, then search, then an inner page (Android's back).
        .background(
            GeometryReader { g in
                Color.clear
                    .onAppear { safeBottom = g.safeAreaInsets.bottom }
                    .onChange(of: g.safeAreaInsets.bottom) { _, b in safeBottom = b }
            }
            .ignoresSafeArea(.keyboard)
        )
        // Sheets and search keep the plain edge swipe; pages slide back with the finger (above).
        .edgeBack((!nav.stack.isEmpty || nav.searching) && !live.rideMode && live.call == nil && live.crash == nil) {
            if !nav.stack.isEmpty { nav.stack.count > 1 ? nav.back() : nav.close() }
            else if nav.searching { withAnimation(.easeOut(duration: 0.14)) { nav.searching = false } }
        }
        // Ride mode opens by itself when you pass 15 km/h, if that's switched on.
        .onChange(of: live.speed) { _, v in
            let fast = v > 15
            if fast && wasSlow && s.settings.autoRide && !live.rideMode { m.openRideMode(true) }
            wasSlow = !fast
        }
        // After the first link, ask once whether rides should start by themselves (web auto-ask).
        .task(id: live.link) {
            guard live.link == .connected, !s.settings.autoAsked, m.takeAutoAsk() else { return }
            try? await Task.sleep(nanoseconds: 900_000_000)
            if nav.stack.isEmpty { nav.openSheet("auto-ask") }
        }
        // Once a day, with no bike linked or paired, Today offers to pair (web pair-intro nudge).
        .task(id: nav.tab) {
            guard !Launch.uitest, nav.tab == .today, s.onboarded, live.scenario == nil, s.vehicle.bike.id == nil, live.link == .idle else { return }
            let d0 = LocalDay.today(); let day = "\(d0.year)-\(d0.month)-\(d0.day)"
            if UserDefaults.standard.string(forKey: "pair-nudge") == day { return }
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            if Task.isCancelled { return }
            if nav.stack.isEmpty && nav.page == nil { UserDefaults.standard.set(day, forKey: "pair-nudge"); nav.openSheet("pair-intro") }
        }
        // A sheet asked for from outside the tabs, e.g. "Pair your bike" at the end of onboarding.
        .task(id: live.ask) {
            guard let a = live.ask else { return }
            try? await Task.sleep(nanoseconds: 350_000_000)
            nav.openSheet(a); m.clearAsk()
        }
        // The screen stays on while a ride records, so GPS keeps flowing.
        .onChange(of: live.rec != nil || (live.rideMode && s.settings.wakeLock), initial: true) { _, on in UIApplication.shared.isIdleTimerDisabled = on }
    }

    /// The tapped tab lights up on the very next frame; the screen swaps one frame later.
    private func select(_ t: Tab) {
        tapTab = t
        DispatchQueue.main.async { nav.goTab(t); tapTab = nil }
    }

    /// The screen a back goes to: the tab under an inner page, or the last tab under Alerts.
    private var prevKey: String? {
        if nav.page != nil { return nav.tab.rawValue }
        if nav.tab == .alerts { return nav.backTab.rawValue }
        return nil
    }
    private var canPop: Bool {
        prevKey != nil && nav.stack.isEmpty && !nav.searching && !m.live.rideMode && m.live.call == nil && m.live.crash == nil
    }
    /// Slides the page off to the right over the one beneath, then swaps without a second animation.
    private func popAnimated(fast: Bool = false) {
        guard prevKey != nil else { return }
        if Motion.still { nav.popNow(); backDx = 0; return }
        PageRise.skip()
        if backDx == 0 { backDx = 0.5 }
        if fast { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
        withAnimation(.timingCurve(0.2, 0.8, 0.3, 1, duration: fast ? 0.22 : 0.34)) { backDx = UIScreen.main.bounds.width } completion: {
            var t = Transaction(); t.disablesAnimations = true
            PageRise.skip()
            withTransaction(t) { nav.popNow(); backDx = 0 }
        }
    }

    /// Inner pages whose main action is adding something: the + sits in the bar's round button.
    private var pageFab: (label: String, go: () -> Void)? {
        let nav = nav
        switch nav.page {
        case "logbook": return ("Add reminder", { nav.openSheet("svc-edit:new") })
        case "fuel": return ("Log fuel", { nav.openSheet("fuel:new") })
        default: return nil
        }
    }

    @ViewBuilder private func screen(_ key: String) -> some View {
        switch key {
        case "logbook": LogbookScreen()
        case "fuel": FuelScreen()
        case "profile": ProfileScreen()
        case let k where k.hasPrefix("set:"): SettingsPage(key: k)
        case "today": TodayScreen()
        // Ride: plan a route on top, then your rides on the same page (Krishna, 2026-12-12).
        case "ride": RouteScreen(rides: true)
        case "bike": BikeScreen()
        case "settings": SettingsScreen()
        default: AlertsScreen()
        }
    }

    /// .live-pill: while a ride records (or a route runs), a dark pill in the page header shows km and time.
    @ViewBuilder private var livePill: some View {
        let live = m.live
        let on = (live.nav != nil || live.rec != nil) && !live.rideMode && nav.page == nil && nav.stack.isEmpty &&
            !(nav.tab == .ride || nav.tab == .today)
        VStack {
            HStack {
                Spacer()
                if on {
                    LivePill(live: live) { nav.goTab(.ride) }
                        .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.8)).animation(Motion.spring(350)), removal: .opacity.animation(.easeOut(duration: 0.16))))
                }
            }
            // On Today it sits in the header row itself, beside the bell; elsewhere it takes the header's top corner.
            .padding(.top, 22).padding(.trailing, 20)
            Spacer()
        }
        .animation(Motion.spring(350), value: on)
    }

    // Quick actions open from the All shortcut on Today; the old + button is gone (Krishna, 2026-12-12).
}

private struct FadeOffset: ViewModifier {
    let a: Double, x: CGFloat, y: CGFloat
    func body(content: Content) -> some View { content.opacity(a).offset(x: x, y: y) }
}

extension AnyTransition {
    /// iOS push (Krishna, 12-13): the new page slides in from the right edge over the old one, which drifts 30 % left.
    static var pushIn: AnyTransition {
        let w = UIScreen.main.bounds.width
        return .asymmetric(insertion: .modifier(active: FadeOffset(a: 1, x: w, y: 0), identity: FadeOffset(a: 1, x: 0, y: 0)).animation(Motion.spring(420)),
                           removal: .modifier(active: FadeOffset(a: 0.9, x: -w * 0.3, y: 0), identity: FadeOffset(a: 1, x: 0, y: 0)).animation(Motion.spring(420)))
    }
    /// .view.fade-in: up from a few points and part-visible, so a tab tap reads as instant.
    static var fadeIn: AnyTransition {
        .asymmetric(insertion: .modifier(active: FadeOffset(a: 0.25, x: 0, y: 6), identity: FadeOffset(a: 1, x: 0, y: 0)).animation(Motion.ease(200)),
                    removal: .opacity.animation(.linear(duration: Motion.still ? 0 : 0.06)))
    }
}

/// One sheet host. The top of the stack shows; sheets under it keep what was typed into them.
private struct SheetHost: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c

    var body: some View {
        let ctx = SheetCtx(s: m.s, live: m.live, m: m, nav: nav)
        let specs = nav.stack.map { ($0, buildSheet($0, ctx)) }
        let top = specs.last
        // Dismissing an explainer stacked on another sheet goes back to that sheet; anything else closes all.
        let info = top != nil && specs.count > 1 && (top!.0.hasPrefix("help:") || top!.0.hasPrefix("cluster:"))
        ZStack(alignment: .bottom) {
            if !specs.isEmpty {
                c.backdrop.ignoresSafeArea()
                    .onTapGesture { info ? nav.back() : nav.close() }
                    .transition(.opacity.animation(.easeOut(duration: 0.3)))
                    .accessibilityHidden(true)
                SheetFrame(title: top?.1?.title ?? "", key: top?.0 ?? "", minH: top?.1?.minHeight ?? 0, onBack: specs.count > 1 ? { nav.back() } : nil, onClose: { info ? nav.back() : nav.close() }) {
                    ZStack(alignment: .topLeading) {
                        ForEach(Array(specs.enumerated()), id: \.element.0) { i, e in
                            let isTop = i == specs.count - 1
                            (e.1?.content ?? AnyView(EmptyView()))
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(height: isTop ? nil : 0, alignment: .top)
                                // Only sheets underneath are cut to nothing; the top one keeps its cards' soft shadows,
                                // which a plain clip cut into a grey box at the sides (Krishna, 12-19).
                                .mask(Rectangle().padding(isTop ? -60 : 0))
                                .opacity(isTop ? 1 : 0).allowsHitTesting(isTop).accessibilityHidden(!isTop)
                        }
                    }
                }
                .transition(.move(edge: .bottom))
            }
        }
        .animation(Motion.spring(400), value: nav.stack)
        .task(id: nav.stack) {
            // A sheet whose subject is gone (a deleted service item) closes itself.
            if let t = specs.last, t.1 == nil { nav.back() }
        }
    }
}

/// Every sheet the app can show, by key ("svc:<id>", "help:reminders", "garage").
@MainActor
func buildSheet(_ key: String, _ x: SheetCtx) -> SheetSpec? {
    if let v = logbookSheet(key, x) { return v }
    if let v = fuelSheet(key, x) { return v }
    if let v = rideSheet(key, x) { return v }
    if let v = settingsSheet(key, x) { return v }
    if let v = devSheet(key, x) { return v }
    if let v = linkSheet(key, x) { return v }
    if let v = extraSheet(key, x) { return v }
    if let v = routeSheet(key, x) { return v }
    if let v = navSheet(key, x) { return v }
    let arg = key.substringAfter(":", "")
    let s = x.s, nav = x.nav, m = x.m
    switch key.substringBefore(":") {
    case "garage":
        return SheetSpec("Your bikes", "Garage") {
            GarageList(onPick: { m.switchVehicle($0); nav.close() }, onAdd: { nav.open("vehicle:new") })
        }
    case "sos":
        return SheetSpec("SOS", "Emergency · \(s.country.name)") { SosSheet(s: s, nearby: { nav.open("nearby:hospital") }) { nav.close(); nav.showPage("profile") } }
    case "clear":
        let wa = arg == "clear-wa"
        let n = wa ? s.alerts.wa.count : s.alerts.missed.count
        return SheetSpec(wa ? "Clear WhatsApp alerts?" : "Clear missed calls?", "Alerts") {
            Gap(12)
            Lead("\(plural(n, wa ? "chat" : "call", wa ? "chats" : "calls")) will be cleared from Waylink and your bike.")
            Gap(24)
            Btn("Clear", kind: .danger, fill: true) { if wa { m.clearWa() } else { m.clearMissed() }; nav.close() }
            Gap(8)
            Btn("Keep them", kind: .line, fill: true) { nav.close() }
        }
    case "ride-to":
        // Ride again asks first (Krishna, 12-22): "lat|lng|name", or "||words" to search for.
        let parts = arg.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 3 else { return nil }
        let lat = Double(parts[0]), lng = Double(parts[1]), name = parts[2]
        let (head, rest) = placeParts(name)
        return SheetSpec("Ride to \(head)?", "Ride again") {
            Gap(12)
            Lead(rest.isEmpty ? "Waylink plans the way from where you are and sends each turn to your bike." : "\(rest). Waylink plans the way from where you are and sends each turn to your bike.")
            Gap(24)
            Btn("Ride with Waylink", icon: "nav", fill: true) {
                nav.close()
                // Planning takes a few seconds: say so at once, then En route opens when the way is found.
                m.toast("Finding your route to \(head)…", log: "Finding a route")
                if let lat, let lng { m.rideWithWaylink(lat: lat, lng: lng, name: name) } else { m.rideWithWaylink(query: name) }
            }
            Gap(8)
            Btn("Not now", kind: .soft, fill: true) { nav.close() }
        }
    case "ride-resume":
        // Waylink was closed mid-ride (Krishna, 12-22): ask whether to carry on, since iOS can't keep a closed app going.
        guard let k = m.keptRide else { return nil }
        let what: String = {
            var parts: [String] = []
            if let r = k.rec { parts.append("recording a ride (\(m.fmt().num(r.km, 1)) km so far)") }
            if let n = k.route { parts.append("on your way to \(n.name)") }
            return parts.joined(separator: " and ")
        }()
        return SheetSpec("Carry on your ride?", "Waylink was closed") {
            Gap(12)
            Lead("You were \(what) when Waylink was closed. Carry on from here, or end it\(k.rec != nil ? " and keep what you rode" : "").")
            Gap(24)
            Btn("Carry on", icon: "play", fill: true) { nav.close(); m.resumeKeptRide(); nav.goTab(.ride) }
            Gap(8)
            Btn(k.rec != nil ? "End and save" : "End route", kind: .soft, fill: true) { nav.close(); m.endKeptRide() }
        }
    case "nav-end":
        return SheetSpec("End this route?", "Navigation") {
            Gap(12)
            Lead("Turns stop on the phone and the bike. Your ride keeps recording if it is on.")
            Gap(24)
            Btn("End route", kind: .danger, fill: true) { nav.close(); m.endNav(); m.toast("Navigation ended.") }
            Gap(8)
            Btn("Keep going", kind: .soft, fill: true) { nav.close() }
        }
    case "alert-item":
        // A notification on Alerts opens what it was (Krishna, 12-13: taps went nowhere).
        let parts = arg.split(separator: "|", maxSplits: 2).map(String.init)
        guard parts.count == 3, let ts = Int(parts[1]) else { return nil }
        let nt = NT[parts[0]] ?? NT["call"]!
        return SheetSpec(parts[0] == "button" ? "Handlebar" : shortName(parts[2]), nt.1) { AlertItemBody(kind: parts[0], ts: ts, nt: nt) }
    case "help":
        guard let h = HELP[arg] else { return nil }
        return SheetSpec(h.title, h.eyebrow) { HelpBody(key: arg, h: h) { nav.close() } }
    default:
        return nil
    }
}

private struct HelpBody: View {
    let key: String
    let h: Help
    let done: () -> Void
    @Environment(\.w) private var c
    var body: some View {
        if key == "brim" { Gap(12); BrimPicture() }
        ForEach(Array(h.paras.enumerated()), id: \.offset) { i, p in
            Gap(i == 0 ? 12 : 10)
            Txt(p, i == 0 ? T.sheetLead : T.sheetLead.with(size: 15), i == 0 ? c.ink2 : c.ink3).noteInset()
        }
        Gap(24)
        Btn("Got it", fill: true, action: done)
    }
}

/// The tab bar. "pill" (default): icons only, the current tab in a rounded pill that slides, on a soft fade into the page.
/// "classic": icons with labels and a short line over the current tab. Settings › Look chooses.
private struct TabBar: View {
    let current: Tab
    @ObservedObject var fold: BarFold
    /// On an inner page the bar stays folded, and its circle goes back to the tab's main page (Krishna, 2026-12-12).
    var sub = false
    var onBack: () -> Void = {}
    var onSwipe: (Int) -> Void = { _ in }
    var onCircle: () -> Void = {}
    var onCircleLong: () -> Void = {}
    /// An inner page's main add action, shown as + in the round button on the right (Krishna, 12-13: not up in the header).
    var fab: (label: String, go: () -> Void)? = nil
    /// En route (Krishna, 12-13): the bar stays folded to the current tab, with no round button; a tap opens it.
    var quiet = false
    @State private var peek = false
    let onTab: (Tab) -> Void
    @EnvironmentObject var m: AppModel
    @Environment(\.w) private var c
    @Namespace private var pill

    var body: some View {
        let v = m.s.vehicle, live = m.live
        let needs = needsYou(v) > 0 || fuelStats(v).onReserve
        let alerts = m.s.alerts.missed.count + m.s.alerts.wa.count > 0 || needs
        let classic = m.s.settings.tabBar == "classic"
        let pipFor: (Tab) -> Color? = { t in
            switch t {
            case .today: return alerts ? c.red : nil
            case .ride: return live.nav != nil ? c.sageInk : live.rec != nil ? c.accent : nil
            case .bike: return needs ? c.red : nil
            case .alerts, .settings: return nil
            }
        }
        if m.s.settings.tabBar == "float" {
            // Floating (Krishna, 2026-12-12): the three tabs in a pill on the left, and one round button on the right:
            // + for Quick actions on Today, Settings on the other pages. Scrolling down folds the tabs into one circle;
            // the round button stays. A tap on the circle, or 5 s of stillness, opens the tabs again.
            let folded = fold.folded || sub || (quiet && !peek)
            let on = current.inBar && !sub
            HStack(spacing: 0) {
                ZStack(alignment: .leading) {
                    if folded {
                        // Folded: the current tab alone in its pill (the same pill, so it morphs); a tap opens the bar.
                        Button { if sub { onBack() } else if quiet { withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) { peek = true } } else { fold.set(false) } } label: {
                            ZStack {
                                Circle().fill(!on ? c.card : c.inkA(c.dark ? 0.14 : 0.08)).frame(width: 53, height: 53).matchedGeometryEffect(id: "fpill", in: pill)
                                TabIcon(icon: sub ? "back" : on ? current.icon : "today", tint: c.ink, size: 26)
                            }
                            .overlay(alignment: .topTrailing) {
                                if let pip = Tab.bar.lazy.compactMap(pipFor).first {
                                    Circle().fill(pip).frame(width: 6, height: 6).padding(2).background(Circle().fill(c.card)).offset(x: -1, y: 1)
                                }
                            }
                            .frame(width: sub ? BAR_CIRCLE : BAR_H, height: sub ? BAR_CIRCLE : BAR_H).contentShape(Circle())
                        }
                        .buttonStyle(TabPress())
                        .accessibilityLabel(sub ? "Back" : "Show tabs")
                        .accessibilityIdentifier("tab-unfold")
                        .transition(.opacity)
                    } else {
                        HStack(spacing: 0) {
                            ForEach(Tab.bar) { t in FloatTabItem(t: t, on: t == current, pip: pipFor(t), pill: pill) { onTab(t) }.frame(width: BAR_ITEM) }
                        }
                        .padding(.horizontal, 9)
                        .transition(.opacity)
                    }
                }
                // On an inner page the folded circle is a back button the size of the round button on the right.
                .frame(width: folded ? (sub ? BAR_CIRCLE : BAR_H) : 18 + BAR_ITEM * CGFloat(Tab.bar.count), height: folded && sub ? BAR_CIRCLE : BAR_H, alignment: .leading)
                .background(c.card, in: Capsule())
                .overlay(Capsule().strokeBorder(c.line, lineWidth: 1))
                .shadow(color: c.dark ? .clear : c.ink.opacity(0.14), radius: 14, y: 6)
                .swipeSides(minDx: 24, ratio: 1.4, maxMs: 700, blockTaps: true, onSwipe: onSwipe)
                Spacer(minLength: 12)
                // On an inner page the bar is one circle, the back button (Krishna, 2026-12-13).
                if !sub && !quiet { BarCircle(current: current, tap: onCircle, hold: onCircleLong) }
                else if let fab { BarCircle(current: current, plusLabel: fab.label, tap: fab.go, hold: {}).transition(.opacity.combined(with: .scale(scale: 0.8))) }
            }
            .padding(.horizontal, 20).padding(.top, 26).padding(.bottom, 4) // closer to the edge (Krishna, 2026-12-12: empty space under it)
            .animation(Motion.spring(320), value: current)
            .onChange(of: quiet) { _, _ in peek = false }
            .onChange(of: current) { _, _ in peek = false }
            .background(alignment: .bottom) {
                // Stays when folded, so the page never clashes with the circles (Krishna, 2026-12-12).
                BarBackdrop()
                    .ignoresSafeArea(edges: .bottom)
                    .allowsHitTesting(false)
            }
        } else {
        VStack(spacing: 0) {
            Color.clear.frame(height: 36).allowsHitTesting(false)
            HStack(spacing: 4) {
                ForEach(Tab.bar + [.settings]) { t in
                    TabItem(t: t, on: t == current, pip: pipFor(t), classic: classic, pill: pill) { onTab(t) }.frame(maxWidth: 90)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 10).padding(.top, classic ? 12 : 8).padding(.bottom, classic ? 10 : 14)
            .swipeSides(minDx: 24, ratio: 1.4, maxMs: 700, blockTaps: true, onSwipe: onSwipe)
            .animation(Motion.spring(320), value: current)
        }
        // Only the exact page colour and its paper grain, faded in along a long ease: no blur or material tint, which
        // read as a grey band, like a screen leak (Krishna, 2026-12-12).
        .background(alignment: .bottom) {
            BarBackdrop()
            .ignoresSafeArea(edges: .bottom)
            .allowsHitTesting(false)
        }
        }
    }
}

/// The round button at the end of the floating bar, a little smaller than the bar (54 against 64, Krishna 2026-12-12).
/// On Today it is + for Quick actions, and a long press opens Settings; elsewhere it is Settings, filled while open.
private struct BarCircle: View {
    let current: Tab
    /// Set on inner pages: a plain + for the page's own add action.
    var plusLabel: String? = nil
    let tap: () -> Void
    let hold: () -> Void
    @Environment(\.w) private var c
    @GestureState private var pressed = false

    var body: some View {
        let plus = current == .today || plusLabel != nil
        // Search on Today wears the Settings circle's look: card fill and line, never a see-through tint (Krishna, 12-19).
        let filled = plusLabel != nil || current == .settings
        ZStack {
            Circle().fill(filled ? (c.dark ? c.inkA(0.16) : c.ink) : c.card)
            if !filled { Circle().strokeBorder(c.line, lineWidth: 1) }
            // On Today the round button is search (Krishna, 12-13); Quick actions sit behind More in the bike card.
            Group {
                if current == .today && plusLabel == nil { Magnifier(color: filled && !c.dark ? c.bg : c.ink, size: 26, line: 2.2, glint: true) }
                else { Ic(plus ? "plus" : "settings", size: plus ? 26 : 25, tint: filled && !c.dark ? c.bg : c.ink) }
            }
            .id(plus).transition(.opacity)
        }
        .frame(width: BAR_CIRCLE, height: BAR_CIRCLE)
        .shadow(color: c.dark ? .clear : c.ink.opacity(0.14), radius: 12, y: 5)
        .scaleEffect(pressed ? 0.9 : 1)
        .animation(Motion.spring(220), value: pressed)
        .animation(.easeInOut(duration: 0.2), value: current)
        .contentShape(Circle())
        .onTapGesture(perform: tap)
        .onLongPressGesture(minimumDuration: 0.45, perform: {
            guard plus, plusLabel == nil else { return }
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            hold()
        })
        .simultaneousGesture(DragGesture(minimumDistance: 0).updating($pressed) { _, st, _ in st = true })
        .accessibilityElement()
        .accessibilityLabel(plusLabel ?? (plus ? "Search" : "Settings"))
        .accessibilityAddTraits(current == .settings ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { tap() }
        .accessibilityAction(named: "Settings") { hold() }
        .accessibilityIdentifier(plusLabel != nil ? "page-add" : plus ? "bar-search" : "tab-settings")
    }
}

/// A tab in the floating bar: the current one in a solid ink pill, its icon in the page colour.
private struct FloatTabItem: View {
    let t: Tab
    let on: Bool
    let pip: Color?
    let pill: Namespace.ID
    let action: () -> Void
    @Environment(\.w) private var c

    var body: some View {
        Button(action: action) {
            ZStack {
                if on {
                    // Fills its slot, so the first and last pills sit 8 from the bar's edge, as from its top and bottom.
                    // Dark themes: a raised pill, not a white one (Krishna, 2026-12-12).
                    // A subtle pill, the other tabs light (Krishna, 12-13).
                    Capsule().fill(c.inkA(c.dark ? 0.14 : 0.08)).frame(height: 53)
                        .matchedGeometryEffect(id: "fpill", in: pill)
                }
                TabIcon(icon: t.icon, tint: on ? c.ink : c.ink4, size: 26)
                    .overlay(alignment: .topLeading) {
                        if let pip {
                            Circle().fill(pip).frame(width: 6, height: 6).padding(2).background(Circle().fill(c.card))
                                .offset(x: 19, y: -2)
                        }
                    }
                    .animation(.easeInOut(duration: 0.2), value: on)
            }
            .frame(maxWidth: .infinity).frame(height: 55)
            .contentShape(Rectangle())
        }
        .buttonStyle(TabPress())
        .accessibilityLabel(t.label)
        .accessibilityAddTraits(on ? [.isSelected, .isButton] : .isButton)
        .accessibilityIdentifier("tab-\(t.rawValue)")
    }
}

private struct TabItem: View {
    let t: Tab
    let on: Bool
    let pip: Color?
    let classic: Bool
    let pill: Namespace.ID
    let action: () -> Void
    @Environment(\.w) private var c

    var body: some View {
        Button(action: action) {
            ZStack(alignment: classic ? .top : .center) {
                if classic {
                    // A 22 × 3 line at the bar's top edge, fading in and widening from 30 %.
                    UnevenRoundedRectangle(bottomLeadingRadius: 3, bottomTrailingRadius: 3).fill(c.ink).frame(width: 22, height: 3)
                        .opacity(on ? 1 : 0).scaleEffect(x: on ? 1 : 0.3, y: 1).offset(y: -12)
                        .animation(Motion.spring(300), value: on)
                } else if on {
                    Capsule().fill(c.inkA(0.08))
                        .frame(width: 68, height: 46)
                        .matchedGeometryEffect(id: "pill", in: pill)
                }
                VStack(spacing: 4) {
                    TabIcon(icon: t.icon, tint: on ? c.ink : (classic ? c.ink4 : c.ink3), size: classic ? 29 : 27)
                        .overlay(alignment: .topLeading) {
                            if let pip {
                                Circle().fill(pip).frame(width: 7, height: 7).padding(2).background(Circle().fill(c.bg))
                                    .offset(x: 22.5, y: 1)
                            }
                        }
                    if classic { Txt(t.label, T.tab.with(weight: on ? 700 : 500), on ? c.ink : c.ink4, maxLines: 1) }
                }
                .padding(.vertical, classic ? 4 : 0)
                .animation(.easeInOut(duration: 0.2), value: on)
            }
            .frame(maxWidth: .infinity).frame(height: classic ? nil : 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(TabPress())
        .accessibilityLabel(t.label)
        .accessibilityAddTraits(on ? [.isSelected, .isButton] : .isButton)
        .accessibilityIdentifier("tab-\(t.rawValue)")
    }
}

/// .tab:active svg { scale(.88) } over .25 s spring.
private struct TabPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.environment(\.tabPressed, configuration.isPressed)
    }
}

private struct TabPressedKey: EnvironmentKey { static let defaultValue = false }
private extension EnvironmentValues {
    var tabPressed: Bool { get { self[TabPressedKey.self] } set { self[TabPressedKey.self] = newValue } }
}

private struct TabIcon: View {
    let icon: String
    let tint: Color
    var size: CGFloat = 29
    @Environment(\.tabPressed) private var pressed
    var body: some View {
        Ic(icon, size: size, tint: tint).scaleEffect(pressed ? 0.88 : 1).animation(Motion.spring(250), value: pressed)
    }
}

/// Toasts: an ink pill 96 above the bottom; longer messages stay up longer (55 ms a character, 2.6 to 7 s).
private struct ToastHost: View {
    let toast: Toast?
    let clear: () -> Void
    @Environment(\.w) private var c

    var body: some View {
        VStack {
            Spacer()
            if let t = toast {
                HStack(spacing: 14) {
                    Txt(t.text, T.row.with(size: 15, lineHeight: 21.75), c.bg)
                    if let a = t.action {
                        Txt(a.label, T.row.with(size: 15, weight: 650), c.bg).underline()
                            .pressable(label: a.label, scale: 0.94) { a.run(); clear() }
                    }
                }
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    .background(c.ink, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .shadow(color: .black.opacity(0.5), radius: 10, y: 4)
                    .id(t.id)
                    .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.96)).combined(with: .offset(y: 14)).animation(Motion.spring(400)),
                                            removal: .opacity.animation(.easeOut(duration: 0.25))))
                    .task(id: t.id) {
                        let ms = t.action != nil ? 9000 : min(max(t.text.count * 55, 2600), 7000)
                        try? await Task.sleep(nanoseconds: UInt64(ms) * 1_000_000)
                        if !Task.isCancelled { withAnimation(.easeOut(duration: 0.25)) { clear() } }
                    }
                    .accessibilityAddTraits(.updatesFrequently)
                    .onAppear { UIAccessibility.post(notification: .announcement, argument: t.text) }
            }
        }
        .padding(.horizontal, 20).padding(.bottom, 96)
        .allowsHitTesting(toast?.action != nil)
        .animation(Motion.spring(400), value: toast)
    }
}

/// .live-pill: 32 tall, ink, the turn or a blinking dot, then distance or km and time.
struct LivePill: View {
    let live: Live
    var height: CGFloat = 32
    let action: () -> Void
    @Environment(\.w) private var c
    @State private var dim = false

    var body: some View {
        let f = Fmt()
        TimelineView(.periodic(from: .now, by: 1)) { tl in
            HStack(spacing: 8) {
                if live.rec != nil {
                    Circle().fill(c.accent).frame(width: 8, height: 8).opacity(Motion.still ? 1 : (dim ? 0.25 : 1))
                }
                if let n = live.nav { TurnArrow(glyph: Maneuvers.of(n.maneuver).glyph, sw: 11).frame(width: 18, height: 22).padding(.horizontal, 1) }
                let text: String = {
                    if let n = live.nav { let (v, u) = distText(n.stepMeters, f); return "\(v) \(u)" }
                    if let r = live.rec { return "\(f.num(r.km, 1)) km · \(clock(tl.date.timeIntervalSince1970 - Double(r.start) / 1000))" }
                    return ""
                }()
                Txt(text, T.rowSub.with(size: 13.5, weight: 600), c.bg, maxLines: 1).monospacedDigit()
            }
            .padding(.leading, 9).padding(.trailing, 12).frame(height: height)
            .background(c.ink, in: RoundedRectangle(cornerRadius: height / 2, style: .continuous))
            .shadow(color: .black.opacity(0.45), radius: 8, y: 3)
        }
        .pressable(label: live.nav != nil ? "Back to the route" : "Back to the ride", action: action)
        .onAppear { if !Motion.still { withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { dim = true } } }
    }
}

/// web sheet 'sos': numbers to tap (big on the right), the emergency contact, nearest hospitals, then the blood-group card.
private struct SosSheet: View {
    let s: AppState
    let nearby: () -> Void
    let profile: () -> Void
    @Environment(\.w) private var c

    var body: some View {
        let co = s.country, p = s.profile
        let med = [p.blood.isEmpty ? nil : p.blood, p.medical.isEmpty ? "no notes yet" : p.medical].compactMap { $0 }.joined(separator: " · ")
        // r35: the numbers in one card (ambulance first, its tile red), then your own people and facts in a second.
        Gap(4)
        ListCard(flat: true, rows: true) {
            tel(co.amb, "Ambulance", "Medical emergency", "ambulance", red: true); Hairline()
            tel(co.sos, "Emergency", "All services", "siren"); Hairline()
            tel(co.police, "Police", "Police help", "shield"); Hairline()
            tel(co.rsa, "Highway help", "Roadside assistance", "wrench")
        }
        Gap(20)
        ListCard(flat: true, rows: true) {
            if !p.icePhone.isEmpty {
                ListRow(p.iceName.ifEmpty("Emergency contact"), desc: "Emergency contact · tap to call", icon: "heart", chevron: false, onClick: { NavApps.dial(p.icePhone) }) {
                    Ic("phone", size: 16, tint: c.ink2)
                }
            } else {
                ListRow("Add an emergency contact", desc: "Someone to call first", icon: "heart", onClick: profile)
            }
            Hairline()
            ListRow("Nearest hospitals", desc: "Nearest first, tap to go", icon: "hospital", onClick: nearby)
            Hairline()
            ListRow("Medical ID", desc: med, icon: "idcard", onClick: profile)
        }
    }

    private func tel(_ n: String, _ t: String, _ d: String, _ ic: String, red: Bool = false) -> some View {
        HStack(spacing: 12) {
            IconTile(ic, size: Tile.size, radius: Tile.radius, iconSize: Tile.icon, bg: red ? c.tintRed : c.inkA(0.06), tint: red ? c.red : c.ink2)
            VStack(alignment: .leading, spacing: 1) {
                Txt(t, T.body.with(size: 15.5, weight: 550, lineHeight: 21), c.ink, maxLines: 1)
                Txt(d, T.row.with(size: 13, lineHeight: 18), c.ink3, maxLines: 1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Txt(n, T.body.with(size: 18, weight: 700), c.ink, maxLines: 1)
        }
        .padding(.vertical, 11)
        .rowPress(label: "Call \(t), \(n)") { NavApps.dial(n) }
    }
}

/// A sheet's opening paragraph: sheet lead type in the second ink.
struct Lead: View {
    let text: String
    var size: CGFloat? = nil
    var faint = false
    @Environment(\.w) private var c
    init(_ text: String, size: CGFloat? = nil, faint: Bool = false) { self.text = text; self.size = size; self.faint = faint }
    var body: some View { Txt(text, size.map { T.sheetLead.with(size: $0) } ?? T.sheetLead, faint ? c.ink3 : c.ink2).noteInset() }
}

/// Behind every tab bar: the page colour and its grain, faded in from clear along a long ease. Nothing else, so the
/// bar's ground is the page itself and no band shows over an empty page (Krishna, 2026-12-12).
private struct BarBackdrop: View {
    var body: some View {
        // Krishna (2026-12-12): no fill at all behind the bar, only blur, so the page still shows through.
        // A plain blur (tint layers removed), stronger towards the bottom edge.
        ClearBlur(radius: 14)
            .mask(LinearGradient(stops: [
                .init(color: .black.opacity(0), location: 0),
                .init(color: .black.opacity(0.5), location: 0.2),
                .init(color: .black.opacity(0.85), location: 0.45),
                .init(color: .black, location: 0.7),
                .init(color: .black, location: 1),
            ], startPoint: .top, endPoint: .bottom))
    }
}

/// A blur with no tint or colour: UIKit's blur view with its tint and saturation layers taken out.
private struct ClearBlur: UIViewRepresentable {
    var radius: CGFloat
    func makeUIView(context: Context) -> ClearBlurView { ClearBlurView(radius: radius) }
    func updateUIView(_ v: ClearBlurView, context: Context) { v.radius = radius; v.setNeedsLayout() }
}

final class ClearBlurView: UIVisualEffectView {
    var radius: CGFloat
    init(radius: CGFloat) {
        self.radius = radius
        super.init(effect: UIBlurEffect(style: .systemUltraThinMaterial))
        isUserInteractionEnabled = false
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() {
        super.layoutSubviews()
        // The first subview draws the backdrop; keep only its blur and set the radius. The rest are tint overlays.
        for (i, v) in subviews.enumerated() {
            if i == 0 {
                if let filters = v.layer.filters as? [NSObject] {
                    let kept = filters.filter { "\($0)".contains("gaussianBlur") }
                    kept.forEach { $0.setValue(radius, forKey: "inputRadius") }
                    v.layer.filters = kept
                }
                v.backgroundColor = .clear
            } else {
                v.isHidden = true
            }
        }
    }
}

private struct AlertItemBody: View {
    let kind: String
    let ts: Int
    let nt: (String, String, String)
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    var body: some View {
        ListCard(rows: true) {
            ListRow(nt.1, desc: nt.2, icon: nt.0, chevron: false)
            Hairline()
            ListRow("\(dMed(ts)), \(tShort(ts))", desc: "When it reached your bike", icon: "clock", chevron: false)
        }
        Gap(20)
        VStack(spacing: 8) {
            switch kind {
            case "wa", "reply": Btn("Open WhatsApp", icon: "chat", fill: true) { nav.close(); WhatsAppApp.open(nav) }
            case "sms": Btn("Open Messages", icon: "mail", fill: true) { nav.close(); if let u = URL(string: "sms:") { UIApplication.shared.open(u) } }
            default: EmptyView()
            }
            Btn("Done", kind: .soft, fill: true) { nav.close() }
        }
    }
}
