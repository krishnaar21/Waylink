import SwiftUI
import WaylinkCore

private let CRASH_RED = Color(argb: 0xFFB3261E)

/// The crash countdown: full screen, red, one huge "I'm OK" a gloved hand can hit, and a smaller "Call now".
struct CrashOverlay: View {
    let s: AppState
    let since: Int
    let test: Bool
    let ok: () -> Void
    let callNow: () -> Void

    var body: some View {
        let who: String? = s.profile.iceName.isBlank ? (s.profile.icePhone.isBlank ? nil : "your emergency contact") : s.profile.iceName
        TimelineView(.periodic(from: .now, by: 0.25)) { tl in
            let left = max(0, CrashLogic.COUNTDOWN_S - (Int(tl.date.timeIntervalSince1970 * 1000) - since) / 1000)
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    Ic("siren", size: 36, tint: .white)
                    Gap(14)
                    Txt(test ? "Crash detection test" : "Did you crash?", T.title.with(size: 30, lineHeight: 34), .white).multilineTextAlignment(.center)
                    Gap(8)
                    Txt(who != nil ? "Calling \(who!) in" : "Opening the emergency number in", T.row.with(size: 17), .white.opacity(0.85)).multilineTextAlignment(.center)
                    Txt("\(left)", T.big(96), .white).accessibilityAddTraits(.updatesFrequently)
                }
                Spacer()
                Txt("I’m OK", T.title.with(size: 34), CRASH_RED)
                    .frame(width: 220, height: 220).background(Circle().fill(.white))
                    .pressable(label: "I’m OK, cancel", scale: 0.94, action: ok)
                Spacer()
                Txt("Call now", T.row.with(size: 17), .white)
                    .padding(.horizontal, 28).padding(.vertical, 14)
                    .background(Capsule().fill(.white.opacity(0.16)))
                    .pressable(label: "Call for help now", action: callNow)
            }
            .padding(.horizontal, 24).padding(.vertical, 48)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(CRASH_RED.ignoresSafeArea())
    }
}

/// The dial's top speed: bigger engines read further.
private func maxKmh(_ engine: String) -> Int {
    let cc = engine.groups("([\\d.]+)(?=cc)")?.first.flatMap { Double($0) } ?? 200
    return cc >= 350 ? 180 : cc >= 190 ? 160 : 140
}

/// Ride mode (web rideMode() / layoutA()): the segmented speed dial with the trip under it, status tags,
/// then four boxes (time, engine or phone, fuel, trip or this ride), a link to the auto-open setting and the hold ring.
struct RideMode: View {
    let s: AppState
    let live: Live
    var onSettings: () -> Void = {}
    let onLeave: () -> Void
    @Environment(\.w) private var c
    @State private var holdStart: Date? = nil
    @State private var holdTask: Task<Void, Never>? = nil
    @State private var release: (Date, Double)? = nil
    /// While navigating, a sideways swipe flips between speed first and turns first; remembered.
    @AppStorage("rideNavFirst") private var navFirst = false

