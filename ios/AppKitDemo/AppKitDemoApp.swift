import FreenetAppKit
import SwiftUI

@main
struct AppKitDemoApp: App {
    @StateObject private var host = NodeHost.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        ProcessClock.markAppInit()
        _ = NetworkPath.shared
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(host)
                .onAppear {
                    ProcessClock.markFirstFrame()
                    Harness.startIfRequested(host: host)
                }
        }
        .onChange(of: scenePhase) { phase in
            host.scenePhaseChanged(phase)
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var host: NodeHost

    var body: some View {
        ZStack(alignment: .top) {
            TabView(selection: $host.selectedTab) {
                WebAppScreen(app: .river)
                    .tabItem { Label("River", systemImage: "bubble.left.and.bubble.right") }
                    .tag(DemoTab.river)
                WebAppScreen(app: .atlas)
                    .tabItem { Label("Atlas", systemImage: "books.vertical") }
                    .tag(DemoTab.atlas)
                BridgeTestScreen()
                    .tabItem { Label("Bridge", systemImage: "arrow.left.arrow.right") }
                    .tag(DemoTab.bridge)
                NativeRouteScreen()
                    .tabItem { Label("Native", systemImage: "swift") }
                    .tag(DemoTab.native)
                DiagnosticsScreen()
                    .tabItem { Label("Node", systemImage: "gauge") }
                    .tag(DemoTab.diagnostics)
            }
            if let prompt = host.harnessPrompt {
                Text(prompt)
                    .font(.title2.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white)
                    .padding(20)
                    .frame(maxWidth: .infinity)
                    .background(Color.orange, in: RoundedRectangle(cornerRadius: 16))
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
                    .accessibilityAddTraits(.isHeader)
            } else if let alert = host.alert {
                AlertBanner(alert: alert) {
                    host.openAlert(alert)
                } dismiss: {
                    host.alert = nil
                }
                .padding(.horizontal, 12)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: host.alert?.id)
        .sheet(isPresented: .constant(host.promptToShow != nil)) {
            if let prompt = host.promptToShow {
                PermissionPromptView(prompt: prompt) { await host.answer(prompt, choice: $0) }
                    .id(prompt.id)
                    .interactiveDismissDisabled()
            }
        }
    }
}

/// A permission question with one button per answer. The one who asked chose
/// the text, so who asked is shown apart from it.
struct PermissionPromptView: View {
    let prompt: PermissionPrompt
    /// Sends an answer and says whether it was accepted.
    let answer: (Int) async -> Bool
    /// Off at first, so a second tap meant for the previous question does not
    /// answer this one, and while an answer is on its way.
    @State private var enabled = false

    private var asker: String {
        if prompt.fromNode { return "Freenet asks:" }
        return "Delegate \(prompt.delegateKey.prefix(12)) asks:"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(asker).font(.headline)
                if let app = prompt.webApp {
                    Text("For web app \(app.prefix(12))").font(.subheadline).foregroundStyle(.secondary)
                }
                Text(verbatim: prompt.message)
                ForEach(Array(prompt.labels.enumerated()), id: \.offset) { index, label in
                    Button {
                        enabled = false
                        Task { enabled = !(await answer(index)) }
                    } label: {
                        Text(verbatim: label).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .disabled(!enabled)
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .task {
            try? await Task.sleep(nanoseconds: 500_000_000)
            enabled = true
        }
    }
}

enum DemoTab: Hashable {
    case river, atlas, bridge, native, diagnostics
}

struct AlertBanner: View {
    let alert: InAppAlert
    let open: () -> Void
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "bell.badge.fill").foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(alert.title).font(.headline).lineLimit(1)
                if !alert.body.isEmpty {
                    Text(alert.body).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            Button(action: dismiss) { Image(systemName: "xmark") }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss alert")
        }
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        .shadow(radius: 6, y: 2)
        .contentShape(Rectangle())
        .onTapGesture(perform: open)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}
