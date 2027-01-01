import SwiftUI
import WebKit
import CoreLocation
import UserNotifications

@main struct SHAMSApp: App {
    var body: some Scene { WindowGroup { ShamsRoot() } }
}
struct ShamsRoot: View {
    @StateObject private var ads = ShamsAds()
    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                ShamsWebView(ads: ads)
                if ads.privacyOptionsRequired {
                    Button("Ad privacy options") { ads.showPrivacyOptions() }
                        .font(.footnote)
                }
                if ads.height > 0, let banner = ads.banner {
                    ShamsBannerSlot(banner: banner).frame(height: ads.height)
                }
            }
            .background(ShamsAdPresenter(ads: ads))
            .onAppear { ads.resize(to: geometry.size.width) }
            .onChange(of: geometry.size.width) { ads.resize(to: $0) }
        }
    }
}
struct ShamsWebView: UIViewRepresentable {
    let ads: ShamsAds
    func makeCoordinator() -> Coordinator { Coordinator(ads: ads) }
    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        let freeEdition = WKUserScript(
            source: "Object.defineProperty(window, 'SHAMS_IOS_FREE', { value: true });",
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        )
        configuration.userContentController.addUserScript(freeEdition)
        configuration.userContentController.add(context.coordinator.adhan, name: "shamsAdhan")
        configuration.userContentController.add(context.coordinator, name: "shamsAds")
        configuration.userContentController.add(context.coordinator, name: "shamsCompass")
        UNUserNotificationCenter.current().delegate = context.coordinator.adhan
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("--shams-store-screenshot") {
            let preview = "localStorage.setItem('basira-onboarding','{\"complete\":true}');localStorage.setItem('nur-started','true');localStorage.setItem('basira-language','\"en\"');"
            configuration.userContentController.addUserScript(WKUserScript(
                source: preview, injectionTime: .atDocumentStart, forMainFrameOnly: true
            ))
        }
        #endif
        let web = WKWebView(frame: .zero, configuration: configuration)
        web.customUserAgent = "SHAMS-iOS/1.9.2 (+https://mubaristi-create.github.io/basira/)"
        web.navigationDelegate = context.coordinator
        web.isOpaque = false
        web.backgroundColor = .black
        web.scrollView.contentInsetAdjustmentBehavior = .never
        if let file = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "www") { web.loadFileURL(file, allowingReadAccessTo: file.deletingLastPathComponent()) }
        return web
    }
    func updateUIView(_ view: WKWebView, context: Context) {}
    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
        view.configuration.userContentController.removeScriptMessageHandler(forName: "shamsAdhan")
        view.configuration.userContentController.removeScriptMessageHandler(forName: "shamsAds")
        view.configuration.userContentController.removeScriptMessageHandler(forName: "shamsCompass")
        coordinator.stopHeading()
    }
    @MainActor final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler, CLLocationManagerDelegate {
        private let location = CLLocationManager()
        private weak var compassView: WKWebView?
        func stopHeading() {
            location.stopUpdatingHeading()
            location.stopUpdatingLocation()
            compassView = nil
        }
        private func orient() {
            switch compassView?.window?.windowScene?.interfaceOrientation {
            case .landscapeLeft: location.headingOrientation = .landscapeRight
            case .landscapeRight: location.headingOrientation = .landscapeLeft
            case .portraitUpsideDown: location.headingOrientation = .portraitUpsideDown
            default: location.headingOrientation = .portrait
            }
        }
        func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
            guard compassView != nil else { return }
            if [.authorizedAlways, .authorizedWhenInUse].contains(manager.authorizationStatus) {
                manager.desiredAccuracy = kCLLocationAccuracyKilometer
                manager.startUpdatingLocation()
            }
        }
        func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
            // Core Location uses the fix to correct magnetic declination. Do not store coordinates.
        }
        func locationManager(_ manager: CLLocationManager, didUpdateHeading h: CLHeading) {
            guard let view = compassView, view.url?.isFileURL == true else { stopHeading(); return }
            orient()
            let degrees = h.trueHeading >= 0 ? h.trueHeading : h.magneticHeading
            guard degrees.isFinite, degrees >= 0 else { return }
            let accuracy = h.headingAccuracy < 0 || h.headingAccuracy > 25 ? 0 : 3
            view.evaluateJavaScript("window.setCompassHeading?.(\(degrees),\(accuracy))", completionHandler: nil)
        }
        func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
            manager.stopUpdatingLocation()
        }
        let ads: ShamsAds
        init(ads: ShamsAds) { self.ads = ads }
        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            if message.name == "shamsCompass" {
                guard message.frameInfo.isMainFrame, message.frameInfo.request.url?.isFileURL == true else { return }
                stopHeading()
                guard message.body as? String == "start", CLLocationManager.headingAvailable() else { return }
                compassView = message.webView
                location.delegate = self
                location.headingFilter = 1
                orient()
                if location.authorizationStatus == .notDetermined { location.requestWhenInUseAuthorization() }
                locationManagerDidChangeAuthorization(location)
                location.startUpdatingHeading()
                return
            }
            guard message.name == "shamsAds", message.frameInfo.isMainFrame,
                  message.frameInfo.request.url?.isFileURL == true,
                  let route = message.body as? String else { return }
            ads.update(route: route)
        }
        let adhan = AdhanNotifications()
        func webView(_ view: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = action.request.url else { decisionHandler(.cancel); return }
            if url.isFileURL { decisionHandler(.allow); return }
            if action.targetFrame?.isMainFrame != false { if ["https", "mailto"].contains(url.scheme ?? "") { UIApplication.shared.open(url) }; decisionHandler(.cancel) } else { decisionHandler(.allow) }
        }
    }
}

@MainActor final class AdhanNotifications: NSObject, WKScriptMessageHandler, UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
    private let center = UNUserNotificationCenter.current()
    private var task: Task<Void, Never>?
    private var revision = 0
    private let prefix = "shams.adhan."

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "shamsAdhan", message.frameInfo.isMainFrame,
              message.frameInfo.request.url?.isFileURL == true,
              let body = message.body as? [String: Any],
              let action = body["action"] as? String else { return }
        if action == "permission" {
            Task {
                let permitted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
                if !permitted, let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                    await UIApplication.shared.open(url)
                    return
                }
                message.webView?.evaluateJavaScript("window.syncIOSAdhan?.()", completionHandler: nil)
            }
            return
        }
        guard action == "schedule", let events = body["events"] as? [[String: Any]], events.count <= 55 else { return }
        revision += 1
        let expected = revision
        task?.cancel()
        task = Task {
            let pending = await center.pendingNotificationRequests()
            guard expected == revision, !Task.isCancelled else { return }
            center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix(prefix) })
            for event in events {
                guard expected == revision, !Task.isCancelled else { return }
                guard let id = event["id"] as? String, let title = event["title"] as? String,
                      let seconds = event["at"] as? Double, seconds.isFinite else { continue }
                let date = Date(timeIntervalSince1970: seconds / 1000)
                guard date > Date(), date.timeIntervalSinceNow <= 12 * 86400 else { continue }
                var calendar = Calendar(identifier: .gregorian)
                calendar.timeZone = TimeZone(secondsFromGMT: 0)!
                var components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
                components.timeZone = calendar.timeZone
                let content = UNMutableNotificationContent()
                content.title = title
                content.sound = UNNotificationSound(named: UNNotificationSoundName("adhan.wav"))
                let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                try? await center.add(UNNotificationRequest(identifier: prefix + id, content: content, trigger: trigger))
            }
        }
    }
}
