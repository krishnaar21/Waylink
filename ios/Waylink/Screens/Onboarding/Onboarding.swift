import SwiftUI
import WaylinkCore

private let SLIDES: [(String, String, String)] = [
    ("Navigate", "Turns on your display", "Try a route and the arrows show on the cluster."),
    ("Stay reachable", "Calls, without your phone", "Incoming and missed calls, on the bike."),
    ("Ride", "Everything at a glance", "Speed, time, fuel and the next turn."),
    ("Look after it", "Service and fuel, sorted", "A nudge before anything is due."),
    ("Yours alone", "Private by design", "No account, no cloud. It stays on this phone."),
]

/// Intro story, then Your bike, About you and Link your bike (Android onboarding/Onboarding.kt). Every step can be skipped.
/// [preview] is the developer preview over the app: nothing it asks is saved.
struct Onboarding: View {
    let s: AppState
    let preview: Bool
    @EnvironmentObject var m: AppModel
    // Web order: 0 intro → 1 bike → 3 about you → 2 link.
    @State private var step = 0

    var body: some View {
        ZStack {
            switch step {
            case 0: Intro(onSkip: { go(1) }, onDone: { go(1) }, onSample: sample).transition(.opacity)
            case 1:
                YourBike(s: s, onBack: { go(0) }, onSkip: { go(3) }, onSample: sample) { md, p, o, c in
                    if !preview { m.saveBike(model: md, plate: p, odo: o, country: c) }
                    go(3)
                }
                .transition(.opacity)
            case 3:
                AboutYou(s: s, onBack: { go(1) }, onSkip: { go(2) }) { a, n, ci, b, iN, iP in
                    if !preview { m.saveAboutYou(avatar: a, name: n, city: ci, blood: b, iceName: iN, icePhone: iP) }
                    go(2)
                }
                .transition(.opacity)
            default:
                LinkBike(onBack: { go(3) }, onFinish: finish, onPair: { finish(false, pair: true) }).transition(.opacity)
            }
        }
        .edgeBack(step != 0) { go(step == 1 ? 0 : step == 3 ? 1 : 3) }
    }

    private func go(_ n: Int) { withAnimation(.easeInOut(duration: 0.2)) { step = n } }
    private func sample() { if preview { m.showOnboarding(false) } else { m.onboardSample() } }
    private func finish(_ simulated: Bool) { finish(simulated, pair: false) }
    private func finish(_ simulated: Bool, pair: Bool) {
        if preview { m.showOnboarding(false) } else { m.finishOnboarding(simulated: simulated, pair: pair) }
    }
}

private struct Top<Left: View>: View {
    let right: String
    let onRight: () -> Void
    @ViewBuilder var left: () -> Left
    @Environment(\.w) private var c
    var body: some View {
        // Web .onb: padding-top 36 (under the status bar here), .onb-top at least 44 tall.
        HStack {
            left()
            Spacer()
            LinkText(right, style: T.body.with(size: 15, weight: 600), color: c.ink2, action: onRight)
        }
        .frame(minHeight: 44)
        .padding(.top, 12).padding(.bottom, 10)
    }
}

