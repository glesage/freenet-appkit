import FreenetAppKit
import SwiftUI
import WebKit

/// The host-served bundle route: a test page from the app's own verified
/// files, talking to the host over the JSON bridge and to the node over its
/// own WebSocket.
struct BridgeTestScreen: View {
    @EnvironmentObject var host: NodeHost
    @State private var page: BundlePage?
    @State private var error: String?

    var body: some View {
        Group {
            if let error {
                Text(error).foregroundStyle(.red).padding()
            } else if let page {
                BridgeWebView(page: page).id(page.id)
            } else {
                ProgressView("Starting the node")
            }
        }
        .task(id: host.sessionGeneration) {
            page = nil
            error = nil
            guard await host.start() != nil else {
                error = host.lastError ?? "The node did not start"
                return
            }
            do {
                page = try await host.serveBundle()
            } catch {
                self.error = "The bundle page is not available: \(error)"
            }
        }
    }
}

/// Reports from the bridge test page, read by the harness.
@MainActor
final class BridgeReports: ObservableObject {
    static let shared = BridgeReports()
    @Published var latest: [String: Any]?
}

/// Shows one served page. A new node session gets a new web view, because the
/// page's origin can have changed.
struct BridgeWebView: UIViewRepresentable {
    let page: BundlePage
    @EnvironmentObject var host: NodeHost

    func makeCoordinator() -> Coordinator { Coordinator(host: host) }

    func makeUIView(context: Context) -> WKWebView {
        context.coordinator.makeWebView(page: page)
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        coordinator.detach()
        webView.configuration.userContentController.removeAllScriptMessageHandlers()
    }

    @MainActor
    final class Coordinator: NSObject, WKScriptMessageHandler {
        let host: NodeHost
        private var bridgeHost: WebBridgeHost?
        private var sinks: [UUID] = []

        init(host: NodeHost) { self.host = host }

        func makeWebView(page: BundlePage) -> WKWebView {
            let config = WKWebViewConfiguration()
            config.websiteDataStore = .nonPersistent()
            let bridge = WebBridge(node: host.node, bundle: page.bundle)
            let bridgeHost = WebBridgeHost(bridge: bridge, origin: page.origin)
            bridgeHost.install(on: config)
            config.userContentController.add(self, name: "appkitHarness")
            let webView = WKWebView(frame: .zero, configuration: config)
            if #available(iOS 16.4, *) { webView.isInspectable = true }
            bridgeHost.webView = webView
            self.bridgeHost = bridgeHost
            sinks.append(host.addEventSink { [weak bridgeHost] event in
                guard let bridgeHost else { return }
                bridgeHost.deliver(bridgeHost.bridge.eventFor(event: event))
            })
            sinks.append(host.addLifecycleSink { [weak bridgeHost] phase in
                guard let bridgeHost else { return }
                bridgeHost.deliver(bridgeHost.bridge.lifecycleEvent(phase: phase))
            })
            let autorun = UserDefaults.standard.string(forKey: "appkit.scenario") == "bridge"
            let url = URL(string: "\(page.origin)/index.html" + (autorun ? "?autorun=1" : ""))!
            webView.load(URLRequest(url: url))
            return webView
        }

        func detach() {
            sinks.forEach(host.removeSink)
            sinks = []
        }

        func userContentController(
            _ userContentController: WKUserContentController, didReceive message: WKScriptMessage
        ) {
            if let origin = bridgeHost?.origin, WebBridgeHost.isMainFrame(message, of: origin),
               let report = message.body as? [String: Any] {
                BridgeReports.shared.latest = report
            }
        }
    }
}
