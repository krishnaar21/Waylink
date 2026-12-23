import SwiftUI
import WaylinkCore

/// Ad placements. Never on ride, navigation, SOS or call screens, and never full screen. Backers and Patrons never see them.
enum DummyAds {
    struct Ad { let icon, title, line, cta: String }
    private static let ADS = [
        Ad(icon: "bike", title: "Ridgeline Helmets", line: "Light, ISI-certified lids for the daily ride", cta: "Shop"),
        Ad(icon: "chain", title: "SlickLink Chain Lube", line: "Quieter chain, fewer adjustments", cta: "Learn more"),
        Ad(icon: "wrench", title: "TorqueBay Doorstep Service", line: "A mechanic at your gate on Sunday", cta: "Book"),
        Ad(icon: "fuel", title: "Milestone Fuel Card", line: "Cashback on every fill-up", cta: "Apply"),
    ]
    static func pick(_ slot: Int) -> Ad { ADS[((slot % ADS.count) + ADS.count) % ADS.count] }
    static func rides(_ s: AppState) -> Bool { s.settings.adRides && !s.settings.adFree }
    /// The live placement: near the top of Today, Rides, Fuel and Service, for everyone without the no-ads plan.
    static func top(_ s: AppState) -> Bool { !s.settings.adFree && !s.settings.hideAds }
    /// Opens Support with Backer (the no-ads plan) picked.
    static let REMOVE = "support:1"
    static func lists(_ s: AppState) -> Bool { s.settings.adLists && !s.settings.adFree }
}

private struct AdTag: View {
    @Environment(\.w) private var c
    var body: some View {
        Txt("Ad", T.chip.with(size: 10, weight: 600, lineHeight: 13), c.ink3)
            .padding(.horizontal, 5).padding(.vertical, 1)
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(c.ink4, lineWidth: 1))
    }
}

/// An ad card near the top of a screen: a Google native ad when one has loaded, else Waylink's own card.
struct AdBanner: View {
    let slot: Int
    var onRemove: (() -> Void)? = nil
    var body: some View {
        VStack(spacing: 0) {
            NativeAdSlot(slot: slot) { HouseAd(onRemove: onRemove) }
            RemoveAdsLink(onRemove: onRemove)
        }
    }
}

/// The made-up advertiser card used in the Developer sample-ads previews.
struct SampleBanner: View {
    let slot: Int
    var onRemove: (() -> Void)? = nil
    @Environment(\.w) private var c
    var body: some View {
        let ad = DummyAds.pick(slot)
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(c.inkA(0.06)).frame(width: 44, height: 44).overlay(Ic(ad.icon, size: 22, tint: c.ink2))
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) { AdTag(); Txt(ad.title, T.rowTitle, c.ink, maxLines: 1) }
                    Txt(ad.line, T.rowSub, c.ink3, maxLines: 1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Txt(ad.cta, T.chip.with(weight: 600), c.ink2, maxLines: 1).padding(.horizontal, 12).padding(.vertical, 7).background(c.inkA(0.07), in: Capsule())
            }
            .padding(.horizontal, 14).padding(.vertical, 12).card(20)
            .accessibilityElement(children: .combine).accessibilityLabel("Advertisement: \(ad.title)")
            RemoveAdsLink(onRemove: onRemove)
        }
    }
}

/// A row that sits inside a list card, between entries (Fuel and Service history).
struct AdRow: View {
    let slot: Int
    var start: CGFloat = 20
    @Environment(\.w) private var c
    var body: some View {
        let ad = DummyAds.pick(slot)
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(c.inkA(0.06)).frame(width: 36, height: 36).overlay(Ic(ad.icon, size: 18, tint: c.ink2))
            VStack(alignment: .leading, spacing: 0) {
                Txt(ad.title, T.row.with(weight: 500), c.ink, maxLines: 1)
                Txt(ad.line, T.rowSub, c.ink3, maxLines: 1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            AdTag()
        }
        .padding(.leading, start).padding(.trailing, 16).padding(.vertical, 14)
        .background(c.inkA(0.025))
        .accessibilityElement(children: .combine).accessibilityLabel("Advertisement: \(ad.title)")
    }
}

/// The quiet "Remove ads" link under an ad card; it opens Support with Backer picked.
struct RemoveAdsLink: View {
    let onRemove: (() -> Void)?
    @Environment(\.w) private var c
    var body: some View {
        if let onRemove {
            HStack {
                Spacer()
                Txt("Remove ads", T.rowSub.with(weight: 500), c.ink3).padding(.horizontal, 6).padding(.vertical, 4)
                    .pressable(label: "Remove ads with Backer", action: onRemove)
            }
            .padding(.top, 6).padding(.trailing, 6)
        }
    }
}

/// Waylink's own card, shown in an ad slot while no Google ad is there: a gentle pitch for Backer, the no-ads plan.
struct HouseAd: View {
    var onRemove: (() -> Void)?
    @Environment(\.w) private var c
    var body: some View {
        let row = HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(c.tintSage).frame(width: 44, height: 44).overlay(Ic("love", size: 22, tint: c.sageInk))
            VStack(alignment: .leading, spacing: 2) {
                Txt("Ride without ads", T.rowTitle, c.ink, maxLines: 1)
                Txt("Become a Backer and get the Paper themes too", T.rowSub, c.ink3, maxLines: 1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Txt("See plans", T.chip.with(weight: 600), c.ink2, maxLines: 1).padding(.horizontal, 12).padding(.vertical, 7).background(c.inkA(0.07), in: Capsule())
        }
        .padding(.horizontal, 14).padding(.vertical, 12).card(20)
        if let onRemove { row.pressable(label: "Ride without ads, see Backer", action: onRemove) } else { row }
    }
}

/// Where a Google native ad goes. Until the AdMob SDK is linked (see Ads/AdMob.swift), the fallback shows.
struct NativeAdSlot<Fallback: View>: View {
    let slot: Int
    @ViewBuilder let fallback: () -> Fallback
    var body: some View { AdMobHost.view(slot: slot, fallback: fallback) }
}
