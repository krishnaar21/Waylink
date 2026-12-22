import CryptoKit
import Foundation
import Security
import WaylinkCore

/// Linking a computer (Waylink for desktop) by QR code: the key exchange and the sealing, byte for byte as
/// relay/PROTOCOL.md, web/js/wlcrypto.js and the Android LinkCrypto. P-256 ECDH, HKDF-SHA256, AES-256-GCM.
enum LinkCrypto {
    static func b64url(_ d: Data) -> String {
        d.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
    static func unb64url(_ s: String) -> Data? {
        var t = s.trimmingCharacters(in: CharacterSet(charactersIn: "=")).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while t.count % 4 != 0 { t += "=" }
        return Data(base64Encoded: t)
    }

    /// What the browser's QR code holds.
    struct Qr { let pairId, secret, pub, relay: String }

    /// Waylink's own relay. A code naming any other server is refused, so a planted code can't send the garage elsewhere.
    static let RELAY = "waylink-relay.krishnaar-work.workers.dev"

    /// Reads waylink://link?v=1&p=…&s=…&k=…&r=…, or nil if it isn't one or names another relay.
    static func parseQr(_ text: String) -> Qr? {
        guard text.hasPrefix("waylink://link?"), let qs = text.split(separator: "?", maxSplits: 1).last else { return nil }
        var q: [String: String] = [:]
        for kv in qs.split(separator: "&") {
            guard let i = kv.firstIndex(of: "="), i > kv.startIndex else { continue }
            q[String(kv[..<i])] = String(kv[kv.index(after: i)...]).removingPercentEncoding
        }
        guard q["v"] == "1", let p = q["p"], let s = q["s"], let k = q["k"], let r = q["r"] else { return nil }
        let id = "^[A-Za-z0-9_-]+$"
        guard p.count == 22, p.matches(id), s.count == 22, s.matches(id), k.count == 87, k.matches(id), r == RELAY else { return nil }
        return Qr(pairId: p, secret: s, pub: k, relay: r)
    }

    /// key: AES-256 key; token: relay bearer token (base64url); linkId: base64url(SHA-256(token))[0..32).
    struct Link { let key: Data; let token: String; let linkId: String }

    struct Bad: Error {}

    static func derive(_ own: P256.KeyAgreement.PrivateKey, otherPub: String, qrSecret: String) throws -> Link {
        guard let raw = unb64url(otherPub), raw.count == 65, raw.first == 4, let salt = unb64url(qrSecret) else { throw Bad() }
        let other = try P256.KeyAgreement.PublicKey(x963Representation: raw)
        let shared = try own.sharedSecretFromKeyAgreement(with: other)
        let okm = shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: salt, sharedInfo: Data("waylink-link-v1".utf8), outputByteCount: 64)
        let bytes = okm.withUnsafeBytes { Data($0) }
        let token = b64url(bytes.subdata(in: 32..<64))
        return Link(key: bytes.subdata(in: 0..<32), token: token, linkId: linkIdOf(token))
    }

    static func linkIdOf(_ token: String) -> String { String(b64url(Data(SHA256.hash(data: unb64url(token) ?? Data()))).prefix(32)) }

    /// 12-byte IV, then AES-GCM ciphertext and tag; additional data "<linkId>:<kind>".
    static func seal(_ key: Data, _ linkId: String, _ kind: String, _ json: String) throws -> Data {
        let box = try AES.GCM.seal(Data(json.utf8), using: SymmetricKey(data: key), nonce: AES.GCM.Nonce(), authenticating: Data("\(linkId):\(kind)".utf8))
        return Data(box.nonce) + box.ciphertext + box.tag
    }

    /// Throws if the bytes were changed, sealed for another link or kind, or with another key.
    static func open(_ key: Data, _ linkId: String, _ kind: String, _ bytes: Data) throws -> String {
        guard bytes.count >= 29 else { throw Bad() }
        let box = try AES.GCM.SealedBox(combined: bytes)
        let d = try AES.GCM.open(box, using: SymmetricKey(data: key), authenticating: Data("\(linkId):\(kind)".utf8))
        return String(decoding: d, as: UTF8.self)
    }
}

