import SwiftUI
import WebKit

final class LensWebViewController: ObservableObject {
    // Shared non-persistent store dedicated to Google Lens so cookies persist across snips
    // while remaining completely isolated from the CBT WebView's default store.
    static let sharedDataStore: WKWebsiteDataStore = .nonPersistent()

    weak var webView: WKWebView?
    @Published var isLoading: Bool = false
    @Published var canGoBack: Bool = false

    func load(result: LensLoadResult) {
        guard let webView = webView else { return }
        let cookieStore = webView.configuration.websiteDataStore.httpCookieStore

        let cookies: [HTTPCookie]
        switch result {
        case .redirectURL(_, let responseCookies),
             .inlineHTML(_, _, let responseCookies):
            cookies = responseCookies
        }

        let performLoad: () -> Void = { [weak webView] in
            guard let webView = webView else { return }
            switch result {
            case .redirectURL(let url, _):
                var req = URLRequest(url: url)
                req.setValue(LensUploader.mobileUserAgent, forHTTPHeaderField: "User-Agent")
                webView.load(req)
            case .inlineHTML(let baseURL, let html, _):
                webView.loadHTMLString(html, baseURL: baseURL)
            }
        }

        guard !cookies.isEmpty else {
            performLoad()
            return
        }

        let group = DispatchGroup()
        for cookie in cookies {
            group.enter()
            cookieStore.setCookie(cookie) {
                group.leave()
            }
        }

        group.notify(queue: .main) {
            performLoad()
        }
    }

    func goBack() {
        if webView?.canGoBack == true {
            webView?.goBack()
        }
    }

    func reload() {
        webView?.reload()
    }
}

struct LensWebView: UIViewRepresentable {
    @ObservedObject var controller: LensWebViewController
    let result: LensLoadResult?

    func makeCoordinator() -> Coordinator {
        Coordinator(controller: controller)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.defaultWebpagePreferences.preferredContentMode = .mobile
        // Shared isolated store so Google Lens cookies persist across snips and never mix with CBT session
        config.websiteDataStore = LensWebViewController.sharedDataStore

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.customUserAgent = LensUploader.mobileUserAgent
        webView.allowsBackForwardNavigationGestures = true

        controller.webView = webView
        if let result = result {
            context.coordinator.lastLoadedResult = result
            controller.load(result: result)
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        if let result = result, context.coordinator.lastLoadedResult != result {
            context.coordinator.lastLoadedResult = result
            controller.load(result: result)
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        let controller: LensWebViewController
        var lastLoadedResult: LensLoadResult?

        init(controller: LensWebViewController) {
            self.controller = controller
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            DispatchQueue.main.async {
                self.controller.isLoading = true
                self.controller.canGoBack = webView.canGoBack
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            DispatchQueue.main.async {
                self.controller.isLoading = false
                self.controller.canGoBack = webView.canGoBack
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            DispatchQueue.main.async {
                self.controller.isLoading = false
            }
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            DispatchQueue.main.async {
                self.controller.isLoading = false
            }
        }

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            if navigationAction.targetFrame == nil {
                webView.load(navigationAction.request)
            }
            return nil
        }
    }
}
