import Foundation

/// What still has to go to the bike. The cluster only ever needs the newest turn and the newest status, so a newer one
/// takes the place of the one still waiting. As a plain queue, a slow link kept up to 30 old frames ahead of the current
/// one and the display ran tens of seconds behind the road (Krishna's ride, 12-22). Alerts are all kept, in order.
public struct Outbox: Sendable {
    public struct Item: Equatable, Sendable { public let slot: String?; public let key: String; public let bytes: [UInt8] }
    private var items: [Item] = []
    private let limit: Int
    public init(limit: Int = 30) { self.limit = limit }
    public var isEmpty: Bool { items.isEmpty }
    public var count: Int { items.count }

    /// [slot] names what this replaces ("tbt", "status"); nil keeps every one. The place in line is kept, so nothing starves.
    public mutating func put(_ key: String, _ bytes: [UInt8], slot: String?) {
        let item = Item(slot: slot, key: key, bytes: bytes)
        if let slot, let i = items.firstIndex(where: { $0.slot == slot }) { items[i] = item; return }
        if items.count >= limit { items.removeFirst() }
        items.append(item)
    }

    public var first: Item? { items.first }
    public mutating func next() -> Item? { items.isEmpty ? nil : items.removeFirst() }
    public mutating func clear() { items.removeAll() }
}
