import Combine
import GoogleMobileAds
import SwiftUI
import UIKit
import UserMessagingPlatform
import WaylinkCore

/**
 * Google AdMob native ads for the top slots (Android components/AdMob.kt). The ad unit and app id are Google's test ids
 * until publish (Info.plist GADApplicationIdentifier and [UNIT]). Google's consent form (UMP) runs first; ads are only
 * requested once it says they may be. Backers and Patrons never get here: the slots are not drawn and [start] is not called.
 */
@MainActor
final class AdMobHost: NSObject, ObservableObject {
    static let shared = AdMobHost()
    /// Google's test native ad unit. Swap for the real one at publish.
    static let UNIT = "ca-app-pub-3940256099942544/3986624511"

    @Published private(set) var ads: [Int: NativeAd] = [:]
    @Published private(set) var ready = false
    /// One line for Developer, to see on the phone why an ad is or isn't showing.
    @Published private(set) var line = "Waiting for consent"
    private var asked = false
    private var started = false
    private var loading: [Int: AdLoader] = [:]

    static var status: String { shared.line }

    /// Shows Google's consent form when the rider's region needs one, then starts the SDK if ads are allowed.
    func consentAndStart() {
        guard !asked else { return }
        asked = true
        let info = ConsentInformation.shared
        // A rider who answered before can see ads straight away, without waiting for the update.
        if info.canRequestAds { start() }
        info.requestConsentInfoUpdate(with: RequestParameters()) { [weak self] err in
            Task { @MainActor in
                guard let self else { return }
                if let err { self.line = "Consent check failed: \(err.localizedDescription)"; if info.canRequestAds { self.start() }; return }
                ConsentForm.loadAndPresentIfRequired(from: topViewController()) { _ in
                    Task { @MainActor in if ConsentInformation.shared.canRequestAds { self.start() } }
                }
            }
        }
    }

    private func start() {
        guard !started else { return }
        started = true
        line = "Starting AdMob"
        MobileAds.shared.start { [weak self] _ in
            Task { @MainActor in self?.line = "AdMob ready, loading ads"; self?.ready = true }
        }
    }

    /// Asks for one native ad for [slot], once; the card appears when it arrives and stays the house card if none does.
    func load(_ slot: Int) {
        guard ready, loading[slot] == nil, ads[slot] == nil else { return }
        let opts = NativeAdViewAdOptions()
        opts.preferredAdChoicesPosition = .topRightCorner
        let l = AdLoader(adUnitID: Self.UNIT, rootViewController: topViewController(), adTypes: [.native], options: [opts])
        l.delegate = self
        l.load(Request())
        loading[slot] = l
    }

    /// Frees every ad, for when a rider buys the no-ads plan.
    func clear() { ads = [:]; loading = [:] }

    private func slot(of l: AdLoader) -> Int? { loading.first { $0.value === l }?.key }
}

extension AdMobHost: NativeAdLoaderDelegate {
    nonisolated func adLoader(_ adLoader: AdLoader, didReceive nativeAd: NativeAd) {
        Task { @MainActor in
            guard let s = self.slot(of: adLoader) else { return }
            self.loading[s] = nil
            self.ads[s] = nativeAd
            self.line = "Showing \(self.ads.count) ad(s)"
        }
    }
    nonisolated func adLoader(_ adLoader: AdLoader, didFailToReceiveAdWithError error: Error) {
        Task { @MainActor in
            if let s = self.slot(of: adLoader) { self.loading[s] = nil }
            self.line = "No ad: \(error.localizedDescription)"
        }
    }
}

extension AdMobHost {
    /// The ad slot: a Google native ad laid out like Waylink's cards, or [fallback] (the house card) until one arrives.
    @ViewBuilder static func view<F: View>(slot: Int, fallback: () -> F) -> some View {
        AdSlotView(slot: slot, fallback: AnyView(fallback()))
    }
}

private struct AdSlotView: View {
    let slot: Int
    let fallback: AnyView
    @ObservedObject private var host = AdMobHost.shared
    @Environment(\.w) private var c

