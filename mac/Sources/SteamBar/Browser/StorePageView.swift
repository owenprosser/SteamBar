import AppKit
import SwiftUI
import WebKit

/// A game's Steam store page shown in the detail pane, with Back to return to the game.
struct StorePageView: View {
    let url: URL
    let close: () -> Void
    @State private var isLoading = true
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: close) {
                    Label("Back", systemImage: "chevron.backward")
                }
                .keyboardShortcut(.cancelAction)
                Spacer()
                if isLoading {
                    ProgressView().controlSize(.small)
                }
                Button {
                    openURL(url)
                } label: {
                    Label("Open in Browser", systemImage: "safari")
                }
            }
            .padding(10)
            Divider()
            StoreWebView(url: url, isLoading: $isLoading)
        }
        .background(.background)
    }
}

/// WKWebView, the WebKit engine Safari uses, for SwiftUI on macOS 14.
private struct StoreWebView: NSViewRepresentable {
    let url: URL
    @Binding var isLoading: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(isLoading: $isLoading)
    }

    func makeNSView(context: Context) -> WKWebView {
        let webView = WKWebView()
        webView.navigationDelegate = context.coordinator
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        private let isLoading: Binding<Bool>

        init(isLoading: Binding<Bool>) {
            self.isLoading = isLoading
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
