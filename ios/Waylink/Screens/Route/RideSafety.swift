import SwiftUI
import WaylinkCore

private struct Check: View {
    let on: Bool
    @Environment(\.w) private var c
    var body: some View {
        if on { Circle().fill(c.ink).frame(width: 20, height: 20).overlay(Ic("check", size: 12, tint: c.bg)) }
    }
}

/// Auto-reply: on/off, when, and the message (a ready one or the rider's own). Only where the phone can reply to
/// chats for the rider, so never on iPhone today; kept so a backup's choice round-trips.
struct AutoReplyBody: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.w) private var c
    @State private var own = ""
    @State private var loaded = false
    var body: some View {
        let st = m.s.settings
        VStack(alignment: .leading, spacing: 0) {
            Gap(8)
            Txt("When someone messages you on WhatsApp or by text while you ride, Waylink replies once for you. Each person gets one reply per half hour, and groups are left alone.", T.sheetLead, c.ink2)
            Gap(16)
            ListCard(flat: true) {
                ListRow("Auto-reply", desc: st.autoReply ? "On" : "Off", icon: "chat", chevron: false, compact: true) {
                    WSwitch(on: st.autoReply, label: "Auto-reply") { m.toggleSetting("autoReply") }
                }
                Hairline(start: 66)
                ListRow("While riding", desc: "A ride recording, navigating or the bike linked", icon: "bike", chevron: false, compact: true,
                        onClick: { m.setAutoReply(when: "riding") }) { Check(on: st.autoReplyWhen == "riding") }
                Hairline(start: 66)
                ListRow("Only with the bike linked", desc: "Never when you’re off the bike", icon: "bt", chevron: false, compact: true,
                        onClick: { m.setAutoReply(when: "linked") }) { Check(on: st.autoReplyWhen == "linked") }
            }
            FormField("Message") {
                ListCard(flat: true) {
                    ForEach(Array(AUTO_REPLIES.enumerated()), id: \.offset) { i, t in
                        if i > 0 { Hairline(start: 20) }
                        ListRow(t, chevron: false, compact: true, onClick: { own = ""; m.setAutoReply(text: t) }) { Check(on: st.autoReplyText == t) }
                    }
                }
            }
            FormField("Or write your own") { Input($own, placeholder: "I’m riding, will call back", label: "Your own reply", maxLength: 200) }
            if !own.isBlank && own.trimmed != st.autoReplyText {
                Gap(10)
                Btn("Use my message", kind: .line, fill: true) { m.setAutoReply(text: own) }
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            own = AUTO_REPLIES.contains(st.autoReplyText) ? "" : st.autoReplyText
        }
    }
}

/// Crash detection: what it does, the switch, and a safe try-out of the countdown.
struct CrashBody: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    var body: some View {
        let st = m.s.settings, p = m.s.profile
        VStack(alignment: .leading, spacing: 0) {
            Gap(8)
            Txt("If you fall while riding, Waylink sounds an alarm and counts down 30 seconds. Tap I’m OK to stop it. If you don’t, it opens a call to your emergency contact and shows SOS.", T.sheetLead, c.ink2)
            Gap(16)
            ListCard(flat: true) {
                ListRow("Crash detection", desc: st.crashDetect ? "On while you ride" : "Off", icon: "siren", chevron: false, compact: true) {
                    WSwitch(on: st.crashDetect, label: "Crash detection") { m.toggleSetting("crashDetect") }
                }
                Hairline(start: 66)
                ListRow("Who gets called", desc: p.icePhone.isBlank ? "Add an emergency contact first" : "\(p.iceName.ifBlank("Emergency contact")) · \(p.icePhone)",
                        icon: "heart", compact: true) { nav.close(); nav.goPage("profile") }
            }
            Gap(16)
            HStack(alignment: .top, spacing: 10) {
                Ic("info", size: 16, tint: c.ink3)
                Txt("It needs a hard hit while moving, then the bike stopped and the phone lying still. Potholes, speed breakers and a dropped phone at rest don’t set it off. Keep the phone on you or on the bike, with Waylink open or recording. iPhone asks for one tap before a call goes out.",
                    T.row, c.ink3)
            }
            Gap(16)
            Btn("Try the countdown", kind: .line, icon: "timer", fill: true) { nav.close(); m.crashDetected(test: true) }
            Hint("The try-out is silent and calls no one.")
        }
    }
}

