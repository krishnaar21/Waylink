import CoreBluetooth
import Foundation
import WaylinkCore

/// What the bike link is doing (web link.state): idle, looking for bikes, linking, linked, or retrying after a drop.
enum LinkState { case idle, scanning, connecting, connected, reconnecting }

/// A bike seen while scanning: its Bluetooth id (CoreBluetooth's peripheral identifier), name and signal.
struct FoundBike: Equatable, Identifiable { let address: String; let name: String; let rssi: Int; var id: String { address } }

/// The real Bluetooth link to the OTC cluster, the same as the Android BikeLink (after web-v0/js/link.js):
/// scan, connect, find the cluster's service, then one write at a time from a queue. Handlebar buttons come by
/// notification, or a read every 0.7 s when the cluster has none. A drop the rider didn't ask for retries after 4 s, then every 15 s.
final class BikeLink: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    private let onState: (LinkState, String?) -> Void
    private let onLog: (String) -> Void
    private let onFound: ([FoundBike]) -> Void
    private let onButton: (String) -> Void

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var chars: [String: CBCharacteristic] = [:]
    private var userDisconnect = false
    private var address: String?
    private(set) var deviceName = "Bike cluster"
    private(set) var state = LinkState.idle
    /// Something to do once Bluetooth has powered on (CoreBluetooth starts unknown).
    private var whenOn: (() -> Void)?

    static let SCAN_S = 15.0, RECONNECT_S = 4.0, SCAN_PAUSE_S = 15.0
    /// How long one search for the bike lasts when no ride is on (Krishna, 12-13: the app kept searching whenever
    /// Bluetooth was on). After that it stops until the next app launch or a tap on Reconnect.
    static let SEARCH_S = 10.0
    /// True while a ride is being recorded or navigated: then a drop retries until the bike answers again.
    var keepAlive: () -> Bool = { false }
    private var giveUpAt = Date.distantPast
    private static let KEYS: [(String, String)] = [
        ("tbt", ClusterProtocol.Uuid.TBT), ("general", ClusterProtocol.Uuid.GENERAL), ("missedCall", ClusterProtocol.Uuid.MISSED_CALL),
        ("alerts", ClusterProtocol.Uuid.ALERTS), ("buttons", ClusterProtocol.Uuid.BUTTONS),
    ]
    private let service = CBUUID(string: ClusterProtocol.Uuid.SERVICE)

    init(onState: @escaping (LinkState, String?) -> Void, onLog: @escaping (String) -> Void,
         onFound: @escaping ([FoundBike]) -> Void, onButton: @escaping (String) -> Void) {
        self.onState = onState; self.onLog = onLog; self.onFound = onFound; self.onButton = onButton
        super.init()
        central = CBCentralManager(delegate: self, queue: .main, options: [CBCentralManagerOptionShowPowerAlertKey: false])
    }

    var supported: Bool { central.state != .unsupported }
    var enabled: Bool { central.state == .poweredOn }
    /// Bluetooth permission not yet asked (iOS asks the first time the app uses it).
    var undetermined: Bool { CBCentralManager.authorization == .notDetermined || central.state == .unknown || central.state == .resetting }
    var denied: Bool { CBCentralManager.authorization == .denied || CBCentralManager.authorization == .restricted || central.state == .unauthorized }

    private func set(_ s: LinkState, _ why: String? = nil) { state = s; if let why { onLog(why) }; onState(s, why) }

    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        if c.state == .poweredOn, let w = whenOn { whenOn = nil; w() }
        if c.state == .poweredOff, state == .connected || state == .connecting { onLog("Bluetooth is off."); drop() }
    }

    /// Runs [f] now if Bluetooth is on, or as soon as it powers on (the first use also shows iOS's permission prompt).
    func whenReady(_ f: @escaping () -> Void) { if enabled { f() } else { whenOn = f } }

    // ---------- Scanning ----------
    private var found: [String: FoundBike] = [:]
    private var order: [String] = []
    private var scanTimer: Timer?

    /// Looks for bikes for 15 s. [showAll] lists every Bluetooth LE device nearby, not just clusters.
    func scan(_ showAll: Bool) {
        guard enabled else { onLog("Bluetooth is off."); return }
        stopScan()
        found = [:]; order = []; onFound([])
        userDisconnect = false
        set(.scanning, showAll ? "Looking for every Bluetooth device…" : "Looking for your bike…")
        central.scanForPeripherals(withServices: showAll ? nil : [service], options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        scanTimer = Timer.scheduledTimer(withTimeInterval: Self.SCAN_S, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.stopScan()
            if self.state == .scanning { self.set(.idle, self.found.isEmpty ? "No bike found. Switch on the ignition and try again." : nil) }
        }
    }

    func stopScan() {
        scanTimer?.invalidate(); scanTimer = nil
        if central.state == .poweredOn, central.isScanning { central.stopScan() }
    }

    private var seen: [String: CBPeripheral] = [:]

    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral, advertisementData ad: [String: Any], rssi: NSNumber) {
        guard let name = (ad[CBAdvertisementDataLocalNameKey] as? String) ?? p.name else { return }
        let id = p.identifier.uuidString
        seen[id] = p
        if found[id] == nil { order.append(id) }
        found[id] = FoundBike(address: id, name: name, rssi: rssi.intValue)
        onFound(found.values.sorted { $0.rssi > $1.rssi })
    }

    // ---------- Connection ----------
    private var connectTimer: Timer?

    func connect(_ addr: String, name: String?) { connect(addr, name: name, fresh: true) }

    private func connect(_ addr: String, name: String?, fresh: Bool) {
        if fresh { giveUpAt = Date().addingTimeInterval(Self.SEARCH_S) }
        stopScan()
        teardown()
        userDisconnect = false
        address = addr
        deviceName = (name?.isEmpty == false) ? name! : "Bike cluster"
        set(.connecting, "Connecting to \(deviceName)…")
        guard let uuid = UUID(uuidString: addr) else { onLog("Unknown bike \(addr)"); set(.idle); return }
        guard let p = seen[addr] ?? central.retrievePeripherals(withIdentifiers: [uuid]).first else {
            onLog("This phone hasn’t seen that bike yet. Pair it again."); set(.idle); return
        }
        peripheral = p
        p.delegate = self
        central.connect(p)
        // A cluster that never answers: give up this try and go back to searching.
        connectTimer?.invalidate()
        let wait = keepAlive() ? 20 : max(3, min(20, giveUpAt.timeIntervalSinceNow))
        connectTimer = Timer.scheduledTimer(withTimeInterval: wait, repeats: false) { [weak self] _ in
            guard let self, self.state == .connecting, self.address == addr else { return }
            self.onLog("No answer from the bike."); self.drop()
        }
    }

    /// The rider pressed Disconnect, Stop or Cancel: clear the cluster's nav screen, then leave.
    func disconnect() {
        userDisconnect = true
        stopScan()
        reconnectTimer?.invalidate()
        if state == .connected, let p = peripheral, let tbt = chars["tbt"] {
            p.writeValue(Data(ClusterProtocol.tbtStopFrame()), for: tbt, type: tbt.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.teardown() }
        } else { teardown() }
        set(.idle, "Disconnected by you. Tap Reconnect when you want it back.")
    }

    func forget() { disconnect(); address = nil }

    private func teardown() {
        pollTimer?.invalidate(); pollTimer = nil
        connectTimer?.invalidate(); connectTimer = nil
        queue.clear(); writeTimeout?.cancel(); writing = false
        chars = [:]
        if let p = peripheral { central.cancelPeripheralConnection(p) }
        peripheral = nil
    }

    private var reconnectTimer: Timer?
    private var tries = 0

    private func drop() {
        teardown()
        if userDisconnect || address == nil { set(.idle, "Disconnected."); return }
        // Off a ride, stop once the search window is over; on a ride, keep the bike linked.
        if !keepAlive() && Date() >= giveUpAt {
            tries = 0
            set(.idle, "Couldn’t find the bike. Tap Reconnect to try again."); return
        }
        let wait = keepAlive() ? (tries < 2 ? Self.RECONNECT_S : Self.SCAN_PAUSE_S) : 2.0
        tries += 1
        set(.reconnecting, "Bike went quiet. Retrying in \(Int(wait)) s.")
        reconnectTimer?.invalidate()
        reconnectTimer = Timer.scheduledTimer(withTimeInterval: wait, repeats: false) { [weak self] _ in
            guard let self, let a = self.address, !self.userDisconnect else { return }
            self.connect(a, name: self.deviceName, fresh: false)
        }
    }

    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
        guard p == peripheral else { return }
        onLog("Connected. Looking for the cluster’s service…")
        p.discoverServices([service])
    }

    func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        guard p == peripheral else { return }
        onLog("Couldn’t connect\(error.map { " (\($0.localizedDescription))" } ?? "").")
        drop()
    }

    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        guard p == peripheral else { return }
        // A link that was up gets a fresh short search (or, on a ride, as long as it takes).
        if state == .connected { giveUpAt = Date().addingTimeInterval(Self.SEARCH_S) }
        if state == .connected { onLog("Link dropped\(error.map { " (\($0.localizedDescription))" } ?? "").") }
        peripheral = nil
        drop()
    }

    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard let svc = p.services?.first(where: { $0.uuid == service }) else {
            onLog("This device isn't a Waylink-compatible cluster."); userDisconnect = true; teardown(); set(.idle); return
        }
        p.discoverCharacteristics(Self.KEYS.map { CBUUID(string: $0.1) }, for: svc)
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor svc: CBService, error: Error?) {
        chars = [:]
        for (k, u) in Self.KEYS {
            if let ch = svc.characteristics?.first(where: { $0.uuid == CBUUID(string: u) }) { chars[k] = ch } else { onLog("Characteristic \(k) not offered by this cluster") }
        }
        onLog("Services found. MTU \(p.maximumWriteValueLength(for: .withoutResponse) + 3).")
        tries = 0
        connectTimer?.invalidate()
        startButtons(p)
        set(.connected, "Linked to \(deviceName).")
    }

    // ---------- Writes: one at a time, always the newest turn and status (Outbox) ----------
    private var queue = Outbox()
    private var writing = false
    private(set) var frames = 0

    /// [slot]: a newer frame with the same one replaces this if it is still waiting; nil keeps both.
    func write(_ key: String, _ bytes: [UInt8], slot: String? = nil) {
        guard state == .connected, chars[key] != nil else { return }
        queue.put(key, bytes, slot: slot)
        pump()
    }

    private var writeTimeout: DispatchWorkItem?

    private func pump() {
        guard !writing, let p = peripheral, let item = queue.first else { return }
        let k = item.key, d = Data(item.bytes)
        guard let ch = chars[k] else { _ = queue.next(); pump(); return }
        // Without a reply where the cluster takes it, as the web app and Android do: waiting for one the cluster is slow
        // to give held each turn up by as much as 1.5 s. A frame too long to go that way asks for the reply.
        let quick = ch.properties.contains(.writeWithoutResponse)
            && (d.count <= p.maximumWriteValueLength(for: .withoutResponse) || !ch.properties.contains(.write))
        if quick {
            // Busy: it stays first in line, and a newer turn takes its place until peripheralIsReady.
            guard p.canSendWriteWithoutResponse else { return }
            _ = queue.next()
            p.writeValue(d, for: ch, type: .withoutResponse)
            frames += 1
            DispatchQueue.main.async { [weak self] in self?.pump() }
        } else {
            _ = queue.next()
            writing = true
            p.writeValue(d, for: ch, type: .withResponse)
            let t = DispatchWorkItem { [weak self] in
                guard let self, self.writing else { return }
                self.writing = false; self.onLog("Write to \(k) failed"); self.pump()
            }
            writeTimeout = t
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: t)
        }
    }

    func peripheralIsReady(toSendWriteWithoutResponse p: CBPeripheral) { pump() }

    func peripheral(_ p: CBPeripheral, didWriteValueFor ch: CBCharacteristic, error: Error?) {
        writeTimeout?.cancel()
        writing = false
        if error == nil { frames += 1 } else { onLog("Write failed: \(error!.localizedDescription)") }
        pump()
    }

    // ---------- Handlebar buttons ----------
    private var pollTimer: Timer?
    private var last: Data?
    private var booted = false
    /// The cluster's Answer / Decline counters, echoed back in every status frame.
    private(set) var acceptAck = 0
    private(set) var rejectAck = 0

    private func startButtons(_ p: CBPeripheral) {
        guard let ch = chars["buttons"] else { return }
        booted = false; last = nil
        if ch.properties.contains(.notify) || ch.properties.contains(.indicate) {
            p.setNotifyValue(true, for: ch)
            onLog("Listening to handlebar buttons.")
            return
        }
        pollTimer = Timer.scheduledTimer(withTimeInterval: Double(ClusterProtocol.BUTTON_POLL_MS) / 1000, repeats: true) { [weak self] _ in
            guard let self, self.state == .connected, self.queue.isEmpty, !self.writing else { return }
            p.readValue(for: ch)
        }
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor ch: CBCharacteristic, error: Error?) {
        guard error == nil, let v = ch.value, ch.uuid == CBUUID(string: ClusterProtocol.Uuid.BUTTONS) else { return }
        handleControl([UInt8](v))
    }

    private func handleControl(_ b: [UInt8]) {
        guard b.count >= 18 else { return }
        if let last, [UInt8](last) == b { return }
        last = Data(b)
        let accept = Int(b[1]), reject = Int(b[2])
        if !booted { booted = true; acceptAck = accept; rejectAck = reject; return }
        if accept != acceptAck { acceptAck = accept; onLog("Handlebar tap"); onButton("tap") }
        if reject != rejectAck { rejectAck = reject; onLog("Handlebar long press"); onButton("long") }
    }
}