private struct Intro: View {
    let onSkip: () -> Void
    let onDone: () -> Void
    let onSample: () -> Void
    @Environment(\.w) private var c
    @Environment(\.looks) private var looks
    @State private var page = 0
    @GestureState private var drag: CGFloat = 0

    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            let p = (CGFloat(page) - drag / max(1, w)).clamped(-0.3, CGFloat(SLIDES.count - 1) + 0.3)
            ZStack(alignment: .top) {
                Scene(p: p, w: w)
                    .frame(width: w, height: 520)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .allowsHitTesting(false)
                VStack(spacing: 0) {
                    Top(right: "Skip", onRight: onSkip) { LoopWordmark(fontSize: 26) }.padding(.horizontal, 24)
                    Spacer(minLength: 0)
                    // The words, one slide a screen wide, following the finger.
                    HStack(spacing: 0) {
                        ForEach(Array(SLIDES.enumerated()), id: \.offset) { _, sl in
                            VStack(spacing: 8) {
                                Txt(sl.0, T.eyebrow.with(weight: 600, tracking: 0.02), c.accent)
                                Txt(sl.1, T.slideTitle, c.ink).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
                                Txt(sl.2, T.onbP, c.ink2).multilineTextAlignment(.center).padding(.horizontal, 11)
                            }
                            .padding(.top, 6)
                            .frame(width: w - 48, alignment: .top)
                            .padding(.horizontal, 24)
                        }
                    }
                    .frame(width: w, height: 130, alignment: .top)
                    .offset(x: -p * w + CGFloat(SLIDES.count - 1) * w / 2)
                    .frame(width: w, alignment: .center)
                    .clipped()
                    HStack(spacing: 0) {
                        ForEach(0..<SLIDES.count, id: \.self) { i in
                            let on = page == i
                            Capsule().fill(on ? c.ink : c.segOff).frame(width: on ? 22 : 7, height: 7)
                                .padding(.horizontal, 2).padding(.vertical, 8)
                                .contentShape(Rectangle())
                                .onTapGesture { withAnimation(Motion.spring(450)) { page = i } }
                                .accessibilityLabel("Slide \(i + 1)").accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                        }
                    }
                    .animation(Motion.spring(300), value: page)
                    .padding(.vertical, 14)
                    Gap(12)
                    let last = page == SLIDES.count - 1
                    Btn(last ? "Set up my bike" : "Next", fill: true) {
                        if last { onDone() } else { withAnimation(Motion.spring(450)) { page += 1 } }
                    }
                    .padding(.horizontal, 24)
                    Gap(10)
                    LinkText("Explore with sample data", style: T.body.with(size: 14.5), color: c.ink3, action: onSample)
                    Gap(24)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 12)
                    .updating($drag) { v, st, _ in if abs(v.translation.width) > abs(v.translation.height) { st = v.translation.width } }
                    .onEnded { v in
                        let moved = v.predictedEndTranslation.width
                        var n = page
                        if moved < -w * 0.25 { n += 1 } else if moved > w * 0.25 { n -= 1 }
                        withAnimation(Motion.spring(450)) { page = n.clamped(0, SLIDES.count - 1) }
                    }
            )
        }
    }
}

/// The painted road: five slide-sized pieces panned with the pager, faded at top and bottom, grained like paper.
private struct Scene: View {
    let p: CGFloat
    let w: CGFloat
    @Environment(\.w) private var c
    @Environment(\.looks) private var looks

    var body: some View {
        let kind = looks.scene == "night" ? "night" : looks.scene == "dark" ? "dark" : (c.dark ? "night" : "light")
        let paper: Color = kind == "night" ? Color(argb: 0xFF2E2B25) : kind == "dark" ? Color(argb: 0xFF201013) : Color(argb: 0xFFEBE4D6)
        let pieceW = w * 392 / 390
        // Scale the road with the screen width so wider iPhones don't stretch it sideways (designed at 390 x 372).
        let sh = 372 * w / 390
        let first = Int(p.rounded(.down)).clamped(0, 4)
        ZStack(alignment: .bottomLeading) {
            ForEach(first...min(first + 1, 4), id: \.self) { i in
                ZStack(alignment: .topLeading) {
                    Image("scene_\(kind)_\(i)").resizable()
                    Image("onb_grain").resizable(resizingMode: .tile).renderingMode(.template).foregroundStyle(paper)
                    // the rider beside the incoming call (web: x 515, y 199.3, 140 x 132 of the 1950 x 400 scene)
                    if i == 1 {
                        Image("rider_street").resizable()
                            .frame(width: pieceW * 140 / 392, height: sh * 132 / 400)
                            .offset(x: pieceW * 125 / 392, y: sh * 199.31 / 400)
                    }
                }
                .frame(width: pieceW, height: sh)
                .offset(x: (CGFloat(i) - p) * w)
            }
            // .ride-anim: the rider on the Ride slide, 29 % wide, 11 % up the scene
            RideAnim()
                .frame(width: w * 0.29, height: w * 0.29 * 330 / 350)
                .offset(x: w * (2.5 - p) - w * 0.145, y: -sh * 0.11)
        }
        .frame(width: w, height: 520, alignment: .bottomLeading)
        .clipped()
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .clear, location: 0.3), .init(color: .black, location: 0.5),
                                     .init(color: .black, location: 0.72), .init(color: .clear, location: 0.98)], startPoint: .top, endPoint: .bottom))
    }
}