/// A generic left switch of a Bluetooth Pulsar as the rider sees it: dip switch, the M button, indicator, horn and
/// the pass trigger at the front. The M button pulses, since it's the one that answers. Simplified, not to scale.
struct HandlebarSample: View {
    @State private var start = Date()
    @Environment(\.w) private var c

    var body: some View {
        ZStack(alignment: .topLeading) {
            c.inkA(0.04)
            if Motion.still { drawing(0.5) } else {
                TimelineView(.animation) { tl in drawing(tl.date.timeIntervalSince(start).truncatingRemainder(dividingBy: 1.4) / 1.4) }
            }
            VStack(alignment: .leading, spacing: 0) {
                Txt("Mode (M) button", T.rowSub.with(size: 13, weight: 600, lineHeight: 16), c.ink)
                Txt("Marked M or with a phone. Answers and declines calls", T.rowSub.with(size: 11, lineHeight: 14), c.ink3)
            }
            .padding(.leading, 204).padding(.trailing, 12).offset(y: 40)
            Txt("Left switch, simplified. Layout varies by model.", T.rowSub.with(size: 10, lineHeight: 13), c.ink3)
                .padding(.leading, 204).padding(.trailing, 12).offset(y: 150)
        }
        .frame(maxWidth: .infinity).frame(height: 206)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Drawing of the left handlebar switch with the M button highlighted")
    }

