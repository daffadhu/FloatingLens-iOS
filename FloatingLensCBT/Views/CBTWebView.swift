import SwiftUI
import UIKit
import WebKit

final class CBTWebViewController: ObservableObject {
    weak var webView: WKWebView?

    @Published var isLoading: Bool = false
    @Published var canGoBack: Bool = false
    @Published var canGoForward: Bool = false
    @Published var currentURL: String = ""

    func load(urlString: String, userAgent: String) {
        guard let webView = webView else { return }
        webView.customUserAgent = userAgent
        var normalized = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        if !normalized.lowercased().hasPrefix("http://") && !normalized.lowercased().hasPrefix("https://") {
            normalized = "http://\(normalized)"
        }
        guard let url = URL(string: normalized) else { return }
        webView.load(URLRequest(url: url))
    }

    func reload() {
        webView?.reload()
    }

    func goBack() {
        if webView?.canGoBack == true {
            webView?.goBack()
        }
    }

    func goForward() {
        if webView?.canGoForward == true {
            webView?.goForward()
        }
    }

    func takeSnapshot(completion: @escaping (UIImage?) -> Void) {
        guard let webView = webView else {
            completion(nil)
            return
        }
        let config = WKSnapshotConfiguration()
        config.afterScreenUpdates = false
        webView.takeSnapshot(with: config) { image, _ in
            DispatchQueue.main.async {
                completion(image)
            }
        }
    }
}

struct CBTWebView: UIViewRepresentable {
    @ObservedObject var controller: CBTWebViewController
    let startURL: String
    let userAgent: String
    let antiBlurEnabled: Bool

    private static let antiBlurScript = """
    (function() {
        try {
            Object.defineProperty(document, 'hidden', { get: function() { return false; }, configurable: true });
            Object.defineProperty(document, 'webkitHidden', { get: function() { return false; }, configurable: true });
            Object.defineProperty(document, 'visibilityState', { get: function() { return 'visible'; }, configurable: true });
            Object.defineProperty(document, 'webkitVisibilityState', { get: function() { return 'visible'; }, configurable: true });
            document.hasFocus = function() { return true; };

            var blockedEvents = ['visibilitychange', 'webkitvisibilitychange', 'blur', 'pagehide'];
            var origDocAdd = Document.prototype.addEventListener;
            Document.prototype.addEventListener = function(type, listener, options) {
                if (blockedEvents.indexOf(type) !== -1) return;
                return origDocAdd.call(this, type, listener, options);
            };
            var origWinAdd = Window.prototype.addEventListener;
            Window.prototype.addEventListener = function(type, listener, options) {
                if (blockedEvents.indexOf(type) !== -1) return;
                return origWinAdd.call(this, type, listener, options);
            };
        } catch (e) {}
    })();
    """

    func makeCoordinator() -> Coordinator {
        Coordinator(controller: controller)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.websiteDataStore = .default()

        let userContentController = WKUserContentController()
        if antiBlurEnabled {
            let script = WKUserScript(
                source: Self.antiBlurScript,
                injectionTime: .atDocumentStart,
                forMainFrameOnly: false
            )
            userContentController.addUserScript(script)
        }
        config.userContentController = userContentController

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.customUserAgent = userAgent
        webView.allowsBackForwardNavigationGestures = true
        webView.scrollView.bounces = true

        controller.webView = webView
        controller.load(urlString: startURL, userAgent: userAgent)
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        if uiView.customUserAgent != userAgent {
            uiView.customUserAgent = userAgent
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        let controller: CBTWebViewController

        init(controller: CBTWebViewController) {
            self.controller = controller
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            DispatchQueue.main.async {
                self.controller.isLoading = true
                self.syncState(webView)
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            DispatchQueue.main.async {
                self.controller.isLoading = false
                self.syncState(webView)
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            DispatchQueue.main.async {
                self.controller.isLoading = false
                self.syncState(webView)
            }
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            DispatchQueue.main.async {
                self.controller.isLoading = false
                self.syncState(webView)
            }
        }

        // Open target="_blank" links in the same CBT WebView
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

        private func syncState(_ webView: WKWebView) {
            controller.canGoBack = webView.canGoBack
            controller.canGoForward = webView.canGoForward
            controller.currentURL = webView.url?.absoluteString ?? ""
        }
    }
}
