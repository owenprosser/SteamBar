import AppKit
import SwiftUI
import WebKit

/// WKWebView, the WebKit engine Safari uses, for SwiftUI on macOS 14.
struct StoreWebView: NSViewRepresentable {
    let url: URL
    /// Called when the user swipes back with nothing left in the page's own history.
    let onSwipeBack: () -> Void

    func makeNSView(context: Context) -> SwipeBackWebView {
        let webView = SwipeBackWebView()
        webView.allowsBackForwardNavigationGestures = true
        webView.onSwipeBack = onSwipeBack
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateNSView(_ webView: SwipeBackWebView, context: Context) {
        webView.onSwipeBack = onSwipeBack
    }
}

/// Safari's back swipe moves through the page's history; on the first page, where WebKit has nothing
/// to go back to, the same "swipe between pages" gesture (AppKit's swipe tracking) calls `onSwipeBack`.
final class SwipeBackWebView: WKWebView {
    var onSwipeBack: (() -> Void)?

    override func scrollWheel(with event: NSEvent) {
        guard !canGoBack, NSEvent.isSwipeTrackingFromScrollEventsEnabled, event.phase == .began,
              abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY)
        else { return super.scrollWheel(with: event) }

        // Amounts run from 0 to 1 in the back direction only; 1 on completion means the swipe committed.
        event.trackSwipeEvent(
            options: [.lockDirection, .clampGestureAmount], dampenAmountThresholdMin: 0, max: 1
        ) { [weak self] amount, _, isComplete, _ in
            MainActor.assumeIsolated {
                if isComplete, amount >= 1 { self?.onSwipeBack?() }
            }
        }
    }
}
