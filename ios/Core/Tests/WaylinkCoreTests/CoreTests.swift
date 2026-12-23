import XCTest
@testable import WaylinkCore

/// Ports of the Android core tests (themselves ports of the web app's store tests), so all three apps agree.
final class CoreTests: XCTestCase {
    let sample = Sample.seed(freshState())
    let zone = TimeZone(identifier: "Asia/Kolkata")!
    func at(_ y: Int, _ mo: Int, _ d: Int, _ h: Int, _ mi: Int) -> Int { LocalDay(year: y, month: mo, day: d).atMs(h, mi, zone) }

    func testSampleGarageKeepsTwoBikesApart() {
        XCTAssertEqual(sample.vehicles.count, 2)
        XCTAssertEqual(vehicleTitle(sample), "Daily")
        XCTAssertEqual(sample.vehicle.odo, 12261)
        var tourer = sample; tourer.active = sample.vehicles[1].id
        XCTAssertEqual(modelName(tourer, tourer.model), "Dominar 400")
        XCTAssertEqual(tourer.vehicle.odo, 8420)
        XCTAssertNotEqual(sample.vehicle.trips.count, tourer.vehicle.trips.count)
        let rode = tourer.updateVehicle { $0.addDistance(10) }
        XCTAssertEqual(rode.vehicles[1].odo, 8430)
        XCTAssertEqual(rode.vehicles[0].odo, 12261)
    }

    func testFuelFullTankToFullTank() {
        let f = fuelStats(sample.vehicle)
        XCTAssertEqual(f.tanks.count, 6)
        XCTAssertLessThan(abs(f.avg! - 29.58), 0.05)
        XCTAssertLessThan(abs(f.litresLeft! - 9.13), 0.05)
        XCTAssertTrue(f.range! > 260 && f.range! < 280)
        XCTAssertEqual(f.bars, 4)
        XCTAssertFalse(f.onReserve)
        var v = sample.vehicle; v.odo = 12176 + 300
        XCTAssertTrue(fuelStats(v).onReserve)
    }

    func testTopUpRollsIntoNextFullTank() {
        var v = newVehicle()
        v.fuel = [FuelEntry(id: "a", ts: 1, odo: 1000, litres: 10, cost: 1, full: true), FuelEntry(id: "b", ts: 2, odo: 1150, litres: 3, cost: 1, full: false), FuelEntry(id: "c", ts: 3, odo: 1300, litres: 7, cost: 1, full: true)]
        let f = fuelStats(v)
        XCTAssertEqual(f.tanks.count, 1)
        XCTAssertEqual(f.tanks[0].kmpl, 30)
    }

    func testLogbookStatuses() {
        let v = sample.vehicle
        func by(_ k: String) -> ServiceStatus { serviceStatus(v.odo, v.service.first { $0.kind == k }!) }
        XCTAssertEqual(by("chain").status, .OVERDUE)
        XCTAssertEqual(Int(by("chain").overdueKm.rounded()), 106)
        XCTAssertEqual(by("brakes").status, .SOON)
        XCTAssertTrue(by("brakes").byTime)
        XCTAssertEqual(by("oil").status, .OK)
        XCTAssertEqual(by("oil").remKm, 613)
        let verdict = verdictOf(sortedService(v))
        XCTAssertEqual(verdict.word, "Needs care")
        XCTAssertEqual(verdict.line, "One job is overdue.")
    }

    func testMilestones() {
        var it = freshState().vehicle.service.first { $0.milestone }!
        XCTAssertEqual(it.targetKm, 500)
        it = it.markDone(0); XCTAssertEqual(it.targetKm, 5000)
        it = it.markDone(0); XCTAssertEqual(it.targetKm, 10000)
        it = it.markDone(10020); XCTAssertEqual(it.targetKm, 15020)
    }

    /// A backup can come from anyone: its picture paths may only name Waylink's own pictures.
    func testBackupCannotPointAtOtherFiles() throws {
        func back(_ p: String) throws -> AppState {
            var s = sample
            s.profile.photo = p
            s.vehicles = s.vehicles.map { var v = $0; v.photo = p; v.photoSrc = p; v.parking = Parking(lat: 1, lng: 2, ts: 3, photo: p); return v }
            return try Vault.import(Vault.export(s))
        }
        for bad in ["/etc/passwd", "../waylink-state.json", "../glove/bike-1.jpg", "bike-1.jpg/..", "..", "sticker-1.png.exe", ""] {
            let s = try back(bad)
            XCTAssertNil(s.profile.photo, bad); XCTAssertNil(s.vehicles[0].photo, bad)
            XCTAssertNil(s.vehicles[0].photoSrc, bad); XCTAssertNil(s.vehicles[0].parking?.photo, bad)
        }
        XCTAssertEqual(try back("sticker-1700000000000.png").vehicles[0].photo, "sticker-1700000000000.png")
    }