/// A computer linked by QR code. [key] is the AES key, base64url. Never leaves the phone except as the relay's bearer [token].
struct Computer: Codable, Equatable, Identifiable {
    var linkId: String
    var token: String
    var key: String
    var relay: String
    var linkedAt: Int
    var ackSeq: Int = 0
    var syncedAt: Int = 0
    var id: String { linkId }
}

/// The computers linked to this phone, kept in the Keychain (this device only), so a copy of the app's files can't read the sync.
enum ComputerStore {
    private static let account = "waylink-computers"
    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "app.waylink.ios", kSecAttrAccount as String: account]
    }

    static func load() -> [Computer] {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return [] }
        return (try? JSONDecoder().decode([Computer].self, from: d)) ?? []
    }

    static func save(_ list: [Computer]) {
        SecItemDelete(query as CFDictionary)
        guard !list.isEmpty, let d = try? JSONEncoder().encode(list) else { return }
        var q = query
        q[kSecValueData as String] = d
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
    }
}

/// Talks to the relay (relay/PROTOCOL.md). Everything sent is sealed first, so the relay only ever sees locked bytes.
final class LinkClient {
    enum Failure: Error { case gone, expired, failed(Int) }
    private let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 15
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: c)
    }()

    /// Links saved by an older version are checked too, so nothing is ever sent to another server.
    private func base(_ relay: String) throws -> String {
        guard relay == LinkCrypto.RELAY else { throw Failure.failed(0) }
        return "https://\(relay)"
    }

    private func call(_ url: String, _ method: String, token: String? = nil, body: Data? = nil, type: String = "application/octet-stream") async throws -> (Int, Data) {
        guard let u = URL(string: url) else { throw Failure.failed(0) }
        var r = URLRequest(url: u)
        r.httpMethod = method
        if let token { r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let body { r.httpBody = body; r.setValue(type, forHTTPHeaderField: "Content-Type") }
        let (d, resp) = try await session.data(for: r)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard d.count <= 5 * 1024 * 1024 else { throw Failure.failed(code) }
        if code == 401 || code == 410 { throw Failure.gone }
        return (code, d)
    }

    private func json(_ o: [String: Any]) -> String { String(decoding: (try? JSONSerialization.data(withJSONObject: o)) ?? Data(), as: UTF8.self) }

    /// Answers the computer's QR code. Returns the new link; the caller uploads the first vault straight after.
    func pair(_ qr: LinkCrypto.Qr, deviceName: String, now: Int = nowMs()) async throws -> Computer {
        let kp = P256.KeyAgreement.PrivateKey()
        let l = try LinkCrypto.derive(kp, otherPub: qr.pub, qrSecret: qr.secret)
        let hello = json(["device": deviceName.take(60), "platform": "ios", "at": now])
        let box = LinkCrypto.b64url(try LinkCrypto.seal(l.key, l.linkId, "hello", hello))
        let body = json(["pub": LinkCrypto.b64url(kp.publicKey.x963Representation), "box": box])
        let r: (Int, Data)
        do { r = try await call("\(try base(qr.relay))/v1/pair/\(qr.pairId)", "POST", body: Data(body.utf8), type: "application/json") } catch Failure.gone { throw Failure.expired }
        if r.0 == 404 || r.0 == 409 { throw Failure.expired }
        guard (200..<300).contains(r.0) else { throw Failure.failed(r.0) }
        return Computer(linkId: l.linkId, token: l.token, key: LinkCrypto.b64url(l.key), relay: qr.relay, linkedAt: now)
    }

    func push(_ c: Computer, _ vaultJson: String) async throws {
        guard let key = LinkCrypto.unb64url(c.key) else { throw Failure.failed(0) }
        let r = try await call("\(try base(c.relay))/v1/link/\(c.linkId)/vault", "PUT", token: c.token, body: try LinkCrypto.seal(key, c.linkId, "vault", vaultJson))
        guard (200..<300).contains(r.0) else { throw Failure.failed(r.0) }
    }

    /// The web's changes after ackSeq, opened, in order. A change that won't open is skipped (and acknowledged).
    func pull(_ c: Computer) async throws -> ([String], Int) {
        let r = try await call("\(try base(c.relay))/v1/link/\(c.linkId)/ops?after=\(c.ackSeq)", "GET", token: c.token)
        guard r.0 == 200, let o = try JSONSerialization.jsonObject(with: r.1) as? [String: Any], let ops = o["ops"] as? [[String: Any]],
              let key = LinkCrypto.unb64url(c.key) else { throw Failure.failed(r.0) }
        var last = c.ackSeq
        var out: [String] = []
        for op in ops {
            guard let seq = (op["seq"] as? NSNumber)?.intValue, seq > c.ackSeq else { continue }
            last = max(last, seq)
            if let d = (op["data"] as? String).flatMap(LinkCrypto.unb64url), let t = try? LinkCrypto.open(key, c.linkId, "op", d) { out.append(t) }
        }
        return (out, last)
    }

    /// Drops changes the phone has applied.
    func ack(_ c: Computer, _ upto: Int) async throws {
        if upto > 0 { _ = try await call("\(try base(c.relay))/v1/link/\(c.linkId)/ops?upto=\(upto)", "DELETE", token: c.token) }
    }

    /// Wipes the link on the relay. The computer forgets the phone the next time it checks.
    func unlink(_ c: Computer) async throws {
        do { _ = try await call("\(try base(c.relay))/v1/link/\(c.linkId)", "DELETE", token: c.token) } catch Failure.gone {}
    }
}

