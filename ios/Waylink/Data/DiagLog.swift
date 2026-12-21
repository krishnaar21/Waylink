import Foundation
import UIKit

/// A troubleshooting log the rider records on purpose (Krishna, 12-21): Settings › Record a log asks first, then
/// notes what the app does while the problem is repeated. Stop saves it and opens the share sheet; after 20 minutes it
/// stops and saves by itself. It holds app events only (the Bluetooth link, location, navigation, messages shown),
/// never names, numbers, places or coordinates. Files go to Documents/Logs, which the Files app shows.
@MainActor
final class DiagLog: ObservableObject {
    static let shared = DiagLog()
    static let limit: TimeInterval = 20 * 60
    @Published private(set) var on = false
    @Published private(set) var count = 0
    @Published private(set) var started = Date()
    private var lines: [String] = []
    private var timer: Task<Void, Never>?
    private let maxLines = 5000
    private let clock: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "HH:mm:ss.SSS"; return f }()

    /// [onAuto] gets the saved file when the 20-minute limit stops the recording.
    func start(onAuto: @escaping (URL) -> Void) {
        lines = []; count = 0; started = Date(); on = true
        let d = UIDevice.current
        note("Waylink \(APP_VERSION) on \(d.model), iOS \(d.systemVersion)")
        note("Recording started")
        timer?.cancel()
        timer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(DiagLog.limit))
            guard let self, !Task.isCancelled, self.on else { return }
            self.note("Stopped by itself after 20 minutes")
            if let url = self.save() { onAuto(url) }
        }
    }

    /// Adds one line while recording; does nothing otherwise.
    func note(_ text: String) {
        guard on else { return }
        if lines.count >= maxLines { lines.removeFirst(lines.count - maxLines + 1) }
        lines.append("\(clock.string(from: Date()))  \(text)")
        count = lines.count
    }

    /// Ends the recording and writes the file. Nil if it couldn't be written.
    @discardableResult
    func save() -> URL? {
        note("Recording stopped after \(Int(Date().timeIntervalSince(started))) s")
        on = false; timer?.cancel(); timer = nil
        let stamp: String = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd-HHmm"; return f.string(from: started) }()
        do {
            let dir = try DiagLog.folder()
            let url = dir.appendingPathComponent("waylink-log-\(stamp).txt")
            try Data((lines.joined(separator: "\n") + "\n").utf8).write(to: url, options: .atomic)
            return url
        } catch { return nil }
    }

    /// Stop: saves the file, then opens the share sheet with it. False if either failed.
    func stopAndShare() -> Bool {
        guard let url = save() else { return false }
        return Share.present([url])
    }

    func discard() { on = false; timer?.cancel(); timer = nil; lines = []; count = 0 }

    static func folder() throws -> URL {
        let docs = try FileManager.default.url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let dir = docs.appendingPathComponent("Logs", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Opens the Files app at the log's folder; the share sheet if Files can't open it.
    static func openFolder(_ file: URL) {
        let dir = file.deletingLastPathComponent()
        if let u = URL(string: "shareddocuments://" + dir.path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)!), UIApplication.shared.canOpenURL(u) {
            UIApplication.shared.open(u)
        } else { _ = Share.present([file]) }
    }
}