    private func drawing(_ pulse: Double) -> some View {
        let accent = c.accent, bg = c.card
        return Canvas { ctx, _ in
            func rr(_ col: Color, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) {
                ctx.fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r), with: .color(col))
            }
            func line(_ col: Color, _ a: CGPoint, _ b: CGPoint, _ w: CGFloat, round: Bool = false) {
                var p = Path(); p.move(to: a); p.addLine(to: b)
                ctx.stroke(p, with: .color(col), style: StrokeStyle(lineWidth: w, lineCap: round ? .round : .butt))
            }
            func circle(_ col: Color, _ r: CGFloat, _ o: CGPoint) {
                ctx.fill(Path(ellipseIn: CGRect(x: o.x - r, y: o.y - r, width: 2 * r, height: 2 * r)), with: .color(col))
            }
            let grey = Color(argb: 0xFF9AA1A8)
            // The bar runs under the switch; the rubber grip sticks out on the left.
            rr(Color(argb: 0xFF8F969D), 150, 94, 40, 18, 9)
            rr(Color(argb: 0xFF26292D), -20, 86, 64, 34, 14)
            var gx: CGFloat = 4
            while gx < 40 { line(Color(argb: 0xFF383C41), CGPoint(x: gx, y: 90), CGPoint(x: gx, y: 116), 2); gx += 6 }
            // The housing: a rounded pod, lit from above.
            var pod = Path()
            pod.move(to: CGPoint(x: 60, y: 40))
            pod.addCurve(to: CGPoint(x: 108, y: 18), control1: CGPoint(x: 60, y: 22), control2: CGPoint(x: 80, y: 18))
            pod.addCurve(to: CGPoint(x: 162, y: 44), control1: CGPoint(x: 140, y: 18), control2: CGPoint(x: 160, y: 24))
            pod.addLine(to: CGPoint(x: 166, y: 160))
            pod.addCurve(to: CGPoint(x: 112, y: 190), control1: CGPoint(x: 166, y: 184), control2: CGPoint(x: 146, y: 190))
            pod.addCurve(to: CGPoint(x: 56, y: 160), control1: CGPoint(x: 78, y: 190), control2: CGPoint(x: 56, y: 184))
            pod.closeSubpath()
            ctx.fill(pod, with: .linearGradient(Gradient(colors: [Color(argb: 0xFF2B2F34), Color(argb: 0xFF17191C)]), startPoint: CGPoint(x: 0, y: 18), endPoint: CGPoint(x: 0, y: 190)))
            ctx.stroke(pod, with: .color(Color(argb: 0xFF3B4046)), lineWidth: 1.5)
            // Pass trigger at the front edge, under the index finger.
            rr(Color(argb: 0xFF41464C), 162, 34, 9, 26, 4)
            // Headlamp high / low rocker.
            rr(Color(argb: 0xFF3A3F45), 80, 30, 60, 20, 10)
            line(grey, CGPoint(x: 92, y: 40), CGPoint(x: 102, y: 40), 1.5, round: true)
            for y in [35.0, 40.0, 45.0] { line(grey, CGPoint(x: 118, y: y), CGPoint(x: 128, y: y), 1.5, round: true) }
            // The M button, in the accent, with a ring that grows and fades. A small phone badge says it handles calls.
            let call = CGPoint(x: 110, y: 78), r: CGFloat = 17
            let p = CGFloat(pulse)
            circle(accent.opacity(0.35 * (1 - pulse)), r + 14 * p, call)
            circle(accent, r, call)
            ctx.draw(Text("M").font(.system(size: 15, weight: .bold)).foregroundColor(.white), at: call)
            let badge = CGPoint(x: call.x + r * 0.78, y: call.y - r * 0.78)
            circle(Color(argb: 0xFF1E2124), 8, badge)
            circle(.white, 6.5, badge)
            ctx.fill(handset(badge, 3.6), with: .color(accent))
            // Indicator slider with its arrows.
            rr(Color(argb: 0xFF34383D), 72, 104, 80, 22, 11)
            rr(Color(argb: 0xFF555B62), 101, 106, 22, 18, 9)
            ctx.fill(arrow(CGPoint(x: 82, y: 115), 4, left: true), with: .color(grey))
            ctx.fill(arrow(CGPoint(x: 142, y: 115), 4, left: false), with: .color(grey))
            // Horn.
            rr(Color(argb: 0xFF3F444A), 76, 140, 72, 30, 12)
            ctx.draw(Text("HORN").font(.system(size: 7.5, weight: .bold)).kerning(0.6).foregroundColor(Color(argb: 0xFFB8BEC5)), at: CGPoint(x: 112, y: 155))
            // A leader out to the label, with a halo so it reads over the switch.
            let end = CGPoint(x: 196, y: 58)
            line(bg, CGPoint(x: call.x + r, y: call.y), end, 4)
            line(accent, CGPoint(x: call.x + r, y: call.y), end, 1.5)
            circle(accent, 2.5, end)
        }
    }

    /// A phone handset glyph centred on [o].
    private func handset(_ o: CGPoint, _ s: CGFloat) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: o.x - s * 0.95, y: o.y - s * 0.55))
        p.addCurve(to: CGPoint(x: o.x + s * 0.55, y: o.y + s * 0.95), control1: CGPoint(x: o.x - s * 0.95, y: o.y + s * 0.4), control2: CGPoint(x: o.x - s * 0.4, y: o.y + s * 0.95))
        p.addLine(to: CGPoint(x: o.x + s * 0.95, y: o.y + s * 0.55))
        p.addLine(to: CGPoint(x: o.x + s * 0.45, y: o.y + s * 0.15))
        p.addLine(to: CGPoint(x: o.x + s * 0.1, y: o.y + s * 0.45))
        p.addCurve(to: CGPoint(x: o.x - s * 0.45, y: o.y - s * 0.1), control1: CGPoint(x: o.x - s * 0.2, y: o.y + s * 0.3), control2: CGPoint(x: o.x - s * 0.3, y: o.y + s * 0.2))
        p.addLine(to: CGPoint(x: o.x - s * 0.15, y: o.y - s * 0.45))
        p.addLine(to: CGPoint(x: o.x - s * 0.55, y: o.y - s * 0.95))
        p.closeSubpath()
        return p
    }

    private func arrow(_ o: CGPoint, _ s: CGFloat, left: Bool) -> Path {
        let k: CGFloat = left ? -1 : 1
        var p = Path()
        p.move(to: CGPoint(x: o.x + k * s, y: o.y))
        p.addLine(to: CGPoint(x: o.x - k * s * 0.6, y: o.y - s))
        p.addLine(to: CGPoint(x: o.x - k * s * 0.6, y: o.y + s))
        p.closeSubpath()
        return p
    }
}