/// web .ride-anim: drift ±9 px and a slight lean over 3.2 s, a .8 px engine buzz, three speed lines streaming back.
private struct RideAnim: View {
    @Environment(\.w) private var c
    var body: some View {
        if Motion.still { Image("rider_street").resizable().scaledToFit() }
        else {
            TimelineView(.animation) { tl in
                let t = tl.date.timeIntervalSinceReferenceDate
                let drift = (t / 3.2).truncatingRemainder(dividingBy: 1)
                let e = (1 - cos(drift * 2 * .pi)) / 2
                let buzz = (t / 0.14).truncatingRemainder(dividingBy: 1) >= 0.5
                let line = (t / 0.7).truncatingRemainder(dividingBy: 1)
                ZStack {
                    Canvas { ctx, size in
                        for (top, wf, d) in [(0.38, 0.46, 0.0), (0.56, 0.64, 0.25 / 0.7), (0.72, 0.40, 0.5 / 0.7)] {
                            let k = (line + d).truncatingRemainder(dividingBy: 1)
                            let a = k < 0.3 ? k / 0.3 : (1 - k) / 0.7
                            let lw = size.width * wf
                            let x = -0.4 * size.width + lw * (0.3 - k)
                            let r = CGRect(x: x, y: size.height * top, width: lw, height: 3)
                            ctx.opacity = max(0, min(1, a))
                            ctx.fill(Path(roundedRect: r, cornerRadius: 2), with: .linearGradient(
                                Gradient(colors: [c.ink.opacity(0), c.ink.opacity(0.45)]), startPoint: CGPoint(x: r.minX, y: 0), endPoint: CGPoint(x: r.maxX, y: 0)))
                        }
                    }
                    Image("rider_street").resizable().scaledToFit().offset(y: buzz ? -0.8 : 0)
                }
                .offset(x: -8 + 18 * e)
                .rotationEffect(.degrees(-0.6 + e), anchor: .bottom)
            }
        }
    }
}

private struct StepPage<Content: View>: View {
    let eyebrow: String
    let title: String
    let lead: String
    let onBack: () -> Void
    let onSkip: () -> Void
    @ViewBuilder var content: () -> Content
    @Environment(\.w) private var c
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Top(right: "Skip", onRight: onSkip) { CircleBtn("back", "Back", action: onBack) }
                Gap(28)
                Txt(eyebrow, T.eyebrow, c.ink3)
                Gap(6)
                Txt(title, T.onbTitle, c.ink).accessibilityAddTraits(.isHeader)
                Gap(12)
                Txt(lead, T.onbP, c.ink2)
                Gap(16)
                content()
            }
            .padding(.horizontal, 24).padding(.bottom, 42)
        }
        .scrollDismissesKeyboard(.interactively)
    }
}

/// A picker sheet inside onboarding, where the app's own sheet stack isn't up yet.
private struct OnbSheet<Content: View>: View {
    let title: String
    let sub: String
    let onClose: () -> Void
    @ViewBuilder var content: () -> Content
    @Environment(\.w) private var c
    var body: some View {
        ZStack(alignment: .bottom) {
            c.backdrop.ignoresSafeArea().onTapGesture(perform: onClose).accessibilityHidden(true)
            SheetFrame(title: title, sub: sub, onClose: onClose) { content() }
                .transition(.move(edge: .bottom))
        }
    }
}

private struct YourBike: View {
    let s: AppState
    let onBack: () -> Void
    let onSkip: () -> Void
    let onSample: () -> Void
    let onSave: (String, String, Double, String) -> Void
    @Environment(\.w) private var c
    @State private var loaded = false
    @State private var model = ""
    @State private var plate = ""
    @State private var odo = ""
    @State private var country = ""
    @State private var picker: String? = nil

