import Foundation

/// The OTC Engineering cluster protocol, ported byte for byte from the Android core (itself from
/// web-v0/js/protocol.js and PulsarNav's OtcPacketBuilder). Do not change layouts without checking on a cluster.
public enum ClusterProtocol {
    public enum Uuid {
        public static let SERVICE = "0010676e-6972-6565-6e69-676e4543544f"
        public static let TBT = "0110676e-6972-6565-6e69-676e4543544f"
        public static let GENERAL = "0210676e-6972-6565-6e69-676e4543544f"
        public static let MISSED_CALL = "0310676e-6972-6565-6e69-676e4543544f"
        public static let ALERTS = "0410676e-6972-6565-6e69-676e4543544f"
        public static let BUTTONS = "0a10676e-6972-6565-6e69-676e4543544f"
    }
    public static let TBT = 48, GENERAL = 89, LEGACY = 55, ALERT = 44, MISSED = 63
    public static let TBT_STREAM_MS = 800, HEARTBEAT_MS = 5000, BUTTON_POLL_MS = 700

    public enum Call { public static let NO_CALL = 0, INCOMING = 1, OUTGOING = 2, ACTIVE = 3, END = 4 }

    private static func sum8(_ b: [UInt8], _ n: Int) -> UInt8 { var s = 0; for i in 0..<n { s = (s + Int(b[i])) & 0xff }; return UInt8(s) }
    private static func ascii(_ s: String) -> [UInt8] { s.unicodeScalars.map { UInt8($0.value & 0x7f) } }
    private static func b8(_ v: Int) -> UInt8 { UInt8(truncatingIfNeeded: v) }

    public static func sanitizeAscii(_ input: String?, _ max: Int) -> String {
        guard let input, !input.isBlank else { return "" }
        let c = String(String.UnicodeScalarView(input.unicodeScalars.map { (0x20...0x7E).contains($0.value) ? $0 : " " })).trimmed
        return c.count > max ? c.take(max) : c
    }
    private static func sanitizePhone(_ p: String?) -> String {
        guard let p, !p.isBlank else { return "" }
        let d = p.filter { $0.isASCII && ($0.isNumber || $0 == "+") }
        return d.count > 18 ? d.take(18) : d
    }

    /// [unit, iHigh, iLow, fracHigh, fracLow]; metres below 1000 (unit 1), else km with 2 decimals (unit 0).
    public static func formatDistance(_ d: Double) -> [Int] {
        let unit: Int, v: Double
        if d < 1000 { v = d.rounded(.down); unit = 1 } else { v = d / 1000; unit = 0 }
        let i = Int(Int64(v))
        let frac = Int(Int64((v - Double(i)) * 100))
        return [unit, (i >> 8) & 0xff, i & 0xff, (frac >> 8) & 0xff, frac & 0xff]
    }

    /// 48-byte turn-by-turn frame.
    public static func tbtFrame(_ maneuverIcon: Int, _ stepMeters: Double, _ totalMeters: Double, etaHour: Int = 12, etaMinute: Int = 0, isAm: Bool = true,
                                roundaboutExit: Int = 0, streetText: String = "", type: Int = 1) -> [UInt8] {
        let step = formatDistance(max(0, stepMeters))
        let total = formatDistance(max(0, totalMeters))
        var t = streetText.re("[^0-9a-zA-Z.]", " ").trimmed
        if t.count > 31 { t = t.take(31) + "." }
        var b = [UInt8](repeating: 0, count: TBT)
        var b0 = type & 1
        b0 |= (step[0] & 1) << 4
        b0 |= (isAm ? 0 : 1) << 7
        b[0] = b8(b0)
        var icon = maneuverIcon
        if stepMeters >= 0 && stepMeters <= 99 && icon != 72 && icon < 98 { icon += 32 } // blinks under 100 m
        b[1] = b8(icon)
        b[2] = b8(step[4]); b[3] = b8(step[3]); b[4] = b8(step[2]); b[5] = b8(step[1])
        b[6] = b8(etaMinute)
        let h = (1...12).contains(etaHour) ? etaHour : 12
        b[7] = b8((h & 0x0f) | ((roundaboutExit & 0x0f) << 4))
        b[8] = b8(total[4]); b[9] = b8(total[3]); b[10] = b8(total[2]); b[11] = b8(total[1])
        b[12] = b8((total[0] & 1) | (1 << 2)) // GPS active
        if !t.isEmpty { let tb = ascii(t); let n = min(tb.count, 31); b[14] = b8(n); for i in 0..<n { b[15 + i] = tb[i] } }
        b[47] = sum8(b, 47)
        return b
    }
    public static func tbtStopFrame() -> [UInt8] { tbtFrame(0, 0, 0, etaHour: 0, etaMinute: 0, isAm: true, roundaboutExit: 0, streetText: "", type: 0) }

    nonisolated(unsafe) private static var heartbeat = 0
    /// The cluster's battery drawing: 0 is an empty outline. PulsarNav's steps gave 0 to anything under 25 %, so a
    /// phone with 20 % left looked dead on the bike (Krishna, 12-22). Empty now means under 10 %.
    private static func batBars4(_ p: Int) -> Int { p >= 70 ? 3 : p >= 40 ? 2 : p >= 10 ? 1 : 0 }

