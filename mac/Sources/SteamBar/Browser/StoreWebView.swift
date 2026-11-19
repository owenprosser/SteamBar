import SwiftUI
import WebKit

/// WKWebView, the WebKit engine Safari uses, for SwiftUI on macOS 14.
struct StoreWebView: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> WKWebView {
        let webView = WKWebView()
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {}
}