/// What the phone sends to a linked computer, and how it applies the changes made there.
/// Same rules as relay/PROTOCOL.md, web/js/ops.js and the Android LinkSync; the phone stays the one source of truth.
enum LinkSync {
    static let COLLS: Set<String> = ["fuel", "records", "service", "checklist", "trips"]
    private static let VEHICLE_TEXT = ["nickname": 20, "plate": 13, "model": 20]
    private static let PROFILE_TEXT = ["name": 30, "city": 24, "country": 2]
    /// The only fields that leave for a linked computer, the same as Android (checked by LinkTest there). Everything
    /// else stays on the phone: Medical ID, contact details, documents, call alerts, saved places, parking, pairing,
    /// where the weather is read. A field added to the model later stays private until it is listed here.
    private static let STATE: Set<String> = ["v", "onboarded", "sample", "active"]
    private static let PROFILE: Set<String> = ["name", "city", "country", "avatar", "since"]
    private static let SETTINGS: Set<String> = ["theme", "accent", "sounds", "font", "bodyFont", "iconStyle", "icons", "progress", "rideChart"]
    private static let VEHICLE: Set<String> = ["id", "model", "nickname", "plate", "colour", "addedAt", "odo", "tripA", "tripB", "fuel", "fuelPrice",
        "service", "records", "checklist", "trips", "rideNo", "display"]

    private static func tree(_ s: AppState) -> [String: Any] { (try? JSONSerialization.jsonObject(with: Vault.encode(s)) as? [String: Any]) ?? [:] }

    /// The vault: only the listed fields of the app state, with the last op applied and who sent it.
    static func vault(_ s: AppState, _ ackSeq: Int, _ device: String, now: Int = nowMs()) -> String {
        let all = tree(s)
        var st = all.filter { STATE.contains($0.key) }
        var profile = (all["profile"] as? [String: Any] ?? [:]).filter { PROFILE.contains($0.key) }
        // The petrol rate needs the state ("Karnataka"), never the town the location gave.
        if let a = s.profile.fuelArea { profile["fuelArea"] = ["state": a.state] }
        st["profile"] = profile
        st["settings"] = (all["settings"] as? [String: Any] ?? [:]).filter { SETTINGS.contains($0.key) }
        st["vehicles"] = (all["vehicles"] as? [[String: Any]] ?? []).map { $0.filter { VEHICLE.contains($0.key) } }
        let out: [String: Any] = ["format": "waylink-sync", "v": 1, "state": st, "ackSeq": ackSeq, "device": device.take(60), "at": now]
        return String(decoding: (try? JSONSerialization.data(withJSONObject: out)) ?? Data(), as: UTF8.self)
    }

