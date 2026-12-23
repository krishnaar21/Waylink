import Foundation

/// Weather for the ride from Open-Meteo (free, no key), as on the web and Android apps. Only the rider's city name
/// (or a location rounded to about 1 km) is sent; nothing else leaves the phone.
enum Weather {
    struct Hour: Equatable { let ts: Int; let temp: Double?; let rain: Int; let code: Int; let day: Bool }
    struct Data: Equatable { let place: String; let ts: Int; let temp: Double; let feels: Double; let code: Int; let wind: Double; let day: Bool; let hours: [Hour] }

    enum State: Equatable {
        case idle, need
        case loading(Data?)
        case ready(Data)
        case error(String)
        var data: Data? { if case .ready(let d) = self { return d }; return nil }
    }

    /// WMO weather code → label and icon name, same mapping as web-v0/js/store.js wmo().
    static func wmo(_ code: Int, day: Bool = true) -> (String, String) {
        switch code {
        case 0: return (day ? "Clear" : "Clear night", day ? "wxSun" : "wxMoon")
        case 1...2: return ("Partly cloudy", day ? "wxPart" : "wxPartNight")
        case 3: return ("Overcast", "wxCloud")
        case 45, 48: return ("Fog", "wxFog")
        case 51...57: return ("Drizzle", "wxDrizzle")
        case 61...67, 80...82: return ((code >= 65 || code == 82) ? "Heavy rain" : "Rain", "wxRain")
        case 71...77, 85, 86: return ("Snow", "wxSnow")
        case 95...99: return ("Thunderstorm", "wxStorm")
        default: return ("Cloudy", "wxCloud")
        }
    }

    private static let query = "&timeformat=unixtime&forecast_hours=13&current=temperature_2m,apparent_temperature,weather_code,wind_speed_10m,is_day&hourly=temperature_2m,precipitation_probability,weather_code,is_day"

    static func fetch(_ city: String) async -> State {
        do {
            let q = city.trimmingCharacters(in: .whitespaces).addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
            let geo = try await getJSON("https://geocoding-api.open-meteo.com/v1/search?count=1&language=en&format=json&name=\(q)")
            guard let res = (geo["results"] as? [[String: Any]])?.first, let lat = res["latitude"] as? Double, let lon = res["longitude"] as? Double else {
                return .error("Couldn’t find \(city).")
            }
            let j = try await getJSON("https://api.open-meteo.com/v1/forecast?latitude=\(lat)&longitude=\(lon)" + query)
            return .ready(try parse(j, place: res["name"] as? String ?? city))
        } catch { return .error("Couldn’t reach the weather service.") }
    }

    /// Weather at a location fix, from "Use my location". Coordinates are rounded to about 1 km before they're sent.
    static func fetchAt(_ lat: Double, _ lon: Double, place: String) async -> State {
        do {
            let la = (lat * 100).rounded() / 100, lo = (lon * 100).rounded() / 100
            let j = try await getJSON("https://api.open-meteo.com/v1/forecast?latitude=\(la)&longitude=\(lo)" + query)
            return .ready(try parse(j, place: place.isEmpty ? "Near you" : place))
        } catch { return .error("Couldn’t reach the weather service.") }
    }

    struct Bad: Error {}

    static func parse(_ j: [String: Any], place: String, now: Int = Int(Date().timeIntervalSince1970 * 1000)) throws -> Data {
        guard let cur = j["current"] as? [String: Any], let temp = num(cur["temperature_2m"]) else { throw Bad() }
        var hours: [Hour] = []
        if let h = j["hourly"] as? [String: Any], let time = h["time"] as? [Any] {
            let temps = h["temperature_2m"] as? [Any] ?? [], rain = h["precipitation_probability"] as? [Any] ?? []
            let codes = h["weather_code"] as? [Any] ?? [], days = h["is_day"] as? [Any] ?? []
            for (i, t) in time.enumerated() {
                guard let s = num(t) else { continue }
                let ts = Int(s) * 1000
                if ts < now - 3_600_000 { continue }
                hours.append(Hour(ts: ts, temp: i < temps.count ? num(temps[i]) : nil, rain: Int(i < rain.count ? num(rain[i]) ?? 0 : 0),
                                  code: Int(i < codes.count ? num(codes[i]) ?? 0 : 0), day: (i < days.count ? num(days[i]) ?? 1 : 1) != 0))
            }
        }
        return Data(place: place, ts: now, temp: temp, feels: num(cur["apparent_temperature"]) ?? temp, code: Int(num(cur["weather_code"]) ?? 0),
                    wind: num(cur["wind_speed_10m"]) ?? 0, day: (num(cur["is_day"]) ?? 1) != 0, hours: Array(hours.prefix(12)))
    }

    private static func num(_ a: Any?) -> Double? { (a as? NSNumber)?.doubleValue }

    static func getJSON(_ url: String) async throws -> [String: Any] {
        guard let u = URL(string: url) else { throw Bad() }
        var r = URLRequest(url: u, timeoutInterval: 8)
        r.setValue("Waylink-iOS", forHTTPHeaderField: "User-Agent")
        r.setValue("application/json", forHTTPHeaderField: "Accept")
        let (d, resp) = try await URLSession.shared.data(for: r)
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw Bad() }
        guard let j = try JSONSerialization.jsonObject(with: d) as? [String: Any] else { throw Bad() }
        return j
    }

    /// A line of riding advice for the next hours (web store.js rideHint).
    static func rideHint(_ w: Data) -> String {
        guard !w.hours.isEmpty else { return "" }
        let wetCodes: Set<Int> = [61, 63, 65, 80, 81, 82, 95, 96, 99]
        let wet = w.hours.first { $0.rain >= 50 || wetCodes.contains($0.code) }
        func fmt(_ ts: Int) -> String {
            let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "h a"
            return f.string(from: Date(timeIntervalSince1970: Double(ts) / 1000)).lowercased()
        }
        if (95...99).contains(w.code) { return "Thunderstorm now. Wait it out if you can." }
        if (61...82).contains(w.code) { return "Raining now. Roads are slippery; leave more gap." }
        if let wet {
            return wet == w.hours[0] ? "Rain likely soon (\(wet.rain)%). Pack a rain liner." : "Rain likely around \(fmt(wet.ts)) (\(wet.rain)%). Pack a rain liner."
        }
        if w.code == 45 || w.code == 48 { return "Fog about. Lights on, speed down." }
        if w.wind >= 35 { return "Gusty at \(Int(w.wind.rounded())) km/h. Hold the line on open roads." }
        if w.temp >= 36 { return "Hot out. Carry water and take breaks." }
        let mx = w.hours.map(\.rain).max() ?? 0
        return mx < 20 ? "Dry for the next 12 hours. Good riding weather." : "Low chance of rain (\(mx)%) through the day."
    }
}
