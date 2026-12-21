import Foundation
import UIKit

/// A troubleshooting log the rider records on purpose (Krishna, 12-21): Settings › Help › Record a log, reproduce the
/// problem, then Stop and share sends a plain text file through the share sheet. It holds app events only (the
/// Bluetooth link, location, navigation, messages shown), never names, numbers, places or coordinates.
@MainActor
final class DiagLog: ObservableObject {
    static let shared = DiagLog()
    @Published private(set) var on = false
    @Published private(set) var count = 0
    private var lines: [String] = []
    private var started = Date()
    private let maxLines = 5000
    private let clock: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "HH:mm:ss.SSS"; return f }()

    func start() {
        lines = []; count = 0; started = Date(); on = true
        let d = UIDevice.current
        note("Waylink \(APP_VERSION) on \(d.model), iOS \(d.systemVersion)")
        note("Recording started")
    }

    /// Adds one line while recording; does nothing otherwise.
    func note(_ text: String) {
        guard on else { return }
        if lines.count >= maxLines { lines.removeFirst(lines.count - maxLines + 1) }
        lines.append("\(clock.string(from: Date()))  \(text)")
        count = lines.count
    }

    /// Ends the recording and opens the share sheet with the file. False if the sheet couldn't open.
    @discardableResult
    func stopAndShare() -> Bool {
        note("Recording stopped after \(Int(Date().timeIntervalSince(started))) s")
        on = false
        let stamp: String = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd-HHmm"; return f.string(from: started) }()
        let text = lines.joined(separator: "\n") + "\n"
        return Share.file(Data(text.utf8), name: "waylink-log-\(stamp).txt")
    }

    func discard() { on = false; lines = []; count = 0 }
}