    var body: some View {
        ZStack {
            StepPage(eyebrow: "Step 1 of 3", title: "Your bike", lead: "So reminders and the display fit it.", onBack: onBack, onSkip: onSkip) {
                FormField("Model") { Select(Catalog.model(model).name, label: "Model") { picker = "model" } }
                Two(left: {
                    Field("Number plate", top: 18) {
                        Input(Binding(get: { plate }, set: { plate = $0.uppercased() }), placeholder: "KA 05 MX 2481", label: "Number plate", caps: .chars, maxLength: 13)
                    }
                }, right: {
                    Field("Odometer", top: 18) {
                        Input(filtered($odo, digitsOnly(6)), placeholder: "0", suffix: "km", label: "Odometer in km", kind: .number, maxLength: 6)
                    }
                })
                FormField("Country") { Select(Catalog.country(country).name, label: "Country") { picker = "country" } }
                Gap(24)
                Btn("Continue", fill: true) { onSave(model, plate, Double(odo) ?? 0, country) }
                Gap(14)
                LinkText("Explore with sample data", style: T.body.with(size: 14.5), color: c.ink3, action: onSample)
                    .frame(maxWidth: .infinity)
            }
            if picker == "model" {
                OnbSheet(title: "Model", sub: "Your bike", onClose: { picker = nil }) {
                    PickerList(options: Catalog.MODELS.map { ($0.id, $0.name) }, selected: model) { model = $0; picker = nil }
                }
            }
            if picker == "country" {
                OnbSheet(title: "Country", sub: "Sets currency, fuel price and emergency numbers", onClose: { picker = nil }) {
                    PickerList(options: Catalog.COUNTRIES.map { ($0.code, $0.name) }, selected: country) { country = $0; picker = nil }
                }
            }
        }
        .animation(Motion.spring(400), value: picker)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            model = s.vehicles.isEmpty ? Catalog.MODELS[0].id : s.vehicle.model
            plate = s.vehicles.isEmpty ? "" : s.vehicle.plate
            odo = !s.vehicles.isEmpty && s.vehicle.odo > 0 ? String(Int(s.vehicle.odo)) : ""
            country = s.profile.country
        }
    }
}

private struct AboutYou: View {
    let s: AppState
    let onBack: () -> Void
    let onSkip: () -> Void
    let onSave: (String, String, String, String, String, String) -> Void
    @Environment(\.w) private var c
    @State private var loaded = false
    @State private var avatar = "a3"
    @State private var name = ""
    @State private var city = ""
    @State private var blood = ""
    @State private var iceName = ""
    @State private var icePhone = ""
    @State private var picker = false

    var body: some View {
        ZStack {
            StepPage(eyebrow: "Step 2 of 3", title: "About you", lead: "For your profile and the SOS screen. All optional, and it stays on this phone.", onBack: onBack, onSkip: onSkip) {
                // .onb-avs: the row runs edge to edge, so circles slide off the screen's edge instead of being cut at the margin.
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 2) {
                        ForEach(1...11, id: \.self) { n in
                            let k = "a\(n)"
                            let on = avatar == k
                            ZStack {
                                Circle().fill(Color.white)
                                Image(avatarAsset(k)).resizable().scaledToFit().scaleEffect(on ? 0.95 : 0.82).clipShape(Circle())
                            }
                            .padding(on ? 4 : 0)
                            .overlay(Circle().strokeBorder(on ? c.accent : .clear, lineWidth: 2.5))
                            .frame(width: 66, height: 66)
                            .scaleEffect(on ? 1 : 0.9)
                            .animation(Motion.spring(200), value: on)
                            .frame(width: 68, height: 68)
                            .pressable(label: "Rider \(n)") { avatar = k }
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                    .padding(.horizontal, 21).padding(.top, 4).padding(.bottom, 6)
                }
                .padding(.horizontal, -24)
                Two(left: {
                    Field("Your name", top: 18) { Input($name, placeholder: "Arjun", label: "Your name", caps: .words, maxLength: 30) }
                }, right: {
                    Field("City", top: 18) { Input($city, placeholder: "Bengaluru", label: "City", caps: .words, maxLength: 24) }
                })
                FormField("Blood group") { Select(blood.ifEmpty("Not sure"), label: "Blood group") { picker = true } }
                Txt("Emergency contact", T.eyebrow, c.ink3).padding(.top, 16)
                Two(left: {
                    Field("Name", top: 10) { Input($iceName, placeholder: "Amma", label: "Emergency contact name", caps: .words, maxLength: 30) }
                }, right: {
                    Field("Phone", top: 10) { Input(filtered($icePhone, phoneOnly(20)), placeholder: "98450 00000", label: "Emergency contact phone", kind: .phone, maxLength: 20) }
                })
                Gap(24)
                Btn("Continue", fill: true) { onSave(avatar, name, city, blood, iceName, icePhone) }
            }
            if picker {
                OnbSheet(title: "Blood group", sub: "Shown on your SOS screen", onClose: { picker = false }) {
                    PickerList(options: Catalog.BLOOD_GROUPS.map { ($0, $0.ifEmpty("Not sure")) }, selected: blood) { blood = $0; picker = false }
                }
            }
        }
        .animation(Motion.spring(400), value: picker)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            let p = s.profile
            // A new rider starts on the third avatar; one already chosen stays.
            avatar = !s.onboarded && p.avatar == "a1" ? "a3" : p.avatar
            name = p.name; city = p.city; blood = p.blood; iceName = p.iceName; icePhone = p.icePhone
        }
    }
}

