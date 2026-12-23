import SwiftUI
import WaylinkCore

/// The appearance pickers and developer sheets from Settings (web pick-brand, pick-font, pick-progress, log, protocol),
/// the weather sheet and the two link prompts (pair-intro, auto-ask). Nil if [key] isn't one of them.
@MainActor
func devSheet(_ key: String, _ x: SheetCtx) -> SheetSpec? {
    let s = x.s, live = x.live, m = x.m, nav = x.nav
    switch key {
    case "weather":
        let w = live.weather
        let d: Weather.Data? = { switch w { case .ready(let d): return d; case .loading(let l): return l; default: return nil } }()
        let title: String
        if d != nil { title = "Weather" } else if case .error = w { title = "Weather offline" } else if case .need = w { title = "Weather for your ride" } else { title = "Weather" }
        return SheetSpec(title, d.map { $0.place.ifBlank("Near you") }) { WeatherBody() }
    case "pick-brand", "pick-icons": return SheetSpec("Icons", "Appearance") { BrandPicker() }
    case "pick-font", "pick-body": return SheetSpec("Fonts", "Appearance") { FontPicker() }
    case "pick-progress": return SheetSpec("Progress style", "Appearance") { ProgressPicker() }
    case "log": return SheetSpec("Connection log", "Developer") { LogBody() }
    case "log-record": return SheetSpec("Record a log", "Troubleshooting") { RecordLogBody() }
    case "protocol": return SheetSpec("Protocol", "Developer") { ProtocolBody() }
    case "pair-intro":
        return SheetSpec("No bike linked", "Your bike") {
            VStack(alignment: .leading, spacing: 0) {
                Gap(8)
                SheetLeadText("Pair once and Waylink reconnects by itself whenever the ignition is on. Turns, callers and the time then show on your display.")
                Gap(20)
                Btn("Pair your bike", icon: "bt", fill: true) { nav.open("pick") }
                Gap(8)
                Btn("Try the simulated bike", kind: .line, icon: "bolt", fill: true) { m.simOn(); nav.close() }
                Gap(8)
                Btn("Not now", kind: .ghost, fill: true) { nav.close() }
            }
        }
    case "auto-ask":
        return SheetSpec("Start rides by themselves?", "Linked") { AutoAskBody() }
    default:
        _ = s
        return nil
    }
}

private struct AutoAskBody: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    var body: some View {
        let st = m.s.settings
        VStack(alignment: .leading, spacing: 0) {
            Gap(8)
            Txt("Record rides and open ride mode on their own. Both are off until you turn them on.", T.sheetLead, c.ink2).noteInset()
            Gap(20)
            ListCard {
                ListRow("Record rides by themselves", desc: "When the bike links", icon: "route") { WSwitch(on: st.autoRecord, label: "Record rides by themselves") { m.toggleSetting("autoRecord") } }
                Hairline(start: 66)
                ListRow("Open ride mode by itself", desc: "Above 15 km/h", icon: "speed") { WSwitch(on: st.autoRide, label: "Open ride mode by itself") { m.toggleSetting("autoRide") } }
            }
            Gap(20)
            Btn("Done", fill: true) { nav.close() }
            Txt("You can change these later in Settings, under Riding.", T.row.with(size: 13.5, lineHeight: 21), c.ink3)
                .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, 10)
        }
    }
}

private struct SheetLeadText: View {
    let text: String
    @Environment(\.w) private var c
    init(_ text: String) { self.text = text }
    var body: some View { Txt(text, T.sheetLead, c.ink2).noteInset() }
}

private struct Radio: View {
    let on: Bool
    @Environment(\.w) private var c
    var body: some View { Circle().strokeBorder(on ? c.ink : c.ink4, lineWidth: on ? 5.5 : 1.5).frame(width: 18, height: 18) }
}

