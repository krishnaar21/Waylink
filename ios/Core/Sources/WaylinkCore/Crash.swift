import Foundation

/// Crash detection from the phone's accelerometer and GPS speed, tuned to miss potholes, speed breakers and a
/// dropped phone. A crash needs all three, in order: moving (MOVING_KMH within 15 s), an impact (IMPACT_G or more),
/// then stopped and lying still for STILL_MS within SETTLE_MS. Riding on at speed after the jolt cancels it.
public final class CrashLogic {
    private var fastAt = -1, impactAt = -1, stillSince = -1, lastSpeedAt = -1
    private var lastKmh = 0.0
    public init() {}

    public func speed(_ t: Int, _ kmh: Double) {
        lastKmh = kmh; lastSpeedAt = t
        if kmh >= Self.MOVING_KMH { fastAt = t }
        if impactAt >= 0 && t - impactAt > 1500 && kmh >= Self.RIDING_ON_KMH { reset() }
    }

    /// `g`: the length of the acceleration vector in g. True once, when a crash is confirmed.
    public func accel(_ t: Int, _ g: Double) -> Bool {
        if impactAt < 0 {
            if g >= Self.IMPACT_G && fastAt >= 0 && t - fastAt <= 15_000 { impactAt = t; stillSince = -1 }
            return false
        }
        if t - impactAt > Self.SETTLE_MS + Self.STILL_MS { reset(); return false }
        if t - impactAt < 1500 { return false }
        let still = abs(g - 1.0) < Self.STILL_BAND
        if !still { stillSince = -1; return false }
        if stillSince < 0 { stillSince = t }
        let stopped = (lastSpeedAt >= impactAt && lastKmh < Self.STOPPED_KMH) || (lastSpeedAt < impactAt && t - impactAt > 4000)
        if stopped && t - stillSince >= Self.STILL_MS { reset(); return true }
        return false
    }

    public func reset() { impactAt = -1; stillSince = -1 }

    public static let MOVING_KMH = 20.0, RIDING_ON_KMH = 12.0, STOPPED_KMH = 5.0, IMPACT_G = 4.0, STILL_BAND = 0.25
    public static let SETTLE_MS = 10_000, STILL_MS = 5_000
    /// How long the rider has to say "I'm OK" before Waylink calls for help.
    public static let COUNTDOWN_S = 30
}
