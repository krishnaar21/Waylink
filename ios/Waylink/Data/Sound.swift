import AVFoundation

/// The web app's sound effects (js/sound.js), the same rendered patches the Android app plays.
/// Everything is silent when the "Sound effects" setting is off. Plays alongside other audio (music, maps voice).
final class Sound {
    enum Fx: String, CaseIterable {
        case engineStart = "snd_engine_start", revUp = "snd_rev_up", engineOff = "snd_engine_off"
        case clickOn = "snd_click_on", clickOff = "snd_click_off", horn = "snd_horn"
        case swipeL = "snd_swipe_l", swipeR = "snd_swipe_r", blip = "snd_blip"
    }

    var enabled = true
    private var players: [Fx: [AVAudioPlayer]] = [:]
    private let rev = Rev()

    init() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        for fx in Fx.allCases {
            guard let url = Bundle.main.url(forResource: fx.rawValue, withExtension: "m4a") else { continue }
            // Two voices per effect, so quick taps overlap instead of cutting each other off.
            players[fx] = (0..<2).compactMap { _ in
                let p = try? AVAudioPlayer(contentsOf: url)
                p?.enableRate = true
                p?.prepareToPlay()
                return p
            }
        }
    }

    func play(_ fx: Fx, rate: Float = 1) {
        guard enabled, let list = players[fx], !list.isEmpty else { return }
        let p = list.first { !$0.isPlaying } ?? list[0]
        p.currentTime = 0
        p.rate = min(max(rate, 0.5), 2)
        p.play()
    }

    func click(_ on: Bool = true) { play(on ? .clickOn : .clickOff) }
    func swipe(_ dir: Int) { play(dir > 0 ? .swipeL : .swipeR) }

    /// A slider move revs the engine to the value (0…1), as the web's revTo.
    func tick(_ p: Double) { if enabled { rev.to(p) } }
}

/// The web's _revTo, synthesised live: one running engine whose revs follow a slider. A pulse wave at the firing
/// rate (1300–7500 rpm / 120), a tanh shaper, a 140 Hz body peak and a lowpass that opens with the revs.
/// Quiet when nudged, fuller when dragged fast; 260 ms after the last move it drops to idle and fades out.
private final class Rev {
    private let rate = 44100.0
    private let table: [Float] = {
        var t = [Float](repeating: 0, count: 2048)
        for i in 0..<t.count {
            var v = 0.0
            let ph = Double(i) * 2 * .pi / Double(t.count)
            for k in 1..<48 { v += (2.0 / (Double(k) * .pi)) * sin(Double(k) * .pi * 0.16) * exp(-Double(k) / 26.0) * sin(Double(k) * ph) }
            t[i] = Float(v)
        }
        let peak = t.map { abs($0) }.max() ?? 1
        return t.map { $0 / peak }
    }()
    private let lock = NSLock()
    private var target: Double = 0, level: Double = 0, lastAt: Double = 0, lastP: Double = -1
    private var engine: AVAudioEngine?
    // Synth state, touched only on the audio thread.
    private var phase = 0.0, f = 1300.0 / 120, g = 0.0, lp = 260 + 1300 * 0.42, stoppedAt = 0.0
    private var ax1 = 0.0, ax2 = 0.0, ay1 = 0.0, ay2 = 0.0, bx1 = 0.0, bx2 = 0.0, by1 = 0.0, by2 = 0.0
    private lazy var peak = biquadPeak(140, 1.4, 9)

    private func now() -> Double { ProcessInfo.processInfo.systemUptime }

    func to(_ p0: Double) {
        let p = min(max(p0, 0), 1)
        lock.lock()
        let t = now()
        let dt = max(0.016, t - lastAt)
        let speed = (lastP < 0 || t - lastAt > 0.26) ? 0 : abs(p - lastP) / dt
        lastP = p; lastAt = t
        target = p; level = 0.08 + min(1, speed / 3) * 0.17
        lock.unlock()
        if engine == nil { start() }
    }

    private func start() {
        let e = AVAudioEngine()
        let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)!
        let node = AVAudioSourceNode(format: format) { [weak self] _, _, frames, abl -> OSStatus in
            guard let self else { return noErr }
            let buf = UnsafeMutableAudioBufferListPointer(abl)[0]
            let out = buf.mData!.assumingMemoryBound(to: Float.self)
            self.render(out, Int(frames))
            return noErr
        }
        e.attach(node)
        e.connect(node, to: e.mainMixerNode, format: format)
        do { try e.start(); engine = e } catch { engine = nil }
    }

    private func render(_ out: UnsafeMutablePointer<Float>, _ n: Int) {
        lock.lock(); let tgt = target, lvl = level, last = lastAt; lock.unlock()
        let t = now()
        let idle = t - last > 0.26
        if idle && stoppedAt == 0 { stoppedAt = t }
        if !idle { stoppedAt = 0 }
        if stoppedAt != 0 && t - stoppedAt > 0.8 {
            for i in 0..<n { out[i] = 0 }
            DispatchQueue.main.async { [weak self] in self?.engine?.stop(); self?.engine = nil }
            return
        }
        let rpm = idle ? 1300.0 : 1300.0 + tgt * 6200.0
        let fT = rpm / 120.0
        let gT = (idle && t - stoppedAt > 0.15) ? 0.0 : lvl
        let lpT = min(5200.0, 260 + rpm * 0.42)
        let bs = Double(n) / rate
        f += (fT - f) * (1 - exp(-bs / (idle ? 0.12 : 0.03)))
        lp += (lpT - lp) * (1 - exp(-bs / 0.06))
        let lpc = biquadLow(lp, 2.2)
        let g0 = g
        g += (gT - g) * (1 - exp(-bs / (idle ? 0.1 : 0.05)))
        for i in 0..<n {
            phase += f / rate; if phase >= 1 { phase -= 1 }
            let x = tanh(3.0 * Double(table[Int(phase * Double(table.count)) & (table.count - 1)])) * 0.9
            let a = peak[0] * x + peak[1] * ax1 + peak[2] * ax2 - peak[3] * ay1 - peak[4] * ay2
            ax2 = ax1; ax1 = x; ay2 = ay1; ay1 = a
            let b = lpc[0] * a + lpc[1] * bx1 + lpc[2] * bx2 - lpc[3] * by1 - lpc[4] * by2
            bx2 = bx1; bx1 = a; by2 = by1; by1 = b
            let gi = g0 + (g - g0) * Double(i) / Double(n)
            out[i] = Float(min(max(b * gi * 0.25 * 2.2, -1), 1))
        }
    }

    /// RBJ cookbook coefficients, normalised: b0, b1, b2, a1, a2.
    private func biquadPeak(_ fc: Double, _ q: Double, _ db: Double) -> [Double] {
        let a = pow(10, db / 40), w = 2 * .pi * fc / rate, al = sin(w) / (2 * q), cs = cos(w)
        let a0 = 1 + al / a
        return [(1 + al * a) / a0, -2 * cs / a0, (1 - al * a) / a0, -2 * cs / a0, (1 - al / a) / a0]
    }
    private func biquadLow(_ fc: Double, _ q: Double) -> [Double] {
        let w = 2 * .pi * fc / rate, al = sin(w) / (2 * q), cs = cos(w), a0 = 1 + al
        return [(1 - cs) / 2 / a0, (1 - cs) / a0, (1 - cs) / 2 / a0, -2 * cs / a0, (1 - al) / a0]
    }
}