    /// Applies one op from the web. Anything unknown or invalid leaves the state as it was.
    static func apply(_ s: AppState, _ opJson: String) -> AppState {
        guard let op = try? JSONSerialization.jsonObject(with: Data(opJson.utf8)) as? [String: Any], let next = applyOne(tree(s), op, 0),
              let d = try? JSONSerialization.data(withJSONObject: next) else { return s }
        return Vault.normalise(Vault.decode(d))
    }

    private static func str(_ e: Any?) -> String? { e as? String }
    private static func num(_ e: Any?) -> Double? { (e is String || e is Bool) ? nil : (e as? NSNumber)?.doubleValue }

    private static func applyOne(_ st: [String: Any], _ op: [String: Any], _ depth: Int) -> [String: Any]? {
        guard let kind = str(op["op"]) else { return nil }
        if kind == "batch" {
            if depth > 0 { return nil }
            var cur = st; var any = false
            for o in (op["ops"] as? [Any] ?? []).prefix(50) { if let o = o as? [String: Any], let n = applyOne(cur, o, 1) { cur = n; any = true } }
            return any ? cur : nil
        }
        let vid = str(op["vid"])
        if kind == "patch" && vid == nil {
            guard let patch = op["patch"] as? [String: Any] else { return nil }
            var p = st["profile"] as? [String: Any] ?? [:]
            for (k, max) in PROFILE_TEXT { if let v = str(patch[k]) { p[k] = v.trimmed.take(max) } }
            if let c = str(patch["country"]), !Catalog.COUNTRIES.contains(where: { $0.code == c }) { return nil }
            var out = st; out["profile"] = p; return out
        }
        guard let vehicles = st["vehicles"] as? [[String: Any]], vehicles.contains(where: { str($0["id"]) == vid }) else { return nil }
        var changed = false
        var out: [[String: Any]] = []
        for v in vehicles {
            guard str(v["id"]) == vid else { out.append(v); continue }
            var nv = v
            switch kind {
            case "upsert", "delete":
                guard let coll = str(op["coll"]), COLLS.contains(coll) else { return nil }
                var list = v[coll] as? [[String: Any]] ?? []
                if kind == "delete" {
                    guard let id = str(op["itemId"]) else { return nil }
                    let n = list.count
                    list.removeAll { str($0["id"]) == id }
                    if list.count == n { return nil }
                } else {
                    guard let item = op["item"] as? [String: Any], let id = str(item["id"]), !id.isEmpty, id.count <= 64 else { return nil }
                    if let i = list.firstIndex(where: { str($0["id"]) == id }) { list[i] = list[i].merging(item) { $1 } } else { list.append(item) }
                }
                nv[coll] = list
            case "patch":
                guard let patch = op["patch"] as? [String: Any] else { return nil }
                for (k, max) in VEHICLE_TEXT { if let s = str(patch[k]) { nv[k] = s.trimmed.take(max) } }
                if let c = str(patch["colour"]), c.matches("^#[0-9A-Fa-f]{6}$") { nv["colour"] = c }
                if let f = num(patch["fuelPrice"]), f > 0, f < 100_000 { nv["fuelPrice"] = f }
                if let md = str(patch["model"]), !Catalog.MODELS.contains(where: { $0.id == md }) { nv["model"] = v["model"] ?? NSNull() }
            case "odo":
                guard let km = num(op["km"]), km >= 0, km < 10_000_000 else { return nil }
                nv["odo"] = (km * 10).rounded() / 10
            default: return nil
            }
            changed = true
            out.append(nv)
        }
        guard changed else { return nil }
        var r = st; r["vehicles"] = out; return r
    }
}
