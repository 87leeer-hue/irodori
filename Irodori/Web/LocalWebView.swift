import UIKit
import SwiftUI
import WebKit

struct LocalWebView: UIViewRepresentable {
    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.allowsAirPlayForMediaPlayback = true
        // Persistent store. The origin is the stable custom scheme irodori-local://app,
        // so localStorage written by irodori.html survives app relaunches.
        config.websiteDataStore = WKWebsiteDataStore.default()
        config.setURLSchemeHandler(context.coordinator.schemeHandler, forURLScheme: LocalSchemeHandler.scheme)

        let user = WKUserContentController()
        // Leeer requires official human recordings only. Block browser speech synthesis
        // even if a bundled page still contains a speechSynthesis fallback.
        user.addUserScript(WKUserScript(
            source: Self.disableSpeechSynthesis,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        ))
        config.userContentController = user

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        let background = LaunchBackground.uiColor(for: webView.traitCollection)
        webView.isOpaque = true
        webView.backgroundColor = background
        webView.scrollView.backgroundColor = background
        if #available(iOS 15.0, *) {
            webView.underPageBackgroundColor = background
        }
        // Edge to edge, so the page's own env(safe-area-inset-*) padding is the only inset.
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.scrollView.bounces = false
        webView.allowsBackForwardNavigationGestures = false
        if #available(iOS 16.4, *) {
            webView.isInspectable = true
        }
        webView.load(URLRequest(url: LocalSchemeHandler.startURL))
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    static let disableSpeechSynthesis = """
    (function () {
      try {
        var blocked = function () {};
        if (window.speechSynthesis) {
          try { window.speechSynthesis.cancel(); } catch (e) {}
          try { window.speechSynthesis.speak = blocked; } catch (e) {}
        }
        Object.defineProperty(window, 'speechSynthesis', {
          configurable: true,
          get: function () {
            return { speak: blocked, cancel: blocked, pause: blocked, resume: blocked, getVoices: function () { return []; }, pending: false, speaking: false, paused: false, onvoiceschanged: null, addEventListener: blocked, removeEventListener: blocked };
          }
        });
        if (window.SpeechSynthesisUtterance) {
          window.SpeechSynthesisUtterance = function () {};
        }
      } catch (e) {}
    })();
    """

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        let schemeHandler = LocalSchemeHandler()

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.allow)
                return
            }
            let scheme = url.scheme?.lowercased() ?? ""
            if scheme == LocalSchemeHandler.scheme || scheme == "about" || scheme == "blob" || scheme == "data" {
                decisionHandler(.allow)
                return
            }
            // Keep the app offline and inside the bundled page. External links are ignored
            // rather than navigating the web view away from localStorage's origin.
            decisionHandler(.cancel)
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            webView.load(URLRequest(url: LocalSchemeHandler.startURL))
        }
    }
}