    /// 89-byte General Status (V2), sent after link-up and every 5 s.
    public static func generalV2(_ batteryPercent: Int, callState: Int = 0, callerName: String? = nil, missedCallCount: Int = 0, volumeLevel: Int = 8,
                                 signalBars: Int = 4, phoneModel: String = "iPhone", callAcceptAck: Int = 0, callRejectAck: Int = 0) -> [UInt8] {
        heartbeat = (heartbeat + 1) & 0xff
        var b = [UInt8](repeating: 0, count: GENERAL)
        b[0] = b8((volumeLevel.clamped(0, 15) & 0x0f) | 0xc0)
        b[1] = b8(((batBars4(batteryPercent) & 3) << 4) | (callState & 0x0f))
        b[2] = b8(signalBars.clamped(0, 7) & 7)
        b[4] = b8(callAcceptAck & 0xff); b[5] = b8(callRejectAck & 0xff)
        b[13] = b8(missedCallCount.clamped(0, 255))
        let hasCaller = callState == Call.INCOMING || callState == Call.ACTIVE
        if hasCaller, let callerName, !callerName.isBlank {
            b[18] = 1
            var clean = sanitizeAscii(callerName, 32)
            if !clean.isEmpty && clean.count <= 6 { clean += "   " } // stops "DADADAD" scrolling
            let bytes = ascii(clean); let len = min(bytes.count, 32)
            for i in 0..<len { b[20 + i] = bytes[i] }; b[19] = b8(len)
        }
        b[54] = b8(heartbeat)
        let mb = ascii(sanitizeAscii(phoneModel, 32)); let ml = min(mb.count, 32)
        b[55] = b8(ml); for i in 0..<ml { b[56 + i] = mb[i] }
        b[88] = sum8(b, 88)
        return b
    }

    /// 55-byte legacy status, sent next to V2 while a call is on, for clusters with older firmware.
    public static func generalLegacy(_ batteryPercent: Int, callState: Int, callerName: String?, missedCallCount: Int, volumeLevel: Int = 8, callAcceptAck: Int = 0, callRejectAck: Int = 0) -> [UInt8] {
        heartbeat = (heartbeat + 1) & 0xff
        var b = [UInt8](repeating: 0, count: LEGACY)
        b[0] = b8((volumeLevel.clamped(0, 15) & 0x0f) | 0xc0)
        let p = batteryPercent
        let bars = p >= 80 ? 4 : p >= 55 ? 3 : p >= 30 ? 2 : p >= 10 ? 1 : 0
        b[1] = b8(((bars & 7) << 3) | (callState & 0x0f))
        b[2] = 4
        b[3] = callState == Call.ACTIVE ? 1 : 0
        b[4] = callState == Call.ACTIVE ? 0 : 1
        b[5] = b8(callAcceptAck & 0xff); b[6] = b8(callRejectAck & 0xff)
        b[13] = b8(missedCallCount.clamped(0, 255))
        let hasCaller = callState == Call.INCOMING || callState == Call.ACTIVE
        if hasCaller, let callerName, !callerName.isBlank {
            b[18] = 1
            var clean = sanitizeAscii(callerName, 30)
            if !clean.isEmpty && clean.count <= 6 { clean += "   " }
            let bytes = ascii(clean); let len = min(bytes.count, 30)
            for i in 0..<len { b[21 + i] = bytes[i] }; b[20] = b8(len)
        }
        b[53] = b8(heartbeat)
        return b
    }

    private static func putEpoch(_ b: inout [UInt8], _ at: Int, _ nowMs: Int) {
        let s = nowMs / 1000
        b[at] = b8(s >> 24); b[at + 1] = b8(s >> 16); b[at + 2] = b8(s >> 8); b[at + 3] = b8(s)
    }

    /// 44-byte text-message alert: the sender's name only, never the text.
    public static func smsAlert(_ sender: String, _ now: Int = nowMs()) -> [UInt8] { var b = whatsAppAlert(sender, now); b[0] = 1; return b }

    /// 44-byte WhatsApp alert: the sender's name only, never the message.
    public static func whatsAppAlert(_ sender: String, _ now: Int = nowMs()) -> [UInt8] {
        var b = [UInt8](repeating: 0, count: ALERT); b[0] = 2
        let nb = ascii(sanitizeAscii(sender, 32)); let n = min(nb.count, 32)
        b[1] = b8(n); for i in 0..<n { b[2 + i] = nb[i] }; putEpoch(&b, 34, now)
        return b
    }

    /// 63-byte missed call.
    public static func missedCall(_ name: String, number: String? = nil, _ now: Int = nowMs()) -> [UInt8] {
        var b = [UInt8](repeating: 0, count: MISSED); b[0] = 1
        let nb = ascii(sanitizeAscii(name, 32)); let n = min(nb.count, 32)
        b[1] = b8(n); for i in 0..<n { b[2 + i] = nb[i] }
        let pb = ascii(sanitizePhone(number)); let pn = min(pb.count, 18)
        b[34] = b8(pn); for i in 0..<pn { b[35 + i] = pb[i] }; putEpoch(&b, 53, now)
        return b
    }

    public static func hex(_ bytes: [UInt8]) -> String { bytes.map { String(format: "%02X", $0) }.joined(separator: " ") }
}