private struct BrandPicker: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.w) private var c
    @State private var replay = 0

    var body: some View {
        let st = m.s.settings
        let cur = AppIcon.STYLES.contains { $0.0 == st.iconStyle } ? st.iconStyle : "classic"
        let rows = stride(from: 0, to: AppIcon.STYLES.count, by: 4).map { Array(AppIcon.STYLES[$0..<min($0 + 4, AppIcon.STYLES.count)]) }
        VStack(alignment: .leading, spacing: 0) {
            Gap(20)
            // .brand-final: the LOOP wordmark in a card; tap to play it again
            LoopWordmark(fontSize: 40, animate: true, key: replay)
                .frame(maxWidth: .infinity).padding(.vertical, 26)
                .card(20, color: c.card)
                .pressable(label: "Play the logo animation", scale: 0.98) { replay += 1; m.playSplashSound() }
            Gap(24)
            Txt("App icon", T.msT, c.ink)
            Gap(8)
            Txt("On your Home Screen. iPhone shows a short note when it changes.", T.rowSub.with(size: 14, lineHeight: 21), c.ink3)
            Gap(12)
            VStack(spacing: 18) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    HStack(spacing: 6) {
                        ForEach(row, id: \.0) { k, nm in
                            let on = cur == k
                            VStack(spacing: 2) {
                                ZStack {
                                    if on { RoundedRectangle(cornerRadius: 19, style: .continuous).strokeBorder(c.ink, lineWidth: 2.5) }
                                    Image("appicon_" + AppIcon.key(k, st.accent)).resizable().scaledToFill()
                                        .frame(width: 64, height: 64)
                                        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                                        .shadow(color: .black.opacity(0.4), radius: 3, y: 2)
                                }
                                .frame(width: 75, height: 75)
                                Txt(nm, T.rowSub.with(size: 12.5, weight: on ? 600 : 400, lineHeight: 17), on ? c.ink : c.ink2, maxLines: 1)
                            }
                            .frame(maxWidth: .infinity)
                            .pressable(label: "\(nm) app icon", scale: 0.94) { m.setAppIcon(k) }
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                        ForEach(0..<(4 - row.count), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                    }
                }
            }
            Gap(24)
            Txt("Icon style", T.msT, c.ink)
            Gap(20)
            VStack(spacing: 0) {
                ForEach(Array(Looks.ICONS.enumerated()), id: \.offset) { i, e in
                    if i > 0 { Hairline() }
                    let on = ((st.icons == "duo" || st.icons == "fill") ? st.icons : "line") == e.0
                    HStack(spacing: 10) {
                        Radio(on: on)
                        Txt(e.1, T.body.with(size: 15, weight: 600, lineHeight: 22.5), c.ink).frame(maxWidth: .infinity, alignment: .leading)
                        HStack(spacing: 14) { ForEach(["fuel", "wrench", "bell", "bike"], id: \.self) { Ic($0, size: 22, tint: c.ink, look: e.0) } }
                    }
                    .padding(.horizontal, 16).padding(.vertical, 18)
                    .frame(minHeight: 60)
                    .contentShape(Rectangle())
                    .pressable(label: "\(e.1) icons", scale: 1) { m.setIconLook(e.0) }
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .card(20, color: c.card)
        }
    }
}

private let TITLE_WEIGHT: [String: CGFloat] = ["system": 700, "onest": 600, "geist": 600, "garamond": 500, "crimson": 500, "fraunces": 600]

private struct FontPicker: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.w) private var c
    var body: some View {
        let st = m.s.settings
        VStack(alignment: .leading, spacing: 0) {
            Gap(20)
            Txt("Titles", T.msT, c.ink)
            Gap(12)
            Txt("Sans serif", T.eyebrow, c.ink3)
            Gap(8)
            FontTiles(keys: ["system", "onest", "geist"], cur: st.font, isBody: false, sample: "Ag") { m.setFont($0) }
            Gap(16)
            Txt("Serif", T.eyebrow, c.ink3)
            Gap(8)
            FontTiles(keys: ["garamond", "crimson", "fraunces"], cur: st.font, isBody: false, sample: "Ag") { m.setFont($0) }
            Gap(32)
            Txt("Body text", T.msT, c.ink)
            Gap(12)
            FontTiles(keys: Fonts.BODIES.map { $0.0 }, cur: st.bodyFont, isBody: true, sample: "Aa") { m.setBodyFont($0) }
        }
    }
}

