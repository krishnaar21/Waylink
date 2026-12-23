import CallKit
import Foundation

/// Watches the phone's own calls (CallKit's CXCallObserver). iOS never tells an app who is calling,
/// so the bike shows "Phone call" while it rings and counts it as missed if it was never answered.
final class CallWatch: NSObject, CXCallObserverDelegate {
    enum Change { case ringing, answered, ended(missed: Bool) }
    var onChange: ((Change) -> Void)?
    private let observer = CXCallObserver()
    private var answered: [UUID: Bool] = [:]

    override init() {
        super.init()
        observer.setDelegate(self, queue: .main)
    }

    func callObserver(_ o: CXCallObserver, callChanged call: CXCall) {
        if call.isOutgoing { answered[call.uuid] = nil; return }
        if call.hasEnded {
            guard let was = answered.removeValue(forKey: call.uuid) else { return }
            onChange?(.ended(missed: !was && !call.hasConnected))
        } else if call.hasConnected {
            if answered[call.uuid] != true { answered[call.uuid] = true; onChange?(.answered) }
        } else if answered[call.uuid] == nil {
            answered[call.uuid] = false
            onChange?(.ringing)
        }
    }
}
