import SwiftUI
import GoogleMobileAds
import UserMessagingPlatform

@MainActor
final class ShamsAds: NSObject, ObservableObject, BannerViewDelegate {
    @Published private(set) var height: CGFloat = 0
    @Published private(set) var privacyOptionsRequired = false
    private(set) var banner: BannerView?
    weak var host: UIViewController?
    private var permittedRoute = false
    private var consentReady = false
    private var consentBusy = false
    private var started = false
    private var starting = false
    private var width: CGFloat = 0

    private var unitID: String? {
        #if DEBUG
        return "ca-app-pub-3940256099942544/2435281174"
        #else
        guard Bundle.main.object(forInfoDictionaryKey: "SHAMSAdsEnabled") as? String == "YES",
              let app = Bundle.main.object(forInfoDictionaryKey: "GADApplicationIdentifier") as? String,
              let unit = Bundle.main.object(forInfoDictionaryKey: "SHAMSAdBannerID") as? String,
              app.range(of: "^ca-app-pub-[0-9]{16}~[0-9]+$", options: .regularExpression) != nil,
              unit.range(of: "^ca-app-pub-[0-9]{16}/[0-9]+$", options: .regularExpression) != nil,
              app.split(separator: "~").first == unit.split(separator: "/").first,
              !app.contains("3940256099942544") else { return nil }
        return unit
        #endif
    }

    func update(route: String) {
        permittedRoute = ["home","more","themes"].contains(route)
        if permittedRoute { prepareIfNeeded() } else { clearBanner() }
    }

    func resize(to availableWidth: CGFloat) {
        let newWidth = floor(availableWidth)
        guard newWidth >= 250, width != newWidth else { return }
        width = newWidth
        clearBanner()
        prepareIfNeeded()
    }

    func showPrivacyOptions() {
        guard privacyOptionsRequired, !consentBusy, let host else { return }
        clearBanner()
        consentBusy = true
        ConsentForm.presentPrivacyOptionsForm(from: host) { [weak self] _ in
            guard let self else { return }
            self.consentBusy = false
            self.prepareIfNeeded()
        }
    }

    private func prepareIfNeeded() {
        guard unitID != nil, permittedRoute, width >= 250, !consentBusy,
              let host, host.viewIfLoaded?.window != nil else { return }
        #if DEBUG
        consentReady = true
        #endif
        guard !consentReady else { loadIfPermitted(); return }
        consentBusy = true
        ConsentInformation.shared.requestConsentInfoUpdate(with: RequestParameters()) { [weak self, weak host] error in
            guard let self else { return }
            guard let host, error == nil else {
                self.consentBusy = false
                return
            }
            ConsentForm.loadAndPresentIfRequired(from: host) { [weak self] error in
                guard let self else { return }
                self.consentBusy = false
                self.consentReady = error == nil
                self.privacyOptionsRequired = ConsentInformation.shared.privacyOptionsRequirementStatus == .required
                self.loadIfPermitted()
            }
        }
    }

    private func loadIfPermitted() {
        guard consentReady, permittedRoute, !consentBusy, banner == nil, host != nil, unitID != nil else { return }
        #if !DEBUG
        guard ConsentInformation.shared.canRequestAds else { return }
        #endif
        if !started {
            guard !starting else { return }
            starting = true
            MobileAds.shared.start { [weak self] _ in
                guard let self else { return }
                self.starting = false
                self.started = true
                self.makeBanner()
            }
        } else {
            makeBanner()
        }
    }

    private func makeBanner() {
        guard permittedRoute, !consentBusy, width >= 250, banner == nil, let host, let unitID else { return }
        #if !DEBUG
        guard ConsentInformation.shared.canRequestAds else { return }
        #endif
        let view = BannerView(adSize: largeAnchoredAdaptiveBanner(width: width))
        view.adUnitID = unitID
        view.rootViewController = host
        view.delegate = self
        banner = view
        view.load(Request())
    }

    func bannerViewDidReceiveAd(_ bannerView: BannerView) {
        guard banner === bannerView, permittedRoute else { return }
        height = bannerView.intrinsicContentSize.height
    }

    func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: Error) {
        guard banner === bannerView else { return }
        clearBanner()
    }

    private func clearBanner() {
        banner?.delegate = nil
        banner = nil
        height = 0
    }
}

struct ShamsBannerSlot: UIViewRepresentable {
    let banner: BannerView
    func makeUIView(context: Context) -> BannerView { banner }
    func updateUIView(_ uiView: BannerView, context: Context) {}
}

struct ShamsAdPresenter: UIViewControllerRepresentable {
    let ads: ShamsAds
    func makeUIViewController(context: Context) -> UIViewController {
        let controller = UIViewController()
        ads.host = controller
        return controller
    }
    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
}