/// Where the M button is, what it does outside a call, and what a press and a hold do, as the owner's manual has it.
struct HandlebarBody: View {
    let model: BikeModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    var body: some View {
        let cx = model.connect
        VStack(alignment: .leading, spacing: 0) {
            Gap(8)
            HandlebarSample()
            Gap(16)
            HStack(alignment: .top, spacing: 10) {
                Ic("check", size: 16, tint: c.sageInk)
                Txt(cx.map { "Built in on the \(model.name) from \($0.since): the \($0.button) on the left switch. Nothing to buy or fit." }
                    ?? "Bajaj doesn’t list a Bluetooth display for the \(model.name), so it may not have this button. On Bluetooth Pulsars it’s the Mode (M) button on the left switch.",
                    T.row.with(lineHeight: 20), c.ink2)
            }
            Gap(10)
            HStack(alignment: .top, spacing: 10) {
                Ic("info", size: 16, tint: c.ink3)
                Txt("With no call, M just flips the display between ODO and trips, and the phone never hears it. During a call it clears the call from the display. iPhone doesn’t let apps answer or end a real call, so pick up on the phone or your headset.",
                    T.row.with(lineHeight: 20), c.ink3)
            }
            Gap(18)
            ListCard(flat: true) {
                ListRow("Press, under 1 second", desc: "Answers a test call", icon: "hand", chevron: false, compact: true)
                Hairline(start: 66)
                ListRow("Hold, over 3 seconds", desc: "Declines or ends it on the display", icon: "hand", chevron: false, compact: true)
            }
            if !Platform.caps.readMessages {
                Gap(12)
                ListCard(flat: true) {
                    ListRow("Answer calls without touching the phone", desc: "Auto-Answer and a helmet headset", icon: "phone", compact: true) { nav.open("ios-answer") }
                }
            }
        }
    }
}