/// .ftiles: three tiles across, a big sample in the face and its name; the chosen one is inked.
private struct FontTiles: View {
    let keys: [String]
    let cur: String
    let isBody: Bool
    let sample: String
    let onPick: (String) -> Void
    @Environment(\.w) private var c
    @Environment(\.looks) private var looks

    private func name(_ k: String) -> String { isBody ? (Fonts.BODIES.first { $0.0 == k }?.1 ?? k) : (Fonts.TITLE_NAMES[k] ?? k) }

    private func looksFor(_ k: String) -> Looks {
        var l = looks
        if isBody { l.bodyFont = k } else { l.titleFont = k }
        return l
    }

    var body: some View {
        HStack(spacing: 8) {
            ForEach(keys, id: \.self) { k in
                let on = cur == k
                let l = looksFor(k)
                let face = isBody ? TStyle(face: .body, size: 34, weight: k == "system" ? 400 : 450, lineHeight: 34)
                                : TStyle(face: .display, size: 34, weight: TITLE_WEIGHT[k] ?? 600, lineHeight: 34)
                VStack(alignment: .leading, spacing: 0) {
                    Txt(sample, face, on ? c.bg : c.ink).environment(\.looks, l)
                    Spacer(minLength: 0)
                    Txt(name(k), T.rowSub.with(size: 12.5, weight: 600, lineHeight: 16), on ? c.bg.opacity(0.7) : c.ink3, maxLines: 1)
                }
                .padding(.horizontal, 12).padding(.top, 12).padding(.bottom, 11)
                .frame(maxWidth: .infinity, alignment: .leading).frame(height: 92)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(on ? c.ink : c.raised))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(on ? .clear : c.line, lineWidth: 1))
                .pressable(label: name(k), scale: 0.97) { onPick(k) }
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

private struct ProgressPicker: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.w) private var c
    var body: some View {
        let now = nowMs()
        let ok = ServiceStatus(dueKm: nil, remKm: nil, dueDate: now + 40 * DAY_MS, remDays: 40, overdueKm: 0, overdueDays: 0, status: .OK, frac: 0.35, byTime: false)
        let soon = ServiceStatus(dueKm: nil, remKm: nil, dueDate: now + 6 * DAY_MS, remDays: 6, overdueKm: 0, overdueDays: 0, status: .SOON, frac: 0.86, byTime: false)
        let cur = m.s.settings.progress
        let rows = stride(from: 0, to: Looks.PROGRESS.count, by: 2).map { Array(Looks.PROGRESS[$0..<min($0 + 2, Looks.PROGRESS.count)]) }
        VStack(alignment: .leading, spacing: 0) {
            Gap(8)
            Txt("How service jobs show what’s left.", T.sheetLead, c.ink2).noteInset()
            Gap(20)
            VStack(spacing: 10) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    HStack(spacing: 10) {
                        ForEach(row, id: \.0) { k, nm in
                            let on = cur == k
                            VStack(alignment: .leading, spacing: 12) {
                                VStack(spacing: 12) {
                                    StylePreview(st: ok, style: k)
                                    StylePreview(st: soon, style: k)
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(c.card))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(c.line, lineWidth: 1))
                                Txt(nm, T.body.with(size: 14, weight: 600, lineHeight: 21), c.ink, maxLines: 1)
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(c.raised))
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(on ? c.ink : c.line, lineWidth: on ? 1.5 : 1))
                            .pressable(label: nm, scale: 0.97) { m.setProgress(k) }
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

private struct StylePreview: View {
    let st: ServiceStatus
    let style: String
    @Environment(\.w) private var c
    var body: some View {
        if style != "gauge" { ProgressAlt(st: st, style: style, showEnds: true, labelSize: 9) }
        else {
            let ef = T.eyebrow.with(size: 9, weight: 700, lineHeight: 9, tracking: 0)
            HStack(spacing: 6) {
                Txt("E", ef, c.ink3)
                ServiceGauge(fresh: freshSegs(st, 10), total: 10, height: 5, onColor: st.status == .SOON ? c.amber : c.inkA(0.30))
                Txt("F", ef, c.ink3)
            }
        }
    }
}

private struct LogBody: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.w) private var c
    private static let fmt: DateFormatter = { let f = DateFormatter(); f.dateFormat = "HH:mm:ss"; f.locale = Locale(identifier: "en_GB"); return f }()
    var body: some View {
        let log = m.live.linkLog
        VStack(alignment: .leading, spacing: 0) {
            if log.isEmpty {
                Gap(8)
                Txt("Nothing yet.", T.sheetLead, c.ink2)
            } else {
                Gap(20)
                ForEach(Array(log.reversed().prefix(80).enumerated()), id: \.offset) { i, l in
                    if i > 0 { Hairline() }
                    let warn = l.text.hasPrefix("!")
                    HStack(spacing: 12) {
                        Txt(Self.fmt.string(from: Date(timeIntervalSince1970: Double(l.ts) / 1000)), T.plate.with(tracking: 0), c.ink4)
                        Txt(l.text.removePrefix("!"), T.row.with(size: 13, lineHeight: 19.5), warn ? c.amber : c.ink).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.vertical, 12)
                }
            }
        }
    }
}

private struct ProtocolBody: View {
    @Environment(\.w) private var c
    private typealias P = ClusterProtocol
    var body: some View {
        let chars: [(String, String)] = [
            ("Service", P.Uuid.SERVICE),
            ("Turn-by-turn · \(P.TBT) B", P.Uuid.TBT),
            ("Status · \(P.GENERAL) B, +\(P.LEGACY) B legacy", P.Uuid.GENERAL),
            ("Missed call · \(P.MISSED) B", P.Uuid.MISSED_CALL),
            ("Alerts · \(P.ALERT) B", P.Uuid.ALERTS),
            ("Handlebar · read every 0.7 s", P.Uuid.BUTTONS),
        ]
        let bytes: [(String, String)] = [
            ("0", "type, step unit, PM flag"), ("1", "arrow id, +32 to blink under 100 m"), ("2–5", "step distance"),
            ("6–7", "ETA minute, hour and exit"), ("8–11", "total distance"), ("12", "total unit, GPS on"), ("14–45", "street name"), ("47", "checksum"),
        ]
        VStack(alignment: .leading, spacing: 0) {
            Gap(8)
            Txt("A byte-for-byte port of PulsarNav’s packet builder. Writes go out one at a time.", T.sheetLead, c.ink2).noteInset()
            Gap(20)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(chars.enumerated()), id: \.offset) { i, e in
                    if i > 0 { Hairline() }
                    VStack(alignment: .leading, spacing: 4) {
                        Txt(e.0, T.rowSub.with(size: 14, lineHeight: 21), c.ink3)
                        Txt(e.1, TStyle(face: .mono, size: 11.5, lineHeight: 17), c.ink)
                    }
                    .padding(.vertical, 14).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 18).padding(.vertical, 2)
            .card(20, color: c.raised)
            Gap(24)
            Txt("Turn frame", T.eyebrow, c.ink3)
            Gap(8)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(bytes, id: \.0) { b, t in
                    HStack(spacing: 6) {
                        Txt(b, TStyle(face: .mono, size: 13.5, weight: 500, lineHeight: 24.3), c.ink)
                        Txt(t, T.row.with(size: 13.5, lineHeight: 24.3), c.ink)
                    }
                }
            }
            .padding(.horizontal, 18).padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(20, color: c.raised)
        }
    }
}

