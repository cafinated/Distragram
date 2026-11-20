import SwiftUI
import WebKit

@main
struct DistragramApp: App {
    @StateObject private var browser = Browser()
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            Root(browser: browser)
                .tint(.blue)
                .overlay {
                    if phase != .active { Rectangle().fill(.background).ignoresSafeArea().overlay(Image(systemName: "circle.dashed").foregroundStyle(.blue)) }
                }
        }
    }
}

private struct Surface: UIViewRepresentable {
    let view: WKWebView
    func makeUIView(context: Context) -> WKWebView { view }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

private struct Pane: View {
    @ObservedObject var browser: Browser
    @Environment(\.scenePhase) private var phase
    var body: some View {
        ZStack {
            if let view = browser.player ?? browser.web {
                let covered = browser.failure != nil || (browser.code != nil && !browser.ready)
                Surface(view: view).id(ObjectIdentifier(view)).opacity(covered ? 0 : 1)
                    .allowsHitTesting(!covered).accessibilityHidden(covered)
            }
            if let failure = browser.failure {
                VStack(spacing: 16) {
                    Image(systemName: browser.code == nil ? "wifi.exclamationmark" : "play.slash")
                        .font(.largeTitle).foregroundStyle(.blue)
                    Text(failure).multilineTextAlignment(.center)
                    Button("Try again") { browser.retry() }.buttonStyle(.bordered)
                }.padding(32)
            } else if browser.loading {
                ProgressView().padding(12).background(.regularMaterial, in: Capsule())
                    .allowsHitTesting(false).accessibilityLabel("Loading")
            }
            if phase != .active { Color(uiColor: .systemBackground).ignoresSafeArea() }
        }
    }
}

private struct Root: View {
    @ObservedObject var browser: Browser
    @State private var clear = false
    var body: some View {
        Pane(browser: browser)
            .overlay(alignment: .trailing) {
                if browser.inlineReel {
                    Button("Close") { browser.go(browser.web?.url ?? Browser.home) }
                        .buttonStyle(.borderedProminent).padding(6)
                } else {
                    Menu {
                        Button("Back", systemImage: "chevron.backward") {
                            if let web = browser.web, web.canGoBack { web.goBack() } else { browser.go(Browser.home) }
                        }
                        Button("Search profiles", systemImage: "magnifyingglass") { browser.searchAccounts() }
                        Button("Home", systemImage: "house") { browser.go(Browser.home) }
                        Button("Messages", systemImage: "paperplane") { browser.go(URL(string:"https://www.instagram.com/direct/inbox/")!) }
                        Button("Reload", systemImage: "arrow.clockwise") { browser.go(browser.web?.url ?? Browser.home) }
                        Button("Clear login and site data", systemImage: "trash", role: .destructive) { clear = true }
                    } label: {
                        Image(systemName: "chevron.left").font(.caption.bold())
                            .frame(width: 22, height: 40).background(.regularMaterial, in: Capsule())
                            .frame(width: 44, height: 48, alignment: .trailing).contentShape(Rectangle())
                    }.accessibilityLabel("Distragram menu")
                }
            }
        .sheet(isPresented: Binding(get: { browser.reel != nil }, set: { if !$0 { browser.closeReel() } })) {
            if let reel = browser.reel {
                VStack(spacing: 0) {
                    HStack { Text("Reel").font(.headline); Spacer(); Button("Close") { browser.closeReel() } }.padding()
                    Pane(browser: reel)
                }.presentationDragIndicator(.visible)
            }
        }
        .confirmationDialog("Clear your Distragram session?", isPresented: $clear) {
            Button("Clear login and site data", role: .destructive) { Task { await browser.clearSession() } }
        } message: { Text("Removes all Instagram accounts and website data from this app on this iPhone.") }
        .alert("Open in browser?", isPresented: Binding(get: { browser.external != nil }, set: { if !$0 { browser.external = nil } }), presenting: browser.external) { url in
            Button("Open") { UIApplication.shared.open(url) }; Button("Cancel", role: .cancel) {}
        } message: { url in Text(url.host ?? "") }
        .alert("Reel unavailable", isPresented: Binding(get: { browser.notice != nil }, set: { if !$0 { browser.notice = nil } })) {
            Button("Return") { browser.go(browser.web?.url ?? Browser.home) }
        } message: { Text(browser.notice ?? "") }
    }

}