    var body: some View {
        let f = Fmt(s.country.locale)
        let v = s.vehicle
        let fs = fuelStats(v)
        let rec = live.rec
        let trip = rec != nil ? f.num(rec!.km, 1) : f.num(v.tripA.km, 1)
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                c.bg.ignoresSafeArea()
                if let n = live.nav {
                    NavRide(n: n, s: s, live: live, f: f, fs: fs, trip: trip, navFirst: navFirst, screenW: geo.size.width)
                        .padding(.horizontal, 22).padding(.top, 14).padding(.bottom, 100)
                } else {
                VStack(spacing: 0) {
                    VStack(spacing: 0) {
                        SpeedDial(speed: Double(live.speed), max: maxKmh(s.model.engine), sub: "\(trip) km", big: f.num(live.speed), screenW: geo.size.width)
                        let linked = live.link == .connected
                        if rec != nil || !linked || live.gpsErr {
                            Gap(18)
                            HStack(spacing: 8) {
                                if rec != nil { RmTag(text: "Recording", bg: c.accent.opacity(0.14), fg: c.accent, dot: true) }
                                if !linked { RmTag(text: "Bike not linked", bg: c.inkA(0.07), fg: c.ink2) }
                                if live.gpsErr { RmTag(text: "No GPS", bg: c.tintAmber, fg: c.amber) }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    TimelineView(.periodic(from: .now, by: 1)) { tl in
                        let cal = Calendar.current
                        let d = tl.date
                        let wd = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][cal.component(.weekday, from: d) - 1]
                        let date = "\(wd), \(cal.component(.day, from: d)) \(monShort(cal.component(.month, from: d)))"
                        let time = String(format: "%02d:%02d", cal.component(.hour, from: d), cal.component(.minute, from: d))
                        HStack(spacing: 10) {
                            RmBox(label: date) { RmVal(v: time, unit: nil) }
                            RmBox(label: live.engine != nil ? "Engine" : "Phone") {
                                if let e = live.engine { RmVal(v: "\(e)", unit: "°C") } else { RmVal(v: live.battery.map { "\($0)" } ?? "—", unit: "%") }
                            }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    Gap(10)
                    HStack(spacing: 10) {
                        RmBox(label: "Fuel · " + (fs.range.map { "≈\(f.num($0)) km" } ?? "—")) { RmBars(bars: fs.bars, low: fs.onReserve) }
                        RmBox(label: rec != nil ? "This ride" : "Trip A") { RmVal(v: trip, unit: "km") }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 24).padding(.top, 42).padding(.bottom, 110)
                }
                // One quiet line at the bottom: how to leave on the left, the auto-open setting on the right, and under it
                // a thin bar that fills while you hold, so nothing sits over the content.
                TimelineView(.animation(paused: holdStart == nil && release == nil)) { tl in
                    let p = progress(tl.date)
                    VStack(spacing: 10) {
                        HStack(alignment: .firstTextBaseline) {
                            HoldToLeave(p: p, onLeave: onLeave)
                            Spacer(minLength: 12)
                            Text("Ride Settings")
                                .tstyle(T.rowSub.with(size: 13)).underline().foregroundStyle(c.ink3).lineLimit(1)
                                .padding(.vertical, 6)
                                .contentShape(Rectangle()).onTapGesture(perform: onSettings).accessibilityAddTraits(.isButton)
                        }
                        ZStack(alignment: .leading) {
                            Capsule().fill(c.segOff)
                            Capsule().fill(c.accent).frame(width: max(0, (geo.size.width - 72) * p))
                        }
                        .frame(height: 3)
                        // Only while you hold.
                        .opacity(p > 0 ? 1 : 0)
                    }
                    .padding(.horizontal, 36).padding(.bottom, 12)
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                // A sideways swipe is a view switch, not a hold.
                if abs(g.translation.width) > 24 { if holdStart != nil { endHold() }; return }
                if holdStart == nil { beginHold() }
            }.onEnded { g in
                endHold()
                if live.nav != nil, abs(g.translation.width) > 60, abs(g.translation.width) > abs(g.translation.height) * 1.5 {
                    Haptics.buzz([10])
                    withAnimation(Motion.spring(380)) { navFirst.toggle() }
                }
            })
        }
    }

    private func progress(_ now: Date) -> Double {
        if let h = holdStart { return min(1, now.timeIntervalSince(h)) }
        if let r = release { return max(0, r.1 - now.timeIntervalSince(r.0) / 0.2 * r.1) }
        return 0
    }

    /// Press and hold anywhere for a second to leave, so a bump on the road doesn't close it. Light ticks while it fills.
    private func beginHold() {
        holdStart = Date(); release = nil
        holdTask = Task { @MainActor in
            for _ in 0..<8 { Haptics.buzz([12]); try? await Task.sleep(nanoseconds: 120_000_000); if Task.isCancelled { return } }
            try? await Task.sleep(nanoseconds: 40_000_000)
            if Task.isCancelled { return }
            Haptics.buzz([40]); holdStart = nil; onLeave()
        }
    }

    private func endHold() {
        holdTask?.cancel(); holdTask = nil
        if let h = holdStart { release = (Date(), min(1, Date().timeIntervalSince(h))) }
        holdStart = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { if holdStart == nil { release = nil } }
    }
}

/// .rm-dial: a 240° band cut into 16 segments, its lit part with a glow, an outer rim and needle, 0 and top speed at the ends.
private struct SpeedDial: View {
    let speed: Double, max: Int, sub: String, big: String, screenW: CGFloat
    @Environment(\.w) private var c
    @Environment(\.looks) private var looks
    @State private var shown: Double = 0

    var body: some View {
        let frac = Swift.min(Swift.max(speed / Double(max), 0), 1)
        let side = Swift.min(300, screenW * 0.76)
        let bigPx = Swift.min(84, screenW * 0.21)
        ZStack {
            DialArc(shown: shown, accent: c.accent, ink: c.ink, bg: c.bg)
            dialLabels(side)
            Txt(big, T.big(bigPx).with(tracking: -0.04), c.ink, maxLines: 1).monospacedDigit().offset(y: side * 0.02)
        }
        .frame(width: side, height: side)
        .frame(maxWidth: .infinity)
        .onAppear { shown = frac }
        .onChange(of: frac) { _, v in withAnimation(Motion.still ? nil : .timingCurve(0.25, 0.1, 0.25, 1, duration: 0.35)) { shown = v } }
        .accessibilityElement(children: .ignore).accessibilityLabel("\(big) km/h")
    }

    private func dialLabels(_ side: CGFloat) -> some View {
        let k = side / 200
        func lab(_ t: String, _ x: CGFloat, _ y: CGFloat, _ px: CGFloat, _ w: CGFloat, _ col: Color, _ anchor: Int) -> some View {
            let st = TStyle(face: .body, size: px * k, weight: w, lineHeight: px * k)
            let f = Fonts.uiFont(st, looks: looks)
            // A zero-size box pinned at (x, y) on the 200-unit dial, with the text hanging off it by its baseline and its
            // start, middle or end, so long labels never widen the dial (which pushed it right of centre).
            let h: HorizontalAlignment = anchor == 0 ? .leading : anchor == 1 ? .center : .trailing
            return Text(verbatim: t).font(Font(f)).foregroundStyle(col).fixedSize()
                .frame(width: 0, height: 0, alignment: Alignment(horizontal: h, vertical: .firstTextBaseline))
                .position(x: x * k, y: y * k)
        }
        return ZStack {
            lab("km/h", 100, 62, 9, 600, c.ink2, 1)
            lab("0", 44, 146, 11, 700, c.ink, 0)
            lab("\(max)", 156, 146, 11, 700, c.ink, 2)
            lab(sub, 100, 146, 9.5, 500, c.ink3, 1)
        }
        .frame(width: side, height: side)
    }
}

private struct DialArc: View, Animatable {
    var shown: Double
    let accent: Color, ink: Color, bg: Color
    var animatableData: Double { get { shown } set { shown = newValue } }

    var body: some View {
        Canvas { ctx, size in
            let k: CGFloat = size.width / 200
            let ctr = CGPoint(x: 100 * k, y: 100 * k)
            func arcPath(_ r: CGFloat, _ sweep: Double) -> Path {
                var p = Path()
                let end: Double = 150 + 240 * sweep
                p.addArc(center: ctr, radius: r * k, startAngle: .degrees(150), endAngle: .degrees(end), clockwise: false)
                return p
            }
            let glowStops: [Gradient.Stop] = [.init(color: accent.opacity(0.38), location: 0), .init(color: accent.opacity(0.12), location: 0.55), .init(color: accent.opacity(0), location: 1)]
            let glowR: CGFloat = 66 * k
            let glowRect = CGRect(x: ctr.x - glowR, y: ctr.y - glowR, width: 2 * glowR, height: 2 * glowR)
            ctx.fill(Path(ellipseIn: glowRect), with: .radialGradient(Gradient(stops: glowStops), center: ctr, startRadius: 0, endRadius: glowR))
            let trackStops: [Gradient.Stop] = [.init(color: accent.opacity(0.05), location: 0.66), .init(color: accent.opacity(0.55), location: 1)]
            let trackW: CGFloat = 30 * k
            ctx.stroke(arcPath(83, 1), with: .radialGradient(Gradient(stops: trackStops), center: ctr, startRadius: 0, endRadius: 100 * k), lineWidth: trackW)
            if shown > 0 {
                ctx.stroke(arcPath(83, shown), with: .color(accent.opacity(0.22)), lineWidth: 36 * k)
                ctx.stroke(arcPath(83, shown), with: .color(accent), lineWidth: 30 * k)
                ctx.stroke(arcPath(97, shown), with: .color(ink.opacity(0.9)), style: StrokeStyle(lineWidth: 2.2 * k, lineCap: .round))
            }
            func at(_ deg: Double, _ r: CGFloat) -> CGPoint {
                let a = CGFloat(deg * .pi / 180)
                return CGPoint(x: ctr.x + cos(a) * r * k, y: ctr.y + sin(a) * r * k)
            }
            for i in 0..<15 {
                let deg = 165.0 + Double(i) * 15
                var p = Path()
                p.move(to: at(deg, 68))
                p.addLine(to: at(deg, 99))
                ctx.stroke(p, with: .color(bg), lineWidth: 1.6 * k)
            }
            let nd: Double = 150 + 240 * shown
            var n = Path()
            n.move(to: at(nd, 83))
            n.addLine(to: at(nd, 97))
            ctx.stroke(n, with: .color(ink), style: StrokeStyle(lineWidth: 2.6 * k, lineCap: .round))
        }
    }
}

/// .tag: 13 semibold, 6 × 10 padding, radius 8; Recording carries a blinking dot.
private struct RmTag: View {
    let text: String, bg: Color, fg: Color
    var dot = false
    @State private var dim = false
    var body: some View {
        HStack(spacing: 6) {
            if dot {
                Circle().fill(fg).frame(width: 7, height: 7).opacity(Motion.still ? 1 : (dim ? 0.25 : 1))
                    .onAppear { if !Motion.still { withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { dim = true } } }
            }
            Txt(text, T.rowSub.with(size: 13, weight: 600, lineHeight: 16), fg, maxLines: 1)
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(bg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

/// .rm-box: card, radius 20, padding 16 × 18; the label in the body face at 14.
private struct RmBox<Content: View>: View {
    let label: String
    @ViewBuilder let content: () -> Content
    @Environment(\.w) private var c
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Txt(label, T.rowSub.with(size: 14, lineHeight: 18), c.ink3, maxLines: 1)
            content()
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18).padding(.vertical, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .card(20)
    }
}

/// .rm-val: the title face at 30, tabular, 8 below the label; the unit small in the body face.
private struct RmVal: View {
    let v: String
    let unit: String?
    var size: CGFloat = 30
    @Environment(\.w) private var c
    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: 3) {
            Txt(v, T.big(size), c.ink, maxLines: 1).monospacedDigit()
            if let unit { Txt(unit, T.rowSub.with(size: 12, lineHeight: 14), c.ink3, maxLines: 1) }
        }
        .padding(.top, size == 30 ? 8 : 0)
    }
}

/// Ride mode while navigating. Time and battery are in the status bar already, so the top line is just fuel (left)
/// and arrival (right). Speed first: the dial, then a tall turn card whose second half holds engine and trip.
/// Turns first (swipe): the turn fills the top and the speed moves into the card.
private struct NavRide: View {
    let n: Nav
    let s: AppState
    let live: Live
    let f: Fmt
    let fs: FuelStats
    let trip: String
    let navFirst: Bool
    let screenW: CGFloat
    @Environment(\.w) private var c

    var body: some View {
        let (dv, du) = distText(n.stepMeters, f)
        let man = Maneuvers.of(n.maneuver)
        VStack(spacing: 0) {
            // Fuel on the left, arrival on the right, both labelled, a little below the status bar.
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Txt("Fuel", T.rowSub.with(size: 12, lineHeight: 15), c.ink3)
                    HStack(alignment: .bottom, spacing: 8) {
                        RmBars(bars: fs.bars, low: fs.onReserve).padding(.top, -10)
                        if let r = fs.range { Txt("≈\(f.num(r)) km", T.rowSub.with(size: 13, weight: 600), fs.onReserve ? c.red : c.ink2, maxLines: 1) }
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Txt(live.navPaused ? "Paused" : "Arrive", T.rowSub.with(size: 12, weight: live.navPaused ? 600 : nil, lineHeight: 15), live.navPaused ? c.amber : c.ink3)
                    Txt(tShort(n.eta), T.big(22), live.navPaused ? c.ink3 : c.ink, maxLines: 1).monospacedDigit()
                }
            }
            .padding(.horizontal, 14).padding(.top, 22)
            if navFirst {
                // Turns first: arrow, distance and words large down the left, then speed and stats in one card.
                VStack(alignment: .leading, spacing: 0) {
                    TurnArrow(glyph: man.glyph, exit: n.exit).frame(width: 104, height: 128)
                    HStack(alignment: .lastTextBaseline, spacing: 6) {
                        Txt(dv, T.big(108), c.ink, maxLines: 1).monospacedDigit().minimumScaleFactor(0.5)
                        Txt(du, T.rowSub.with(size: 24), c.ink3)
                    }
                    .padding(.top, 14)
                    TurnSay(say: n.say.ifEmpty(man.label), maneuver: n.maneuver, exit: n.exit, style: T.body.with(size: 26, lineHeight: 32))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14).padding(.top, 34)
                Spacer().frame(height: 64)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .lastTextBaseline, spacing: 8) {
                        Txt(f.num(live.speed), T.big(72), c.ink, maxLines: 1).monospacedDigit()
                        Txt("km/h", T.rowSub.with(size: 16), c.ink3)
                        Spacer()
                        tags
                    }
                    DashedRule().padding(.vertical, 22)
                    lower
                }
                .padding(.horizontal, 22).padding(.vertical, 24)
                .card(26)
            } else {
                // Speed first: the dial sits just above the turn card.
                Spacer(minLength: 12)
                SpeedDial(speed: Double(live.speed), max: maxKmh(s.model.engine), sub: "\(trip) km", big: f.num(live.speed), screenW: screenW * 0.9)
                tags.padding(.top, 10)
                Spacer().frame(height: 8)
                VStack(alignment: .leading, spacing: 0) {
                    // Row 1: the distance, with the arrow up in the top-right corner. Row 2: the words, full width.
                    HStack(alignment: .top, spacing: 14) {
                        HStack(alignment: .lastTextBaseline, spacing: 4) {
                            Txt(dv, T.big(76), c.ink, maxLines: 1).monospacedDigit().minimumScaleFactor(0.6)
                            Txt(du, T.rowSub.with(size: 18), c.ink3)
                        }
                        .padding(.top, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        TurnArrow(glyph: man.glyph, exit: n.exit).frame(width: 78, height: 96).padding(.top, -6)
                    }
                    TurnSay(say: n.say.ifEmpty(man.label), maneuver: n.maneuver, exit: n.exit, style: T.body.with(size: 22, lineHeight: 28))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 8)
                    DashedRule().padding(.vertical, 24)
                    lower
                }
                .padding(.horizontal, 22).padding(.top, 20).padding(.bottom, 22)
                .card(26)
            }
            // Which view: two dots, the swipe's only hint.
            HStack(spacing: 6) {
                ForEach([false, true], id: \.self) { v in
                    Capsule().fill(v == navFirst ? c.ink2 : c.inkA(0.18)).frame(width: v == navFirst ? 16 : 6, height: 6)
                }
            }
            .padding(.top, 14)
            .accessibilityLabel(navFirst ? "Turns first. Swipe for speed first." : "Speed first. Swipe for turns first.")
            if navFirst { Spacer(minLength: 0) }
        }
    }

    @ViewBuilder private var tags: some View {
        let linked = live.link == .connected
        if live.rec != nil || !linked || live.gpsErr {
            HStack(spacing: 8) {
                if live.rec != nil { RmTag(text: "Recording", bg: c.accent.opacity(0.14), fg: c.accent, dot: true) }
                if !linked { RmTag(text: "Bike not linked", bg: c.inkA(0.07), fg: c.ink2) }
                if live.gpsErr { RmTag(text: "No GPS", bg: c.tintAmber, fg: c.amber) }
            }
        }
    }

    /// Engine (when the bike sends it), trip and distance left.
    /// Near a turn that needs care, what to do; otherwise the usual figures.
    @ViewBuilder private var lower: some View {
        if n.mode == "apple", let a = ShortTurn.attention(maneuver: n.maneuver, exit: n.exit, name: ShortTurn.parts(n.say, maneuver: n.maneuver, exit: n.exit).name, meters: n.stepMeters, say: n.say) {
            AttentionRow(a: a, done: n.maneuver == "DESTINATION_REACHED", big: true).transition(.opacity)
        } else {
            HStack(spacing: 0) { stats }.transition(.opacity)
        }
    }

    @ViewBuilder private var stats: some View {
        let (tv, tu) = distText(n.totalMeters, f)
        if let e = live.engine { stat("Engine", "\(e)", "°C") }
        stat(live.rec != nil ? "This ride" : "Trip A", trip, "km")
        stat("Left", tv, tu)
    }

    private func stat(_ k: String, _ v: String, _ u: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Txt(k, T.rowSub.with(size: 13, lineHeight: 16), c.ink3, maxLines: 1)
            HStack(alignment: .lastTextBaseline, spacing: 3) {
                Txt(v, T.big(26), c.ink, maxLines: 1).monospacedDigit()
                Txt(u, T.rowSub.with(size: 12), c.ink3)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A dashed hairline, for dividing the speed from the stats.
private struct DashedRule: View {
    @Environment(\.w) private var c
    var body: some View {
        GeometryReader { g in
            Path { p in p.move(to: CGPoint(x: 0, y: 0.5)); p.addLine(to: CGPoint(x: g.size.width, y: 0.5)) }
                .stroke(c.inkA(0.18), style: StrokeStyle(lineWidth: 1, dash: [5, 5]))
        }
        .frame(height: 1)
    }
}

/// .rm-fuelbars: six bars 8 wide, 3 apart, 22 tall, rising from 40 %; red on reserve.
private struct RmBars: View {
    let bars: Int?
    let low: Bool
    @Environment(\.w) private var c
    var body: some View {
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(0..<6, id: \.self) { i in
                let on = bars != nil && i < bars!
                RoundedRectangle(cornerRadius: 2).fill(on ? (low ? c.red : c.ink) : c.segOff).frame(width: 8, height: 22 * (0.40 + CGFloat(i) * 0.12))
            }
        }
        .frame(height: 22, alignment: .bottom).padding(.top, 10)
    }
}

/// The ring that fills while you hold anywhere on ride mode; VoiceOver can still activate it directly.
private struct HoldToLeave: View {
    let p: Double
    let onLeave: () -> Void
    @Environment(\.w) private var c
    var body: some View {
        Txt(p > 0 ? "Keep holding…" : "Hold anywhere to leave", T.rowSub.with(size: 13, weight: p > 0 ? 600 : 400), p > 0 ? c.ink : c.ink3, maxLines: 1)
            .padding(.vertical, 6)
            .accessibilityElement(children: .ignore).accessibilityLabel("Leave ride mode").accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("ride-leave")
            .accessibilityAction { onLeave() }
    }
}

/// A call on the bike: ringing (answer or decline) or active (end).
struct CallOverlay: View {
    let call: Call
    let onAnswer: () -> Void
    let onDecline: () -> Void
    let onEnd: () -> Void
    private let soft = Color(argb: 0xFF9C968C), light = Color(argb: 0xFFF4EFE6)

    var body: some View {
        VStack(spacing: 0) {
            Spacer().frame(maxHeight: .infinity).layoutPriority(-0.6)
            Txt(call.ringing ? "Ringing on your bike" : "On a call", T.eyebrow, soft)
            Gap(10)
            Txt(call.name, TStyle(face: .display, size: 38, weight: 400, lineHeight: 44), light, maxLines: 2).multilineTextAlignment(.center)
            Gap(16)
            TimelineView(.periodic(from: .now, by: 1)) { tl in
                Txt(call.ringing ? "Tap the handlebar button to answer" : clock(tl.date.timeIntervalSince1970 - Double(call.since) / 1000), T.plate.with(size: 13, tracking: 0), soft)
            }
            Spacer().frame(maxHeight: .infinity)
            HStack {
                Spacer()
                if call.ringing {
                    CallBtn(icon: "x", bg: Color(argb: 0xFFC2412D), label: "Decline", action: onDecline)
                    Spacer()
                    CallBtn(icon: "phone", bg: Color(argb: 0xFF4E7A4A), label: "Answer", action: onAnswer)
                } else {
                    CallBtn(icon: "x", bg: Color(argb: 0xFFC2412D), label: "End", action: onEnd)
                }
                Spacer()
            }
        }
        .padding(.horizontal, 28).padding(.vertical, 48)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(argb: 0xF2141210).ignoresSafeArea())
        .contentShape(Rectangle()).onTapGesture {}
    }
}

private struct CallBtn: View {
    let icon: String, bg: Color, label: String, action: () -> Void
    var body: some View {
        VStack(spacing: 8) {
            Circle().fill(bg).frame(width: 68, height: 68).overlay(Ic(icon, size: 26, tint: .white))
            Txt(label, T.row, Color(argb: 0xFFF4EFE6))
        }
        .pressable(label: label, action: action)
    }
}
