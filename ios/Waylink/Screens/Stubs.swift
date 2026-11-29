import SwiftUI
import WaylinkCore

/* Screens not ported yet. Each one moves to its own file as it lands. */

struct Placeholder: View {
    let title: String
    @Environment(\.w) private var c
    var body: some View {
        Page(bottom: TABBAR_H) {
            PageHead(title, sub: "Coming next on iPhone")
        }
    }
}

struct RouteScreen: View { var body: some View { Placeholder(title: "Route") } }
struct RidesScreen: View { var body: some View { Placeholder(title: "Rides") } }
struct AlertsScreen: View { var body: some View { Placeholder(title: "Alerts") } }
struct SettingsScreen: View { var body: some View { Placeholder(title: "Settings") } }
struct LogbookScreen: View { var body: some View { Placeholder(title: "Logbook") } }
struct FuelScreen: View { var body: some View { Placeholder(title: "Fuel") } }
struct ProfileScreen: View { var body: some View { Placeholder(title: "Profile") } }

struct Onboarding: View {
    let s: AppState
    let preview: Bool
    @EnvironmentObject var m: AppModel
    var body: some View {
        VStack(spacing: 20) {
            LoopWordmark(fontSize: 38)
            Btn("Try with a sample bike") { if preview { m.showOnboarding(false) } else { m.onboardSample() } }
        }
        .padding(24)
    }
}

struct SearchPage: View {
    let onClose: () -> Void
    let onPick: (String) -> Void
    @Environment(\.w) private var c
    var body: some View { ZStack { c.bg.ignoresSafeArea(); Btn("Close", action: onClose) } }
}

struct GarageList: View {
    let onPick: (String) -> Void
    let onAdd: () -> Void
    var body: some View { Btn("Add a bike", action: onAdd) }
}

struct BrimPicture: View { var body: some View { EmptyView() } }

@MainActor func logbookSheet(_ key: String, _ x: SheetCtx) -> SheetSpec? { nil }
@MainActor func fuelSheet(_ key: String, _ x: SheetCtx) -> SheetSpec? { nil }
@MainActor func rideSheet(_ key: String, _ x: SheetCtx) -> SheetSpec? { nil }
@MainActor func settingsSheet(_ key: String, _ x: SheetCtx) -> SheetSpec? { nil }
@MainActor func devSheet(_ key: String, _ x: SheetCtx) -> SheetSpec? { nil }
@MainActor func linkSheet(_ key: String, _ x: SheetCtx) -> SheetSpec? { nil }
@MainActor func extraSheet(_ key: String, _ x: SheetCtx) -> SheetSpec? { nil }
@MainActor func routeSheet(_ key: String, _ x: SheetCtx) -> SheetSpec? { nil }
@MainActor func navSheet(_ key: String, _ x: SheetCtx) -> SheetSpec? { nil }

enum AdMobHost {
    @ViewBuilder static func view<F: View>(slot: Int, fallback: () -> F) -> some View { fallback() }
}