    func testBackupsRoundTrip() throws {
        let s = sample.updateVehicle(sample.vehicles[0].id) { var v = $0; v.bike = PairedBike(id: "dev1", name: "Cluster"); return v }
        let back = try Vault.import(Vault.export(s))
        XCTAssertEqual(back.vehicles.count, 2)
        XCTAssertEqual(back.profile.name, "Arjun")
        XCTAssertNil(back.vehicles[0].bike.id)
        XCTAssertTrue(back.onboarded)
        XCTAssertEqual(back.vehicles[0].fuel, s.vehicles[0].fuel)
        for bad in ["", "not json", "{\"hello\":1}", "{\"format\":\"kickstart-vault\",\"data\":null}", "[]"] {
            XCTAssertThrowsError(try Vault.import(Data(bad.utf8)))
        }
    }

    func testReadsWebBackup() throws {
        let web = """
        {"format":"waylink-vault","version":2,"exported":"2026-11-13T03:00:00.000Z","data":{"v":2,"onboarded":true,"sample":false,
        "profile":{"name":"Krishna","country":"IN","avatar":"a4","licenceExpiry":null,"fuelArea":{"state":"Karnataka"}},
        "settings":{"theme":"amoled","accent":"rust","font":"system","wineV1":true},
        "alerts":{"missed":[],"wa":[],"sent":0,"log":[]},
        "vehicles":[{"id":"v1","model":"n250","nickname":"","plate":"KA 01 AB 1234","colour":"#1F3A5F","photo":null,"addedAt":1,"odo":4321.5,
          "tripA":{"km":12.34,"since":1},"tripB":{"km":0,"since":1},"fuel":[{"id":"f","ts":1,"odo":4000,"litres":10,"cost":1029,"full":true}],
          "fuelPrice":null,"service":[{"id":"s","kind":"chain","name":"Chain clean & lube","icon":"chain","everyKm":500,"everyDays":0,"lastKm":4000,"lastDate":1}],
          "records":[],"checklist":[],"trips":[{"id":"t","n":1,"start":1,"end":2,"km":5.5,"sec":600,"top":60,"avg":33,"title":"Ride","pts":[[12.9,77.5,1]]}],
          "rideNo":1,"parking":null,"bike":{"id":null,"name":null}}],"active":"v1"}}
        """
        let s = try Vault.import(Data(web.utf8))
        XCTAssertEqual(s.profile.name, "Krishna")
        XCTAssertEqual(s.settings.theme, "amoled")
        XCTAssertEqual(s.vehicle.odo, 4321.5)
        XCTAssertEqual(s.model.name, "Pulsar N250 / F250")
        XCTAssertEqual(s.vehicle.trips.count, 1)
        XCTAssertEqual(s.profile.fuelArea?.state, "Karnataka")
    }

    func testNumbersReadLikeTheWebApp() {
        let f = Fmt("en-IN")
        XCTAssertEqual(f.short(199999.9), "1.99 L")
        XCTAssertEqual(f.short(45280), "45.2K")
        XCTAssertEqual(f.short(9999.9), "9,999")
        XCTAssertEqual(f.short(12345678), "1.23 Cr")
        XCTAssertEqual(f.short(0), "0")
        XCTAssertEqual(f.short(nil), "—")
        XCTAssertEqual(f.tripv(9999.9), "9,999")
        XCTAssertEqual(f.tripv(12.34), "12.3")
        XCTAssertEqual(f.num(12261), "12,261")
        XCTAssertEqual(f.num(100000), "1,00,000")
        XCTAssertEqual(f.big(199999.9), "1.99L")
        XCTAssertEqual(f.big(41520), "41,520")
        XCTAssertEqual(f.short(12261), "12.2K")
        XCTAssertEqual(Fmt("en-GB").short(1999999), "1.99M")
        XCTAssertEqual(Fmt("en-GB").num(1e6), "1,000,000")
        XCTAssertEqual(f.num(2.5, 0), "3")
        XCTAssertEqual(f.num(12.345, 1), "12.3")
    }

    func testWeekStartsMonday() {
        XCTAssertEqual(weekStart(at(2026, 11, 13, 9, 0), zone), at(2026, 11, 9, 0, 0))
    }

