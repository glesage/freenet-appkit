import Foundation
import WebKit

/// Carries bridge messages between a page and `WebBridge`. The page sends
/// text through `window.webkit.messageHandlers.freenetHost`, and replies and
/// events come back through `window.__freenetHostReceive`.
///
/// Only the main frame of a page from `origin` is answered, so nothing else
/// the web view loads can give the host commands.
public final class WebBridgeHost: NSObject, WKScriptMessageHandler {
    public static let handlerName = "freenetHost"
    public let bridge: WebBridge
    public let origin: String
    public weak var webView: WKWebView?

    /// `origin` is the page's, as `BundleServer.start` returned it.
    public init(bridge: WebBridge, origin: String) {
        self.bridge = bridge
        self.origin = origin
    }

    /// Install the bridge script and message handler on a configuration.
    public func install(on configuration: WKWebViewConfiguration) {
        let script = WKUserScript(
            source: bridgeScript(), injectionTime: .atDocumentStart, forMainFrameOnly: true
        )
        configuration.userContentController.addUserScript(script)
        configuration.userContentController.add(self, name: Self.handlerName)
    }

    public func userContentController(
        _ userContentController: WKUserContentController, didReceive message: WKScriptMessage
    ) {
        guard Self.isMainFrame(message, of: origin), let text = message.body as? String else { return }
        let bridge = self.bridge
        Task { @MainActor [weak self] in
            let reply = await bridge.handle(message: text)
            self?.deliver(reply)
        }
    }

    /// Whether the main frame of a page from `origin` sent `message`.
    public static func isMainFrame(_ message: WKScriptMessage, of origin: String) -> Bool {
        let sender = message.frameInfo.securityOrigin
        return message.frameInfo.isMainFrame
            && origin == "\(sender.protocol)://\(sender.host):\(sender.port)"
    }

    /// Send a reply or event to the page.
    @MainActor
    public func deliver(_ json: String) {
        // Checked inside the page: `webView.url` can already be the next one.
        webView?.evaluateJavaScript("""
            location.origin === \(Self.jsStringLiteral(origin)) && window.__freenetHostReceive
              && window.__freenetHostReceive(\(Self.jsStringLiteral(json)))
            """)
    }

    static func jsStringLiteral(_ text: String) -> String {
        let data = try! JSONSerialization.data(withJSONObject: [text])
        let array = String(data: data, encoding: .utf8)!
        return String(array.dropFirst().dropLast())
    }
}
