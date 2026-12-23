import Foundation

/// Saving, loading and backups. The JSON is the same shape the web app and Android write, so backups move both ways.
public enum Vault {
    static let encoder: JSONEncoder = { let e = JSONEncoder(); e.outputFormatting = [.sortedKeys]; return e }()

    public static func encode(_ s: AppState) -> Data { (try? encoder.encode(s)) ?? Data() }

    /// Reads saved state; anything unreadable starts fresh rather than crashing.
    public static func decode(_ data: Data?) -> AppState {
        guard let data, !data.isEmpty, let s = try? JSONDecoder().decode(AppState.self, from: data) else { return freshState() }
        return normalise(s)
    }

    /// A backup file: { format: "waylink-vault", version: 2, exported, data }. Pairing and papers are left out.
    public static func export(_ s: AppState, now: Int = nowMs()) -> Data {
        var data = s
        data.vehicles = s.vehicles.map { var v = $0; v.bike = PairedBike(); return v }
        data.glove = []
        let iso = ISO8601DateFormatter(); iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        struct Wrap: Encodable { let format = "waylink-vault"; let version = 2; let exported: String; let data: AppState }
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return (try? e.encode(Wrap(exported: iso.string(from: Date(timeIntervalSince1970: Double(now) / 1000)), data: data))) ?? Data()
    }

    public struct NotABackup: LocalizedError { public var errorDescription: String? { "That isn’t a backup from this app." } }

    static let FORMATS: Set<String> = ["waylink-vault", "rev-vault", "kickstart-vault", "pulsarnav-vault"]

    /// Accepts a wrapped backup or bare state from the web app, Android or this app.
    public static func `import`(_ data: Data) throws -> AppState {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw NotABackup() }
        var body: [String: Any] = root
        if let fmt = root["format"] as? String, FORMATS.contains(fmt) {
            guard let d = root["data"] as? [String: Any] else { throw NotABackup() }
            body = d
        }
        guard let vehicles = body["vehicles"] as? [Any], !vehicles.isEmpty,
              let raw = try? JSONSerialization.data(withJSONObject: body),
              var s = try? JSONDecoder().decode(AppState.self, from: raw) else { throw NotABackup() }
        s = normalise(s)
        s.onboarded = true; s.glove = []
        s.profile.photo = ownPhoto(s.profile.photo)
        s.vehicles = s.vehicles.map { old in
            var v = old
            v.photo = ownPhoto(old.photo); v.photoSrc = ownPhoto(old.photoSrc)
            v.parking?.photo = ownPhoto(old.parking?.photo)
            return v
        }
        return s
    }

    /// A picture path from a backup, only if it names one of Waylink's own pictures. A backup can come from anyone,
    /// and these paths are opened and deleted later.
    public static func ownPhoto(_ path: String?) -> String? {
        guard let path else { return nil }
        let parts = path.components(separatedBy: CharacterSet(charactersIn: "/\\"))
        guard let name = parts.last, name.fullMatch("(profile|bike|sticker|p)-[0-9]{1,20}\\.(jpg|png|webp)"), !parts.contains(".."), !parts.contains(".") else { return nil }
        return path
    }

    /// Keeps state valid: a vehicle always exists, the active one is real, the theme is a known one.
    public static func normalise(_ s: AppState) -> AppState {
        var out = s
        if out.vehicles.isEmpty { let v = newVehicle(); out.vehicles = [v]; out.active = v.id }
        if !out.vehicles.contains(where: { $0.id == out.active }) { out.active = out.vehicles[0].id }
        if !["auto", "paper", "obsidian", "amoled", "sketch", "sketchdark"].contains(out.settings.theme) { out.settings.theme = "auto" }
        if !out.profile.avatar.fullMatch("a([1-9]|1[01])") { out.profile.avatar = "a1" }
        return out
    }
}