/// The weather sheet (web weatherSheet): now, a riding hint, three readings, the next 12 hours.
private struct WeatherBody: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    private static let hf: DateFormatter = { let f = DateFormatter(); f.dateFormat = "h a"; f.locale = Locale(identifier: "en_US_POSIX"); return f }()

    var body: some View {
        let w = m.live.weather
        let d: Weather.Data? = { switch w { case .ready(let d): return d; case .loading(let l): return l; default: return nil } }()
        let need: Bool = { if case .need = w { return true }; return false }()
        let err: String? = { if case .error(let e) = w { return e }; return nil }()
        VStack(alignment: .leading, spacing: 0) {
            if let d { ready(d, loading: { if case .loading = w { return true }; return false }()) }
            else if !need && err == nil { WeatherSkeleton() }
            else {
                Gap(8)
                Txt(need ? "Add your city in Profile, or share your location, to see rain, heat and wind for your ride." : (err ?? "").ifBlank("Couldn’t reach the weather service."), T.sheetLead, c.ink2).noteInset()
                if err != nil { Gap(16); Btn("Try again", icon: "refresh", fill: true) { m.refreshWeather() } }
                Gap(16)
                HStack(spacing: 8) {
                    Btn(m.live.locating ? "Finding you…" : "Use my location", kind: .line, icon: "pin", small: true, fill: true) {
                        if !m.live.locating { nav.needLocation { m.weatherHere() } }
                    }
                    Btn("Set city", kind: .line, icon: "profile", small: true, fill: true) { nav.close(); nav.showPage("profile") }
                }
            }
        }
    }

    @ViewBuilder private func ready(_ d: Weather.Data, loading: Bool) -> some View {
        let (cond, ic) = Weather.wmo(d.code, day: d.day)
        let hint = Weather.rideHint(d)
        let warn = d.code >= 61 || hint.matches("Rain likely|Thunder|Fog|Gusty|Hot")
        let rainMax = d.hours.map(\.rain).max() ?? 0
        let hrs = Array(d.hours.prefix(12))
        let temps = hrs.compactMap(\.temp)
        // r35: one card with the temperature and condition, a big grey icon, then the next 12 hours as a soft line.
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    BigValue(value: "\(Int(d.temp.rounded()))°", unit: cond.lowercased(), size: 28, unitSize: 12)
                    Txt("Feels \(Int(d.feels.rounded()))° · wind \(Int(d.wind.rounded())) km/h · rain \(rainMax)%", T.row.with(size: 12.5, lineHeight: 17), c.ink3, maxLines: 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Ic(ic, size: 40, tint: c.ink2)
            }
            if temps.count >= 2 {
                Hairline().padding(.top, 12).padding(.bottom, 4)
                HourLine(hours: hrs, temps: temps, hf: Self.hf)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(20)
        .padding(.top, 4)
        // The ride hint in its own small card; amber words only when it matters.
        Txt(hint, T.row.with(size: 14.5, lineHeight: 21), warn ? c.amber : c.ink2)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(20)
            .padding(.top, 12)
        Hint("Updated \(Fmt().ago(d.ts)) · Open-Meteo")
        Gap(12)
        Btn(loading ? "Refreshing…" : "Refresh", kind: .soft, icon: "refresh", fill: true) { m.refreshWeather() }
        HStack(spacing: 8) {
            Ic("pin", size: 15, tint: c.ink3)
            Txt("Showing \(d.place.ifBlank("your location"))", T.row.with(size: 13.5), c.ink3, maxLines: 1).frame(maxWidth: .infinity, alignment: .leading)
            Txt("Change", T.row.with(size: 13.5, weight: 600), c.ink)
        }
        .padding(.horizontal, 2).padding(.vertical, 6)
        .contentShape(Rectangle())
        .pressable(label: "Change place", scale: 1) { nav.close(); nav.showPage("profile") }
        .padding(.top, 14)
    }
}

