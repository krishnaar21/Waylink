import SwiftUI
import UIKit
import WaylinkCore

/// Pages pushed inside a tab.
enum Page27: String, Hashable { case logbook, fuel, profile, search }

/// The app's root: onboarding or the tabs, with ride mode, calls, the crash countdown, splash and toasts over them.
struct Root27: View {
    @EnvironmentObject var m: AppModel
    @StateObject private var nav = Shell()
    @Environment(\.w) private var c
    @Environment(\.scenePhase) private var phase

    var body: some View {
        let s = m.s, live = m.live
        ZStack {
            GlassBackdrop()
            Group {
                if !s.onboarded {
                    Onboarding(s: s, preview: false).transition(.opacity)
                } else {
                    Tabs27().transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.26), value: s.onboarded)
            if live.onbTest && s.onboarded {
                ZStack { c.bg.ignoresSafeArea(); Onboarding(s: freshState(), preview: true) }
                    .transition(.opacity.animation(.easeInOut(duration: 0.26)))
                    .zIndex(4)
            }
            if live.rideMode && s.onboarded {
                RideMode(s: s, live: live, onSettings: { m.gotoRiding(); nav.goTab(.settings) }) { m.openRideMode(false) }
                    .transition(.opacity.animation(.easeInOut(duration: 0.2))).zIndex(5)
            }
            if let call = live.call {
                CallOverlay(call: call, onAnswer: m.answerCall, onDecline: m.declineCall, onEnd: m.endCall)
                    .transition(.opacity.animation(.easeInOut(duration: 0.2))).zIndex(6)
            }
            if let since = live.crash { CrashOverlay(s: s, since: since, test: live.crashTest, ok: m.crashOk, callNow: m.callForHelp).zIndex(7) }
            if let text = live.loading {
                LoadingScreen(text: text).transition(.opacity.animation(.easeInOut(duration: 0.25))).zIndex(8)
                    .task(id: text) { try? await Task.sleep(nanoseconds: 3_200_000_000); m.hideLoading() }
            }
            if live.splash > 0 {
                Splash27(replay: live.splash) { m.hideSplash() }
                    .transition(.asymmetric(insertion: .identity, removal: .opacity.animation(.easeOut(duration: 0.35))))
                    .task(id: live.splash) { try? await Task.sleep(nanoseconds: live.splash == 1 ? 1_400_000_000 : 6_000_000_000); m.hideSplash() }
                    .zIndex(9)
            }
            Toast27(toast: live.toast) { m.clearToast() }.zIndex(10)
        }
        .environmentObject(nav)
        .onAppear { nav.m = m }
        .task(id: s.onboarded && !s.settings.adFree) {
            if s.onboarded && !s.settings.adFree && Launch.shot == nil { AdMobHost.shared.consentAndStart() }
            if s.settings.adFree { AdMobHost.shared.clear() }
        }
        .onChange(of: phase) { _, p in m.onForeground(p == .active) }
        .onChange(of: live.rec != nil || (live.rideMode && s.settings.wakeLock), initial: true) { _, on in UIApplication.shared.isIdleTimerDisabled = on }
    }
}

/// The launch screen: the app icon's mark on the system background, then a fade.
private struct Splash27: View {
    let replay: Int
    let done: () -> Void
    @State private var shown = false
    var body: some View {
        ZStack {
            GlassBackdrop()
            VStack(spacing: 18) {
                Image(systemName: "point.topleft.down.to.point.bottomright.curvepath.fill")
                    .font(.system(size: 48, weight: .semibold))
                    .foregroundStyle(.tint)
                    .symbolEffect(.bounce, value: shown)
                    .frame(width: 112, height: 112)
                    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
                Text("Waylink").font(.largeTitle.weight(.bold))
            }
            .scaleEffect(shown ? 1 : 0.92).opacity(shown ? 1 : 0)
        }
        .onAppear { withAnimation(.spring(duration: 0.5)) { shown = true } }
        .onTapGesture { done() }
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("Waylink")
        .id(replay)
    }
}

