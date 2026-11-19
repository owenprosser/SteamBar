import SwiftUI
import WebKit

/// A store page with Safari's kind of loading indicator: a bar along the top edge that fills as the
/// page loads and fades once it's done, leaving the toolbar to Back and Open in Browser.
struct StorePage: View {
    let url: URL
    @State private var progress = 0.0
    @State private var isLoading = true

    var body: some View {
        StoreWebView(url: url, progress: $progress, isLoading: $isLoading)
            .overlay(alignment: .top) {
                ProgressView(value: progress)
                    .progressViewStyle(.linear)
                    .controlSize(.small)
                    .opacity(isLoading ? 1 : 0)
                    .animation(.easeOut(duration: 0.3), value: isLoading)
            }
    }
}

/// WKWebView, the WebKit engine Safari uses, for SwiftUI on macOS 14.
private struct StoreWebView: NSViewRepresentable {
    let url: URL
    @Binding var progress: Double
    @Binding var isLoading: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(progress: $progress, isLoading: $isLoading)
    }

    func makeNSView(context: Context) -> WKWebView {
        let webView = WKWebView()
        webView.navigationDelegate = context.coordinator
        context.coordinator.observeProgress(of: webView)
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        private let progress: Binding<Double>
        private let isLoading: Binding<Bool>
        private var observation: NSKeyValueObservation?

        init(progress: Binding<Double>, isLoading: Binding<Bool>) {
            self.progress = progress
            self.isLoading = isLoading
        }

        func observeProgress(of webView: WKWebView) {
            // WKWebView reports estimatedProgress changes on the main thread.
            observation = webView.observe(\.estimatedProgress, options: [.new]) { [weak self] _, change in
                MainActor.assumeIsolated {
                    self?.progress.wrappedValue = change.newValue ?? 0
                }
            }
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            isLoading.wrappedValue = true
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            isLoading.wrappedValue = false
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
            isLoading.wrappedValue = false
        }

        func webView(
            _ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error
        ) {
            isLoading.wrappedValue = false
        }
    }
}