    func testLogbookWording() {
        let f = Fmt("en-IN")
        let now = at(2026, 11, 13, 9, 0)
        var chain = ServiceItem(kind: "chain", name: "Chain", everyKm: 500, lastKm: 11_655, lastDate: now - 20 * DAY_MS)
        XCTAssertEqual(everyText(chain, f), "every 500 km")
        var c2 = chain; c2.everyKm = 3000; c2.everyDays = 182
        XCTAssertEqual(everyText(c2, f), "every 3,000 km or 6 months")
        var c3 = chain; c3.everyKm = 0; c3.everyDays = 14
        XCTAssertEqual(everyText(c3, f), "every 2 weeks")
        var c4 = chain; c4.milestone = true; c4.targetKm = 15000
        XCTAssertEqual(everyText(c4, f), "next at 15,000 km")
        let over = serviceStatus(12_261, chain, now: now)
        XCTAssertEqual(rowValue(over, f).v, "106"); XCTAssertEqual(rowValue(over, f).u, "km overdue")
        XCTAssertEqual(dueSentence(over, f, zone), "Overdue by 106 km. Do it on your next stop.")
        chain.lastDate = now - 20 * DAY_MS
        XCTAssertEqual(dueSentence(serviceStatus(11_700, chain, now: now), f, zone), "Due in 455 km, at 12,155\u{00A0}km.")
        XCTAssertEqual(dShort(at(2026, 7, 16, 9, 0), zone), "16 Jul")
        XCTAssertEqual(dMed(at(2026, 9, 25, 9, 0), zone), "Fri, 25 Sept")
        XCTAssertEqual(dFull(at(2035, 3, 14, 9, 0), zone), "14 Mar 2035")
    }

    func testRidesSaveChartAndExport() {
        let now = at(2026, 11, 13, 19, 2)
        XCTAssertEqual(dur(24 * 60), "24 min")
        XCTAssertEqual(dur(81 * 60), "1 h 21")
        XCTAssertEqual(clock(247), "4:07")
        XCTAssertEqual(tShort(now, zone), "7:02 pm")
        var v = newVehicle(odo: 100)
        v = v.addRide(start: now - 1_440_000, end: now, km: 10.004, top: 62, pts: [[12.9, 77.5, Double(now)], [12.95, 77.55, Double(now)]], zone: zone)
        XCTAssertEqual(v.trips.first?.n, 1)
        XCTAssertEqual(v.trips.first?.title, "Evening ride")
        XCTAssertEqual(v.odo, 110)
        XCTAssertTrue(toGPX(v.trips[0]).contains("<trkpt lat=\"12.900000\" lon=\"77.500000\">"))
        let ch = rideCharts(v.trips, now: now, zone: zone)
        XCTAssertFalse(ch.demo)
        XCTAssertEqual(ch.weeks.count, 12)
        XCTAssertTrue(ch.weeks.last!.contains { $0.today && $0.km == 10 && $0.band == 1 })
        XCTAssertEqual(ch.nice, 20)
        XCTAssertTrue(rideCharts([], now: now, zone: zone).demo)
    }

    func testProtocolFrames() {
        let f = ClusterProtocol.tbtFrame(74, 350, 5200, etaHour: 6, etaMinute: 42, isAm: false, streetText: "MG Road")
        XCTAssertEqual(f.count, 48)
        XCTAssertEqual(f[1], 74)
        XCTAssertEqual(f[4], 94); XCTAssertEqual(f[5], 1) // 350 m: low byte, high byte
        XCTAssertEqual(f[14], 7)
        XCTAssertEqual(f[47], UInt8(f[0..<47].reduce(0) { ($0 + Int($1)) & 0xff }))
        XCTAssertEqual(ClusterProtocol.tbtFrame(73, 50, 100)[1], 73 + 32, "blinks under 100 m")
        XCTAssertEqual(ClusterProtocol.generalV2(80).count, 89)
        XCTAssertEqual(ClusterProtocol.missedCall("Rohan", number: "+91 98450").count, 63)
        XCTAssertEqual(ClusterProtocol.whatsAppAlert("Priya")[0], 2)
        XCTAssertEqual(ClusterProtocol.smsAlert("Priya")[0], 1)
    }

    func testSearchAnswers() {
        let r = Finder.search(sample, "when is my next service")
        XCTAssertEqual(r.first?.name, "Answer")
        XCTAssertTrue(r.first!.hits[0].title.hasPrefix("Next up"))
        XCTAssertFalse(Finder.search(sample, "fuel").isEmpty)
    }

    func testStickerFillsHoles() {
        let w = 120, h = 80
        var px = [UInt32](repeating: 0xFF00_00FF, count: w * h)
        var mask = [Float](repeating: 0, count: w * h)
        for y in 20..<60 { for x in 30..<90 { mask[y * w + x] = 1; px[y * w + x] = 0xFFFF_0000 } }
        let s = Sticker.make(Sticker.Img(w: w, h: h, px: px), mask)
        XCTAssertNotNil(s)
        XCTAssertEqual(s!.px[0] >> 24, 0)
    }

    func testEdgeScenarioBuilds() {
        let e = scenarioState("edge", sample)
        XCTAssertEqual(e.vehicles.count, 3)
        XCTAssertEqual(e.vehicle.trips.count, 420)
        XCTAssertEqual(scenarioState("empty", sample).profile.name, "")
    }
}