/// A sample of the bike's display: the dark LCD with its status strip (time, signal, battery, link) and one screen:
/// a turn, a call, or missed calls. A picture of the idea, not the exact cluster artwork, which differs by model.
struct ClusterSample: View {
    let kind: String
    var street = true
    var body: some View {
        let ink = Color(argb: 0xFFE9EEF2), dim = Color(argb: 0xFF7C8791), amber = Color(argb: 0xFFFFB547)
        func mono(_ size: CGFloat, _ bold: Bool = false) -> Font { .system(size: size, weight: bold ? .bold : .regular, design: .monospaced) }
        let what = kind == "call" ? "an incoming call" : kind == "missed" ? "missed calls" : "the next turn"
        return VStack(spacing: 0) {
            // Status strip: what the phone sends every few seconds.
            HStack(spacing: 8) {
                Text("10:42").font(mono(12, true)).foregroundColor(ink)
                Spacer()
                Bars(n: 4, of: 4, on: ink, off: dim)
                Battery(bars: 3, on: ink, off: dim)
                Ic("bt", size: 12, tint: Color(argb: 0xFF59A8FF))
            }
            ZStack {
                switch kind {
                case "call":
                    VStack(spacing: 0) {
                        Ic("phone", size: 22, tint: Color(argb: 0xFF4CD27A))
                        Spacer().frame(height: 4)
                        Text(Platform.caps.callerNames ? "AMMA" : "PHONE CALL").font(mono(20, true)).kerning(2).foregroundColor(ink)
                        Text("INCOMING").font(mono(10)).kerning(2).foregroundColor(dim)
                    }
                case "missed":
                    HStack(spacing: 8) {
                        Ic("missed", size: 22, tint: amber)
                        Text("2 MISSED").font(mono(18, true)).kerning(1).foregroundColor(ink)
                    }
                default:
                    HStack(spacing: 14) {
                        TurnArrow(glyph: Maneuvers.of("TURN_RIGHT").glyph, sw: 11).frame(width: 44, height: 54)
                        VStack(alignment: .leading, spacing: 0) {
                            HStack(alignment: .lastTextBaseline, spacing: 0) {
                                Text("250").font(mono(28, true)).foregroundColor(ink)
                                Text(" m").font(mono(13)).foregroundColor(dim)
                            }
                            if street { Text("BRIGADE RD").font(mono(11)).kerning(1).foregroundColor(dim).lineLimit(1) }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            if kind == "turn" {
                HStack {
                    Text("4.2 km").font(mono(11)).foregroundColor(dim)
                    Spacer()
                    Text("ETA 10:56").font(mono(11)).foregroundColor(dim)
                }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(Color(argb: 0xFF0E1114), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color(argb: 0xFF30363C), lineWidth: 1))
        .padding(7)
        .background(Color(argb: 0xFF26292D), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .aspectRatio(1.9, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Sample of the bike display showing \(what)")
    }
}

private struct Bars: View {
    let n, of: Int
    let on, off: Color
    var body: some View {
        HStack(alignment: .bottom, spacing: 1.5) {
            ForEach(0..<of, id: \.self) { i in Rectangle().fill(i < n ? on : off).frame(width: 3, height: 4 + CGFloat(i) * 2.5) }
        }
    }
}

private struct Battery: View {
    let bars: Int
    let on, off: Color
    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 1) {
                ForEach(0..<3, id: \.self) { i in Rectangle().fill(i < bars ? on : off).frame(width: 3, height: 6) }
            }
            .padding(1.5)
            .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(on, lineWidth: 1))
            Rectangle().fill(on).frame(width: 1.5, height: 3)
        }
    }
}

/// The sheet behind the bike-display samples: [kind] turn, call or all, with the Street names switch beside the turn.
struct ClusterSheetBody: View {
    let kind: String
    @EnvironmentObject var m: AppModel
    @Environment(\.w) private var c
    var body: some View {
        let streetNames = m.s.settings.streetNames
        let parts = kind == "all" ? ["turn", "call", "missed"] : [kind]
        VStack(alignment: .leading, spacing: 0) {
            Gap(8)
            Txt("A sample of what your bike’s display shows. The exact look differs by model.", T.sheetLead, c.ink2)
            ForEach(parts, id: \.self) { k in
                Gap(16)
                SheetEyebrow(k == "call" ? "Incoming call" : k == "missed" ? "Missed calls" : "Next turn")
                ClusterSample(kind: k, street: streetNames)
                if k == "turn" {
                    Gap(8)
                    ListCard(flat: true) {
                        ListRow("Street names on the bike", desc: "Road name under the distance", icon: "eye") {
                            WSwitch(on: streetNames, label: "Street names on the bike") { m.toggleSetting("streetNames") }
                        }
                    }
                }
                Txt(k == "call" ? (Platform.caps.callerNames ? "The caller’s name from your contacts. A handlebar tap answers, a long press declines." : "“Phone call” while it rings. iPhone keeps the caller’s name private.")
                    : k == "missed" ? "A count only. Names and messages stay on the phone."
                    : "The arrow, the distance to it, what’s left and when you’ll arrive. The street shows if Street names is on.",
                    T.row.with(size: 13.5, lineHeight: 21), c.ink3)
                    .padding(.top, 8).padding(.horizontal, 4)
            }
            Gap(16)
            Txt("Along the top: time, your phone’s signal and battery, and the Bluetooth link.", T.row.with(size: 13.5, lineHeight: 21), c.ink3).padding(.horizontal, 4)
        }
    }
}