    var body: some View {
        Group {
            if let ad = host.ads[slot] { NativeCard(ad: ad, c: c).frame(height: 68) } else { fallback }
        }
        // Ask once AdMob is ready, and again every 45 s while the slot is still empty (offline, no fill).
        .task(id: host.ready) {
            while host.ready && host.ads[slot] == nil && !Task.isCancelled {
                host.load(slot)
                try? await Task.sleep(nanoseconds: 45_000_000_000)
            }
        }
    }
}

/// The native ad view from plain UIKit views, since AdMob registers its assets on views.
private struct NativeCard: UIViewRepresentable {
    let ad: NativeAd
    let c: WColors

    func makeUIView(context: Context) -> NativeAdView {
        let v = NativeAdView()
        let icon = UIImageView(); icon.contentMode = .scaleAspectFill; icon.clipsToBounds = true; icon.layer.cornerRadius = 12
        let tag = UILabel(); tag.text = "Ad"; tag.font = .systemFont(ofSize: 10, weight: .semibold); tag.layer.cornerRadius = 5; tag.layer.borderWidth = 1
        let head = UILabel(); head.font = .systemFont(ofSize: 15, weight: .semibold); head.lineBreakMode = .byTruncatingTail
        let body = UILabel(); body.font = .systemFont(ofSize: 13); body.lineBreakMode = .byTruncatingTail
        let cta = UILabel(); cta.font = .systemFont(ofSize: 12, weight: .semibold); cta.textAlignment = .center; cta.layer.cornerRadius = 15; cta.clipsToBounds = true
        let top = UIStackView(arrangedSubviews: [tag, head]); top.spacing = 6; top.alignment = .center
        let words = UIStackView(arrangedSubviews: [top, body]); words.axis = .vertical; words.spacing = 2
        let row = UIStackView(arrangedSubviews: [icon, words, cta]); row.spacing = 12; row.alignment = .center
        row.translatesAutoresizingMaskIntoConstraints = false
        v.addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 14), row.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -14),
            row.topAnchor.constraint(equalTo: v.topAnchor, constant: 12), row.bottomAnchor.constraint(equalTo: v.bottomAnchor, constant: -12),
            icon.widthAnchor.constraint(equalToConstant: 44), icon.heightAnchor.constraint(equalToConstant: 44),
            cta.heightAnchor.constraint(equalToConstant: 30), cta.widthAnchor.constraint(greaterThanOrEqualToConstant: 64),
        ])
        tag.setContentHuggingPriority(.required, for: .horizontal)
        cta.setContentHuggingPriority(.required, for: .horizontal); cta.setContentCompressionResistancePriority(.required, for: .horizontal)
        v.layer.cornerRadius = 20; v.layer.borderWidth = 1
        v.iconView = icon; v.headlineView = head; v.bodyView = body; v.callToActionView = cta
        v.accessibilityLabel = "Advertisement"
        return v
    }

    func updateUIView(_ v: NativeAdView, context: Context) {
        guard let icon = v.iconView as? UIImageView, let head = v.headlineView as? UILabel, let body = v.bodyView as? UILabel,
              let cta = v.callToActionView as? UILabel, let tag = (head.superview as? UIStackView)?.arrangedSubviews.first as? UILabel else { return }
        v.backgroundColor = UIColor(c.card); v.layer.borderColor = UIColor(c.line).cgColor
        tag.textColor = UIColor(c.ink3); tag.layer.borderColor = UIColor(c.ink4).cgColor
        head.text = ad.headline; head.textColor = UIColor(c.ink)
        body.text = ad.body ?? ""; body.textColor = UIColor(c.ink3)
        cta.text = "  \(ad.callToAction ?? "Open")  "; cta.textColor = UIColor(c.ink2); cta.backgroundColor = UIColor(c.inkA(0.07))
        // AdMob handles the taps on the call to action itself.
        cta.isUserInteractionEnabled = false
        icon.backgroundColor = UIColor(c.inkA(0.06))
        icon.image = ad.icon?.image; icon.isHidden = ad.icon?.image == nil
        v.nativeAd = ad
    }
}