private struct LinkBike: View {
    let onBack: () -> Void
    let onFinish: (Bool) -> Void
    let onPair: () -> Void
    @Environment(\.w) private var c
    var body: some View {
        VStack(spacing: 0) {
            Top(right: "Skip", onRight: { onFinish(false) }) { CircleBtn("back", "Back", action: onBack) }
            Spacer(minLength: 0)
            LinkHero()
            Gap(24)
            Txt("Step 3 of 3", T.eyebrow, c.ink3)
            Gap(6)
            Txt("Link your bike", T.title.with(size: 26, lineHeight: 29.9), c.ink).accessibilityAddTraits(.isHeader)
            Gap(8)
            Txt("Pair once. It reconnects by itself.", T.onbP, c.ink2).multilineTextAlignment(.center)
            Gap(18)
            HStack(spacing: 6) {
                ForEach([("turnRight", "Turns"), ("phone", "Calls"), ("clock", "Time"), ("fuel", "Fuel")], id: \.0) { ic, t in
                    HStack(spacing: 6) {
                        Ic(ic, size: 15, tint: c.accent)
                        Txt(t, T.rowSub.with(weight: 600), c.ink2)
                    }
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .card(999)
                }
            }
            Spacer(minLength: 0)
            // .onb-foot: Pair your bike (ink), then the simulated bike as a line button 8 below.
            Btn("Pair your bike", icon: "bt", fill: true, action: onPair)
            Gap(8)
            Btn("Try the simulated bike", kind: .line, icon: "bolt", fill: true) { onFinish(true) }
            Gap(12)
            LinkText("I’ll do this later", style: T.body.with(size: 14.5), color: c.ink3) { onFinish(false) }
            Gap(24)
        }
        .padding(.horizontal, 24)
    }
}

/// The "Link your bike" picture (web .lk-hero.lk-street): the rider rolls in from the left, the headlamp and its beam
/// glow, a dotted signal climbs to a Bluetooth badge that pops in and sends out rings.
private struct LinkHero: View {
    @Environment(\.w) private var c
    @State private var start = Date()

    var body: some View {
        if Motion.still { Image("rider_street").resizable().scaledToFit().frame(width: 220, height: 208) }
        else {
            TimelineView(.animation) { tl in
                let t = tl.date.timeIntervalSince(start) * 1000
                frame(t)
            }
            .frame(width: 220, height: 208)
            .onAppear { start = Date() }
        }
    }

    /// A keyframe track looping every [ms] after [delay], linear between the given (value, at ms) points.
    private func loop(_ t: Double, _ ms: Double, _ delay: Double, _ k: [(Double, Double)]) -> Double {
        if t < delay { return k[0].0 }
        let u = (t - delay).truncatingRemainder(dividingBy: ms)
        for i in 1..<k.count where u <= k[i].1 {
            let a = k[i - 1], b = k[i]
            return a.0 + (b.0 - a.0) * (u - a.1) / max(1, b.1 - a.1)
        }
        return k.last!.0
    }

    private func ring(_ t: Double, _ delay: Double) -> Double { t < delay ? 0 : 1 - pow(1 - ((t - delay) / 2400).truncatingRemainder(dividingBy: 1), 2) }