/// The next hours as a smooth temperature line, with "Now, 3 pm…" and the temperature under every third hour.
private struct HourLine: View {
    let hours: [Weather.Hour]
    let temps: [Double]
    let hf: DateFormatter
    @Environment(\.w) private var c
    var body: some View {
        let idx = Array(stride(from: 0, to: hours.count, by: 3))
        VStack(spacing: 6) {
            Spark(vals: temps).stroke(c.ink, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                .frame(height: 44)
                .accessibilityHidden(true)
            HStack(spacing: 0) {
                ForEach(idx, id: \.self) { i in
                    let h = hours[i]
                    VStack(alignment: i == 0 ? .leading : .center, spacing: 1) {
                        Txt(h.temp.map { "\(Int($0.rounded()))°" } ?? "–", T.body.with(size: 13.5, weight: 600, lineHeight: 18), c.ink, maxLines: 1)
                        Txt(i == 0 ? "Now" : hf.string(from: Date(timeIntervalSince1970: Double(h.ts) / 1000)).lowercased(), T.row.with(size: 11.5, lineHeight: 15), c.ink3, maxLines: 1)
                    }
                    .frame(maxWidth: .infinity, alignment: i == 0 ? .leading : .center)
                }
            }
        }
    }
}

/// The weather sheet's shape while the first reading loads: the same blocks, softly pulsing, so the sheet opens full size.
private struct WeatherSkeleton: View {
    @Environment(\.w) private var c
    @State private var dim = false
    private func bar(_ w: CGFloat?, _ h: CGFloat, _ r: CGFloat = 8) -> some View {
        RoundedRectangle(cornerRadius: r, style: .continuous).fill(c.inkA(0.07 * (dim ? 0.45 : 1)))
            .frame(width: w, height: h).frame(maxWidth: w == nil ? .infinity : nil)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 16) {
                bar(44, 44, 12)
                VStack(alignment: .leading, spacing: 8) { bar(96, 52, 10); bar(130, 18) }
            }
            .padding(.top, 10)
            bar(nil, 44, 12).padding(.top, 16)
            bar(nil, 104, 20).padding(.top, 16)
            Gap(20)
            bar(110, 14, 4)
            HStack(spacing: 6) { ForEach(0..<5, id: \.self) { _ in bar(58, 112, 16) } }.padding(.top, 14)
            bar(nil, 40, 12).padding(.top, 24)
            Gap(30)
        }
        .accessibilityElement().accessibilityLabel("Loading the weather")
        .onAppear { guard !Motion.still else { return }; withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { dim = true } }
    }
}

