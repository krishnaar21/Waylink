import Foundation

/// Petrol prices by Indian state, and which state a city is in. Copied from FUEL_PRICES and CITY_STATE in
/// web-v0/js/store.js (rates as of 2026-11-09). Pumps can differ by a rupee or two within a state.
public enum FuelPrices {
    public static let AS_OF = "2026-11-09"
    /// In the web app's order (dearest first).
    public static let STATE_LIST: [(String, Double)] = [
        ("Andhra Pradesh", 117.51),
        ("Telangana", 116.15),
        ("Kerala", 115.49),
        ("Madhya Pradesh", 114.54),
        ("West Bengal", 113.51),
        ("Bihar", 113.37),
        ("Rajasthan", 113.19),
        ("Maharashtra", 111.21),
        ("Karnataka", 110.82),
        ("Odisha", 108.97),
        ("Tamil Nadu", 107.76),
        ("Punjab", 105.56),
        ("Haryana", 102.97),
        ("Delhi", 102.12),
        ("Uttar Pradesh", 101.86),
        ("Chandigarh", 101.54),
        ("Uttarakhand", 99.54),
        ("Dadra and Nagar Haveli and Daman and Diu", 99.44),
        ("Arunachal Pradesh", 97.96),
        ("Andaman and Nicobar Islands", 88.66),
    ]
    public static let STATES: [String: Double] = Dictionary(uniqueKeysWithValues: STATE_LIST)
    static let CITY_LIST: [(String, String)] = [
        ("bengaluru", "Karnataka"),
        ("bangalore", "Karnataka"),
        ("mysuru", "Karnataka"),
        ("mysore", "Karnataka"),
        ("mangaluru", "Karnataka"),
        ("mangalore", "Karnataka"),
        ("hubballi", "Karnataka"),
        ("hubli", "Karnataka"),
        ("belagavi", "Karnataka"),
        ("mumbai", "Maharashtra"),
        ("pune", "Maharashtra"),
        ("nagpur", "Maharashtra"),
        ("nashik", "Maharashtra"),
        ("thane", "Maharashtra"),
        ("aurangabad", "Maharashtra"),
        ("chennai", "Tamil Nadu"),
        ("coimbatore", "Tamil Nadu"),
        ("madurai", "Tamil Nadu"),
        ("trichy", "Tamil Nadu"),
        ("tiruchirappalli", "Tamil Nadu"),
        ("salem", "Tamil Nadu"),
        ("hyderabad", "Telangana"),
        ("secunderabad", "Telangana"),
        ("warangal", "Telangana"),
        ("vijayawada", "Andhra Pradesh"),
        ("visakhapatnam", "Andhra Pradesh"),
        ("vizag", "Andhra Pradesh"),
        ("tirupati", "Andhra Pradesh"),
        ("guntur", "Andhra Pradesh"),
        ("amaravati", "Andhra Pradesh"),
        ("thiruvananthapuram", "Kerala"),
        ("trivandrum", "Kerala"),
        ("kochi", "Kerala"),
        ("cochin", "Kerala"),
        ("kozhikode", "Kerala"),
        ("calicut", "Kerala"),
        ("thrissur", "Kerala"),
        ("kolkata", "West Bengal"),
        ("calcutta", "West Bengal"),
        ("siliguri", "West Bengal"),
        ("durgapur", "West Bengal"),
        ("howrah", "West Bengal"),
        ("delhi", "Delhi"),
        ("new delhi", "Delhi"),
        ("gurugram", "Haryana"),
        ("gurgaon", "Haryana"),
        ("faridabad", "Haryana"),
        ("panipat", "Haryana"),
        ("ambala", "Haryana"),
        ("noida", "Uttar Pradesh"),
        ("lucknow", "Uttar Pradesh"),
        ("kanpur", "Uttar Pradesh"),
        ("ghaziabad", "Uttar Pradesh"),
        ("agra", "Uttar Pradesh"),
        ("varanasi", "Uttar Pradesh"),
        ("prayagraj", "Uttar Pradesh"),
        ("jaipur", "Rajasthan"),
        ("jodhpur", "Rajasthan"),
        ("udaipur", "Rajasthan"),
        ("kota", "Rajasthan"),
        ("ajmer", "Rajasthan"),
        ("patna", "Bihar"),
        ("gaya", "Bihar"),
        ("muzaffarpur", "Bihar"),
        ("bhopal", "Madhya Pradesh"),
        ("indore", "Madhya Pradesh"),
        ("gwalior", "Madhya Pradesh"),
        ("jabalpur", "Madhya Pradesh"),
        ("bhubaneswar", "Odisha"),
        ("cuttack", "Odisha"),
        ("rourkela", "Odisha"),
        ("puri", "Odisha"),
        ("chandigarh", "Chandigarh"),
        ("ludhiana", "Punjab"),
        ("amritsar", "Punjab"),
        ("jalandhar", "Punjab"),
        ("mohali", "Punjab"),
        ("patiala", "Punjab"),
        ("dehradun", "Uttarakhand"),
        ("haridwar", "Uttarakhand"),
        ("rishikesh", "Uttarakhand"),
        ("haldwani", "Uttarakhand"),
        ("daman", "Dadra and Nagar Haveli and Daman and Diu"),
        ("silvassa", "Dadra and Nagar Haveli and Daman and Diu"),
        ("itanagar", "Arunachal Pradesh"),
        ("port blair", "Andaman and Nicobar Islands"),
        ("sri vijaya puram", "Andaman and Nicobar Islands"),
    ]
    static let CITY_STATE: [String: String] = Dictionary(uniqueKeysWithValues: CITY_LIST)

    public struct Hit: Sendable { public let state, place: String; public let price: Double? }

    static func norm(_ t: String?) -> String { (t ?? "").lowercased().re("[^a-z ]", " ").re("\\s+", " ").trimmed }

    /// The state rate for the first of `places` that names a known city or state.
    public static func lookup(_ places: String?...) -> Hit? {
        for p in places {
            let n = norm(p)
            guard !n.isEmpty, let p else { continue }
            let st = STATE_LIST.first { norm($0.0) == n }?.0 ?? CITY_STATE[n]
                ?? CITY_LIST.first { " \(n) ".contains(" \($0.0) ") }?.1
                ?? STATE_LIST.first { " \(n) ".contains(" \(norm($0.0)) ") }?.0
            if let st { return Hit(state: st, place: p.trimmed, price: STATES[st]) }
        }
        return nil
    }
}

/// The price used for new fill-ups: yours if set, else your area's rate, else the country default.
public func fuelPriceOf(_ s: AppState) -> Double {
    s.vehicle.fuelPrice ?? (s.country.code == "IN" ? FuelPrices.lookup(s.profile.fuelArea?.state, s.profile.city)?.price : nil) ?? s.country.fuel
}
