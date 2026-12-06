import SwiftUI
import WebKit

final class LensWebViewController: ObservableObject {
    weak var webView: WKWebView?
    @Published var isLoading: Bool = false
    @Published var canGoBack: Bool = false

    func load(result: LensLoadResult) {
        guard let webView = webView else { return }
        switch result {
        case .redirectURL(let url):
            var req = URLRequest(url: url)
            req.setValue(LensUploader.mobileUserAgent, forHTTPHeaderField: "User-Agent")
            webView.load(req)
        case .inlineHTML(let baseURL, let html):
            webView.loadHTMLString(html, baseURL: baseURL)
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
        // Isolated store so Google Lens cookies never mix with CBT session
        config.websiteDataStore = .nonPersistent()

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