/// Toasts float in a glass capsule at the top, then leave by themselves.
private struct Toast27: View {
    let toast: Toast?
    let clear: () -> Void
    var body: some View {
        VStack {
            if let t = toast {
                Text(t.text)
                    .font(.subheadline.weight(.medium))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    .glassEffect(.regular, in: Capsule())
                    .padding(.horizontal, 24)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .onTapGesture(perform: clear)
                    .task(id: t.id) { try? await Task.sleep(nanoseconds: 2_800_000_000); clear() }
                    .accessibilityAddTraits(.isStaticText)
                    .onAppear { UIAccessibility.post(notification: .announcement, argument: t.text) }
            }
            Spacer()
        }
        .padding(.top, 6)
        .animation(.spring(duration: 0.35), value: toast?.id)
    }
}

/// Five tabs in the Liquid Glass tab bar. Pages push inside their tab; sheets open as system sheets.
struct Tabs27: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    @Environment(\.looks) private var looks
    @State private var todayPath: [Page27] = []
    @State private var settingsPath: [Page27] = []
    @State private var wasSlow = true
    @State private var keyboard = false

    var body: some View {
        let s = m.s, live = m.live
        let alertsBadge = s.alerts.missed.count + s.alerts.wa.count
        TabView(selection: Binding(get: { nav.tab }, set: { t in
            if t == nav.tab {
                if t == .today { todayPath = [] } else if t == .settings { settingsPath = [] }
            }
            nav.goTab(t)
        })) {
            SwiftUI.Tab("Today", systemImage: "sun.max", value: Tab.today) {
                NavigationStack(path: $todayPath) {
                    TodayTab().navigationDestination(for: Page27.self) { page($0) }
                }
                .toolbarVisibility(.hidden, for: .tabBar)
            }
            SwiftUI.Tab("Route", systemImage: "map", value: Tab.route) {
                NavigationStack { RouteTab() }
                .toolbarVisibility(.hidden, for: .tabBar)
            }
            SwiftUI.Tab("Rides", systemImage: "road.lanes", value: Tab.trips) {
                NavigationStack { RidesTab() }
                .toolbarVisibility(.hidden, for: .tabBar)
            }
            SwiftUI.Tab("Alerts", systemImage: "bell", value: Tab.alerts) {
                NavigationStack { AlertsTab() }
                .toolbarVisibility(.hidden, for: .tabBar)
            }
            .badge(alertsBadge)
            SwiftUI.Tab("Settings", systemImage: "gearshape", value: Tab.settings) {
                NavigationStack(path: $settingsPath) {
                    SettingsTab().navigationDestination(for: Page27.self) { page($0) }
                }
                .toolbarVisibility(.hidden, for: .tabBar)
            }
        }
        // The blended tab bar: icons on the page itself, the chosen one in a sliding glass pill.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 6) {
                if (live.rec != nil || live.nav != nil) && !live.rideMode {
                    LiveAccessory()
                        .frame(height: 44)
                        .glassEffect(.regular.interactive(), in: Capsule())
                        .padding(.horizontal, 20)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                BlendBar(current: nav.tab, badge: alertsBadge) { t in
                    if t == nav.tab {
                        if t == .today { todayPath = [] } else if t == .settings { settingsPath = [] }
                    }
                    nav.goTab(t)
                }
            }
            .padding(.top, 40)
            .background(BlendFade().ignoresSafeArea(edges: .bottom))
            // Typing: the bar steps aside rather than riding up on the keyboard.
            .opacity(keyboard ? 0 : 1)
            .frame(height: keyboard ? 0 : nil, alignment: .top)
            .clipped()
            .animation(.spring(duration: 0.35), value: live.rec != nil || live.nav != nil)
        }
        .sheet(isPresented: Binding(get: { !nav.stack.isEmpty }, set: { if !$0 { nav.close() } })) {
            SheetStack27()
                .environmentObject(m).environmentObject(nav)
                .environment(\.w, c).environment(\.looks, looks)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in withAnimation(.easeOut(duration: 0.2)) { keyboard = true } }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in withAnimation(.easeOut(duration: 0.2)) { keyboard = false } }
        // Pages asked for from sheets, search and quick actions push inside the tab they belong to.
        .onChange(of: nav.page) { _, p in
            guard let p, let page = Page27(rawValue: p) else { return }
            nav.page = nil
            if page == .profile { nav.goTab(.settings); if settingsPath.last != page { settingsPath.append(page) } }
            else { nav.goTab(.today); if todayPath.last != page { todayPath.append(page) } }
        }
        .onChange(of: nav.searching) { _, on in
            guard on else { return }
            nav.searching = false
            nav.goTab(.today)
            if todayPath.last != .search { todayPath.append(.search) }
        }
        // Ride mode opens by itself when you pass 15 km/h, if that's switched on.
        .onChange(of: live.speed) { _, v in
            let fast = v > 15
            if fast && wasSlow && s.settings.autoRide && !live.rideMode { m.openRideMode(true) }
            wasSlow = !fast
        }
        .task(id: live.link) {
            guard live.link == .connected, !s.settings.autoAsked, m.takeAutoAsk() else { return }
            try? await Task.sleep(nanoseconds: 900_000_000)
            if nav.stack.isEmpty { nav.openSheet("auto-ask") }
        }
        .task(id: nav.tab) {
            guard !Launch.uitest, Launch.shot == nil, nav.tab == .today, s.onboarded, live.scenario == nil, s.vehicle.bike.id == nil, live.link == .idle else { return }
            let d0 = LocalDay.today(); let day = "\(d0.year)-\(d0.month)-\(d0.day)"
            if UserDefaults.standard.string(forKey: "pair-nudge27") == day { return }
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            if Task.isCancelled { return }
            if nav.stack.isEmpty && todayPath.isEmpty { UserDefaults.standard.set(day, forKey: "pair-nudge27"); nav.openSheet("pair-intro") }
        }
        .task(id: live.ask) {
            guard let a = live.ask else { return }
            try? await Task.sleep(nanoseconds: 350_000_000)
            nav.openSheet(a); m.clearAsk()
        }
        // CI screenshots: open the screen or sheet asked for at launch.
        .onReceive(NotificationCenter.default.publisher(for: .waylinkShot)) { n in
            guard let k = n.object as? String else { return }
            if k == "sheet:svc" { if let it = m.s.vehicle.service.last { nav.openSheet("svc:\(it.id)") } }
            else if k.hasPrefix("sheet:") { nav.openSheet(String(k.dropFirst(6))) }
            else if k == "search" { nav.openKey("search") }
            else { nav.openKey(k.contains(":") ? k : "tab:" + k) }
        }
    }

    @ViewBuilder private func page(_ p: Page27) -> some View {
        switch p {
        case .logbook: ServicePage()
        case .fuel: FuelPage()
        case .profile: ProfilePage()
        case .search: SearchPage27()
        }
    }
}

/// Under the tab bar while a ride records or a route runs: what's happening, and a tap to get back to it.
private struct LiveAccessory: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    var body: some View {
        let live = m.live, f = m.fmt()
        Button {
            nav.goTab(live.nav != nil ? .route : .trips)
        } label: {
            HStack(spacing: 10) {
                if let n = live.nav {
                    Image(systemName: "location.north.line.fill").foregroundStyle(.tint)
                    let (v, u) = distText(n.stepMeters, f)
                    Text("\(v) \(u)").font(.subheadline.weight(.semibold)).monospacedDigit()
                    if true {
                        Text(n.say.isEmpty ? Maneuvers.of(n.maneuver).label : n.say).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    }
                } else if let r = live.rec {
                    Image(systemName: "record.circle").foregroundStyle(.red).symbolEffect(.pulse)
                    Text("\(f.num(r.km, 1)) km").font(.subheadline.weight(.semibold)).monospacedDigit()
                    if true {
                        TimelineView(.periodic(from: .now, by: 1)) { tl in
                            Text(clock(tl.date.timeIntervalSince1970 - Double(r.start) / 1000)).font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(live.nav != nil ? "Navigation running. Open Route" : "Ride recording. Open Rides")
    }
}
