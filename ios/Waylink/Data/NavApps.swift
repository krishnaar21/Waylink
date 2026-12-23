import Foundation
import UIKit
import WaylinkCore

/// Opens a maps app for directions or a search: Google Maps when it's installed (and the rider picked it), else
/// Apple Maps. iPhone apps can't read another app's turn cards, so the maps app guides on its own screen.
enum NavApps {
    static var hasGoogleMaps: Bool { UIApplication.shared.canOpenURL(URL(string: "comgooglemaps://")!) }
    static var hasWaze: Bool { UIApplication.shared.canOpenURL(URL(string: "waze://")!) }

    private static func open(_ urls: [String]) -> Bool {
        for s in urls {
            guard let u = URL(string: s) else { continue }
            if s.hasPrefix("https://") || s.hasPrefix("maps://") || UIApplication.shared.canOpenURL(u) {
                UIApplication.shared.open(u)
                return true
            }
        }
        return false
    }

    private static func enc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "" }

    /// A search around where the phone is ("petrol pump").
    static func search(_ src: NavSource, _ what: String) -> Bool {
        var tries: [String] = []
        if src.key == "waze" { tries.append("waze://?q=\(enc(what))") }
        if src.key != "waze" { tries.append("comgooglemaps://?q=\(enc(what))") }
        tries.append("maps://?q=\(enc(what))")
        return open(tries)
    }

    /// Where to. With [lat]/[lng] navigation starts straight away; with only typed words it opens the maps app's search.
    /// The phone's last known spot is within ~150 m of [lat, lng]: maps apps can't route there and say so unhelpfully.
    @MainActor static func alreadyThere(_ lat: Double?, _ lng: Double?) -> Bool {
        guard let lat, let lng, let l = Location.shared.lastLocation, -l.timestamp.timeIntervalSinceNow < 300 else { return false }
        return TurnShape.meters((lat, lng), (l.coordinate.latitude, l.coordinate.longitude)) < 150
    }

    static func go(_ src: NavSource, _ query: String, _ lat: Double? = nil, _ lng: Double? = nil, near: (Double, Double)? = nil) -> Bool {
        guard let lat, let lng else { return find(src, query, near: near) }
        let at = "\(lat),\(lng)"
        var tries: [String] = []
        switch src.key {
        case "waze": tries.append("waze://?ll=\(at)&navigate=yes")
        case "waylink", "gmaps": tries.append("comgooglemaps://?daddr=\(at)&directionsmode=driving")
        default: break
        }
        tries.append("maps://?daddr=\(at)&dirflg=d")
        tries.append("https://www.google.com/maps/dir/?api=1&destination=\(at)&travelmode=two-wheeler&dir_action=navigate")
        return open(tries)
    }

    /// The maps app's own search for [query], around [near] when known: the rider picks a result and starts there.
    static func find(_ src: NavSource, _ query: String, near: (Double, Double)? = nil) -> Bool {
        if GeoLink.isLink(query) { return openLink(query.trimmed) }
        let q = query.trimmed.take(120)
        guard !q.isEmpty else { return false }
        let at = near.map { String(format: "&center=%.4f,%.4f", $0.0, $0.1) } ?? ""
        let sll = near.map { String(format: "&sll=%.4f,%.4f", $0.0, $0.1) } ?? ""
        var tries: [String] = []
        if src.key == "waze" { tries.append("waze://?q=\(enc(q))") } else { tries.append("comgooglemaps://?q=\(enc(q))\(at)") }
        tries.append("maps://?q=\(enc(q))\(sll)")
        return open(tries)
    }

    /// Opens a pasted map link in Google Maps (or Safari), where the rider taps Start.
    static func openLink(_ url: String) -> Bool {
        guard url.hasPrefix("https://") || url.lowercased().hasPrefix("geo:") else { return false }
        if url.lowercased().hasPrefix("geo:"), let p = GeoLink.parse(url) { return open(["maps://?daddr=\(p.0),\(p.1)"]) }
        return open([url])
    }

    /// The phone dialer for a number.
    static func dial(_ n: String) {
        let d = n.filter { $0.isNumber || $0 == "+" }
        if let u = URL(string: "tel:\(d)") { UIApplication.shared.open(u) }
    }
}
