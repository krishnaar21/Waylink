import Foundation

/// Country settings: currency, fuel price fallback and emergency numbers. Mirrors COUNTRIES in web-v0/js/store.js.
public struct Country: Sendable, Hashable {
    public let code, name, dial, sos, amb, police, rsa, cur, curCode: String
    public let fuel: Double
    public let locale: String
    /// Pulsars are sold as "Rouser" here.
    public let rouser: Bool
    init(_ code: String, _ name: String, _ dial: String, _ sos: String, _ amb: String, _ police: String, _ rsa: String, _ cur: String, _ curCode: String, _ fuel: Double, _ locale: String, rouser: Bool = false) {
        self.code = code; self.name = name; self.dial = dial; self.sos = sos; self.amb = amb; self.police = police; self.rsa = rsa
        self.cur = cur; self.curCode = curCode; self.fuel = fuel; self.locale = locale; self.rouser = rouser
    }
}

/// What a bike's Bluetooth display does, as Bajaj states it. `since` is the first model year with it.
public struct Connect: Sendable, Hashable {
    public let since: Int
    public let turns, calls, sms: Bool
    public let music: Bool
    public let button: String
    public let source: String
    init(_ since: Int, turns: Bool, calls: Bool, sms: Bool, music: Bool = false, button: String = "Mode (M) button", source: String) {
        self.since = since; self.turns = turns; self.calls = calls; self.sms = sms; self.music = music; self.button = button; self.source = source
    }
}

/// A supported bike. Mirrors MODELS in web-v0/js/store.js.
public struct BikeModel: Sendable, Hashable {
    public let id, name, series, engine: String
    public let tank, reserve: Double
    public let psi: [Int]
    public let tyres: [String]
    public let oil, coolant, chain, plug: String
    public let liquid: Bool
    public let connect: Connect?
    init(_ id: String, _ name: String, _ series: String, _ engine: String, _ tank: Double, _ reserve: Double, _ psi: [Int], _ tyres: [String], _ oil: String, _ coolant: String, _ chain: String, _ plug: String, _ liquid: Bool, _ connect: Connect? = nil) {
        self.id = id; self.name = name; self.series = series; self.engine = engine; self.tank = tank; self.reserve = reserve; self.psi = psi
        self.tyres = tyres; self.oil = oil; self.coolant = coolant; self.chain = chain; self.plug = plug; self.liquid = liquid; self.connect = connect
    }
}

public struct BodyColour: Sendable, Hashable { public let hex: String; public let name: String }

public enum Catalog {
    public static let COUNTRIES: [Country] = [
        Country("IN", "India", "+91", "112", "108", "100", "1033", "₹", "INR", 102.9, "en-IN"),
        Country("CO", "Colombia", "+57", "123", "132", "112", "#767", "$", "COP", 4150.0, "es-CO", rouser: true),
        Country("MX", "Mexico", "+52", "911", "065", "911", "078", "$", "MXN", 24.5, "es-MX", rouser: true),
        Country("AR", "Argentina", "+54", "911", "107", "911", "0800-888-2677", "$", "ARS", 1180.0, "es-AR", rouser: true),
        Country("PE", "Peru", "+51", "911", "106", "105", "110", "S/", "PEN", 4.8, "es-PE", rouser: true),
        Country("BR", "Brazil", "+55", "190", "192", "190", "191", "R$", "BRL", 6.2, "pt-BR"),
        Country("PH", "Philippines", "+63", "911", "143", "117", "911", "₱", "PHP", 65.5, "en-PH"),
        Country("TR", "Turkey", "+90", "112", "112", "112", "112", "₺", "TRY", 44.0, "tr-TR"),
        Country("EG", "Egypt", "+20", "122", "123", "122", "126", "E£", "EGP", 15.0, "en-EG"),
        Country("ZA", "South Africa", "+27", "112", "10177", "10111", "112", "R", "ZAR", 24.2, "en-ZA"),
        Country("NP", "Nepal", "+977", "100", "102", "100", "103", "Rs", "NPR", 175.0, "en-NP"),
        Country("BD", "Bangladesh", "+880", "999", "999", "999", "999", "৳", "BDT", 125.0, "en-BD"),
        Country("GB", "United Kingdom / EU", "+44", "999", "999", "112", "112", "£", "GBP", 1.45, "en-GB"),
    ]