/// Asks before a troubleshooting log starts, and stops it (Krishna, 12-21).
private struct RecordLogBody: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @ObservedObject private var log = DiagLog.shared
    @Environment(\.w) private var c
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Gap(12)
            if log.on {
                Txt("Recording: \(log.count) lines so far. Repeat what went wrong, then stop. It stops by itself after 20 minutes.", T.sheetLead, c.ink2).noteInset()
                Gap(24)
                Btn("Stop and share", icon: "share", fill: true) {
                    nav.close()
                    if !log.stopAndShare() { m.toast("Couldn’t save the log.") }
                }
                Gap(8)
                Btn("Discard", kind: .soft, fill: true) { log.discard(); nav.close(); m.toast("Log discarded.") }
            } else {
                Txt("Something not working? Start a log, then do what went wrong again. Waylink notes errors and what the app did, so our support team can find the problem and fix it. Send them the file when you stop. No names, places or locations are kept. It stops and saves by itself after 20 minutes.", T.sheetLead, c.ink2).noteInset()
                Gap(24)
                Btn("Start recording", icon: "play", fill: true) { m.startDiagLog(); nav.close(); m.toast("Recording a log. Stop it in Settings.") }
                Gap(8)
                Btn("Not now", kind: .soft, fill: true) { nav.close() }
            }
        }
    }
}