    @ViewBuilder private func frame(_ t: Double) -> some View {
        let p = CubicBezier(0.2, 0.75, 0.25, 1)(min(1, t / 1400))
        let x = -190 * (1 - p)
        let rot = p < 0.8 ? -1.2 * (1 - p / 0.8) : 0.5 * sin((p - 0.8) / 0.2 * .pi)
        let fade = min(1, p / 0.2)
        let wave = ((t - 1100) / 400).clamped(0, 1)
        let badge = CubicBezier(0.3, 1.4, 0.5, 1)(((t - 1500) / 500).clamped(0, 1))
        let lamp = loop(t, 2800, 1600, [(0, 0), (1, 420), (0.95, 840), (0.95, 1960), (0.55, 2800)])
        let lampScale = loop(t, 2800, 1600, [(0.5, 0), (1.1, 420), (1, 840), (1, 2800)])
        let beam = loop(t, 2800, 1600, [(0, 0), (1, 420), (1, 1960), (0.4, 2800)])
        let idle = loop(t, 2600, 1500, [(0, 0), (1, 1300), (0, 2600)])
        let dash = (t / 900).truncatingRemainder(dividingBy: 1)
        ZStack(alignment: .topLeading) {
            // .lk-glow: the shadow under the bike
            Ellipse().fill(RadialGradient(colors: [.black.opacity(0.18), .clear], center: .center, startRadius: 0, endRadius: 97))
                .frame(width: 194, height: 37).offset(x: 13 + x, y: 171).opacity(p)
            // .lk-beam, behind the lamp: a widening wedge of warm light
            Beam().fill(RadialGradient(stops: [.init(color: Color(argb: 0x8CFFECBE), location: 0), .init(color: Color(argb: 0x1FFFECBE), location: 0.55),
                                               .init(color: .clear, location: 0.75)], center: .leading, startRadius: 0, endRadius: 120))
                .frame(width: 120, height: 70).offset(x: 180 + x, y: 64).opacity(beam * fade)
            Image("rider_street").resizable().scaledToFit()
                .frame(width: 220, height: 208)
                .scaleEffect(x: 1, y: 1 + 0.004 * idle, anchor: .bottom)
                .rotationEffect(.degrees(rot), anchor: .bottom)
                .offset(x: x, y: -1.2 * idle).opacity(fade)
            // .lk-lamp: the headlamp glow at 80 %, 43 %
            Circle().fill(RadialGradient(stops: [.init(color: .white, location: 0), .init(color: Color(argb: 0xBFFFF0C8), location: 0.4),
                                                 .init(color: Color(argb: 0x33FFDC96), location: 0.7), .init(color: .clear, location: 1)], center: .center, startRadius: 0, endRadius: 20))
                .frame(width: 40, height: 40).scaleEffect(lampScale).offset(x: 156 + x, y: 69).opacity(lamp * fade)
            // .lk-wave: dotted signal from the bike up to the badge
            SVGPath.parse("M3 49C3 38 15 36 13 26S8 10 21 3")
                .applying(CGAffineTransform(scaleX: 19.0 / 24, y: 19.0 / 24))
                .stroke(c.ink.opacity(0.6), style: StrokeStyle(lineWidth: 2.6 * 19 / 24, lineCap: .round, dash: [4, 4], dashPhase: -8 * dash))
                .frame(width: 19, height: 41).offset(x: 195, y: 46 + 6 * (1 - wave)).opacity(wave)
            // .lk-bt: the badge pops in, two rings pulse out of it
            ZStack {
                ForEach([2000.0, 3200.0], id: \.self) { d in
                    let r = ring(t, d)
                    Circle().strokeBorder(c.accent, lineWidth: 1.5).scaleEffect(1 + 0.75 * r).opacity(0.7 * (1 - r) * badge)
                }
                ZStack {
                    Image("bt_disc").resizable().frame(width: 40, height: 40)
                    Ic("bt", size: 17, tint: .white)
                }
                .scaleEffect(0.4 + 0.6 * badge).opacity(badge.clamped(0, 1))
            }
            .frame(width: 36, height: 36).offset(x: 226, y: -2)
        }
        .frame(width: 220, height: 208, alignment: .topLeading)
    }
}

private struct Beam: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: r.height * 0.42)); p.addLine(to: CGPoint(x: r.width, y: 0))
        p.addLine(to: CGPoint(x: r.width, y: r.height)); p.addLine(to: CGPoint(x: 0, y: r.height * 0.58)); p.closeSubpath()
        return p
    }
}