    public static let MODELS: [BikeModel] = [
        BikeModel("ns200", "Pulsar NS200", "NS Series", "199.5cc triple spark, liquid-cooled · 24.5 PS / 18.7 Nm", 12.0, 2.4, [28, 28, 32, 36], ["100/80-17", "130/70-17"], "10W-50 semi/fully synthetic · 1200 ml", "Ready-mix glycol · 1000 ml", "25–35 mm slack", "Champion RG4HC + RG6HCC ×2", true, Connect(2024, turns: true, calls: true, sms: true, source: "Bajaj 2024 NS launch and NS200 owner’s manual")),
        BikeModel("rs200", "Pulsar RS200", "NS Series", "199.5cc triple spark, liquid-cooled · 24.5 PS / 18.7 Nm", 13.0, 2.5, [28, 28, 32, 36], ["100/80-17", "130/70-17"], "10W-50 semi/fully synthetic · 1200 ml", "Ready-mix glycol · 1000 ml", "25–35 mm slack", "Champion RG4HC + RG6HCC ×2", true, Connect(2025, turns: true, calls: true, sms: true, source: "Bajaj 2025 RS200 launch")),
        BikeModel("ns400z", "Pulsar NS400Z", "NS Series", "373.3cc DOHC, liquid-cooled · 40 PS / 35 Nm", 12.0, 2.0, [29, 29, 33, 37], ["110/70-17", "140/70-17"], "10W-50 fully synthetic · 1700 ml", "Glycol · 1200 ml", "20–30 mm slack", "Bosch VR5NEU", true, Connect(2024, turns: true, calls: true, sms: true, music: true, button: "4-way switch", source: "Bajaj NS400Z launch")),
        BikeModel("ns160", "Pulsar NS160", "NS Series", "160.3cc twin spark, oil-cooled · 17.2 PS / 14.6 Nm", 12.0, 2.4, [28, 28, 32, 36], ["100/80-17", "130/70-17"], "10W-40 / 20W-50 · 1150 ml", "Oil cooler", "25–35 mm slack", "Champion PRG6C", false, Connect(2024, turns: true, calls: true, sms: true, source: "Bajaj 2024 NS launch and press release")),
        BikeModel("ns125", "Pulsar NS125", "NS Series", "124.45cc DTS-i · 12 PS / 11 Nm", 12.0, 2.0, [25, 25, 28, 32], ["80/100-17", "100/90-17"], "20W-50 4T · 1000 ml", "Air-cooled", "25–35 mm slack", "Champion RG4HC", false),
        BikeModel("n250", "Pulsar N250 / F250", "N Series", "249.07cc twin spark, oil-cooled · 24.5 PS / 21.5 Nm", 14.0, 2.5, [28, 28, 32, 36], ["110/70-17", "140/70-17"], "10W-50 semi-synthetic · 1300 ml", "Oil cooler", "25–35 mm slack", "Champion PRG6C", false, Connect(2024, turns: true, calls: true, sms: true, source: "BikeDekho, 2024 N250 features")),
        BikeModel("n160", "Pulsar N160 / N150", "N Series", "164.82cc DTS-i, oil-cooled · 16 PS / 14.65 Nm", 14.0, 2.5, [25, 25, 28, 32], ["100/80-17", "130/70-17"], "10W-40 semi-synthetic · 1200 ml", "Oil cooler", "25–35 mm slack", "Champion RG4HC", false, Connect(2024, turns: false, calls: true, sms: true, source: "Bajaj 2024 N-series release")),
        BikeModel("pulsar150", "Pulsar 150 / 125", "Classic Series", "149.5cc twin spark DTS-i · 14 PS / 13.25 Nm", 11.5, 2.0, [25, 25, 28, 32], ["80/100-17", "100/90-17"], "20W-50 4T · 1000 ml", "Air-cooled", "25–35 mm slack", "Champion RG4HC", false, Connect(2024, turns: false, calls: true, sms: true, source: "BikeAdvice, 2024 Pulsar 150")),
        BikeModel("pulsar220f", "Pulsar 220F", "Classic Series", "220cc DTS-i, oil-cooled · 20.4 PS / 18.5 Nm", 15.0, 3.2, [28, 28, 32, 36], ["90/90-17", "120/80-17"], "20W-50 semi-synthetic · 1150 ml", "Oil cooler", "25–35 mm slack", "Champion RG4HC", false, Connect(2024, turns: false, calls: true, sms: true, source: "AckoDrive, 2024 Pulsar 220F")),
        BikeModel("dominar400", "Dominar 400", "Dominar Series", "373.3cc DOHC, liquid-cooled · 40 PS / 35 Nm", 13.0, 2.5, [29, 29, 33, 36], ["110/70-17", "150/60-17"], "10W-50 fully synthetic · 1700 ml", "Glycol · 1200 ml", "20–30 mm slack", "Bosch VR5NEU", true),
        BikeModel("dominar250", "Dominar 250", "Dominar Series", "248.77cc DOHC, liquid-cooled · 27 PS / 23.5 Nm", 13.0, 2.5, [29, 29, 33, 36], ["100/80-17", "130/70-17"], "10W-50 semi-synthetic · 1500 ml", "Glycol · 1100 ml", "20–30 mm slack", "Champion RG4HC", true),
    ]

    /// Body colours offered for a vehicle: hex and name.
    public static let COLOURS: [BodyColour] = [
        .init(hex: "#B3261E", name: "Racing red"), .init(hex: "#1F3A5F", name: "Midnight blue"), .init(hex: "#2F4F3E", name: "Forest green"),
        .init(hex: "#E9E6DF", name: "Pearl white"), .init(hex: "#2A2A2A", name: "Graphite black"), .init(hex: "#C9822B", name: "Copper"),
        .init(hex: "#5B6470", name: "Slate grey"),
    ]

    public static let BLOOD_GROUPS = ["", "A+", "A−", "B+", "B−", "AB+", "AB−", "O+", "O−"]

    public static func country(_ code: String?) -> Country { COUNTRIES.first { $0.code == code } ?? COUNTRIES[0] }
    public static func model(_ id: String?) -> BikeModel { MODELS.first { $0.id == id } ?? MODELS[0] }
}

public extension AppState {
    /// The vehicle being ridden now.
    var vehicle: Vehicle { vehicles.first { $0.id == active } ?? vehicles[0] }
    var country: Country { Catalog.country(profile.country) }
    var model: BikeModel { Catalog.model(vehicle.model) }

    func updateVehicle(_ id: String? = nil, _ f: (Vehicle) -> Vehicle) -> AppState {
        let target = id ?? vehicle.id
        var s = self
        s.vehicles = vehicles.map { $0.id == target ? f($0) : $0 }
        return s
    }
}

/// Ready-made auto-replies; the rider can write their own.
public let AUTO_REPLIES = [
    "Riding right now. I’ll get back to you soon.",
    "On the bike. Will call you when I stop.",
    "Can’t talk, I’m riding. Text if it’s urgent.",
]
