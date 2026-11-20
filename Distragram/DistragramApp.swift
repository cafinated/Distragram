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
    @State private var handle = ""
    @State private var invalid = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button { if let web = browser.web, web.canGoBack { web.goBack() } else { browser.go(Browser.home) } } label: { Image(systemName: "chevron.backward").frame(width: 44, height: 44) }
                    .accessibilityLabel("Back")
                Text("Distragram").font(.system(.headline, design: .rounded))
                Spacer()
                Button { browser.search = true } label: { Image(systemName: "magnifyingglass").frame(width: 40, height: 44) }.accessibilityLabel("Find an account")
                Menu {
                    Button("Home", systemImage: "house") { browser.go(Browser.home) }
                    Button("Messages", systemImage: "paperplane") { browser.go(URL(string:"https://www.instagram.com/direct/inbox/")!) }
                    Button("Reload", systemImage: "arrow.clockwise") { browser.go(browser.web?.url ?? Browser.home) }
                    Button("Clear login and site data", systemImage: "trash", role: .destructive) { clear = true }
                } label: { Image(systemName: "ellipsis.circle").frame(width: 44, height: 44) }.accessibilityLabel("More")
            }.padding(.horizontal, 6).background(.bar)
            Pane(browser: browser)
        }
        .sheet(isPresented: Binding(get: { browser.reel != nil }, set: { if !$0 { browser.closeReel() } })) {
            if let reel = browser.reel {
                VStack(spacing: 0) {
                    HStack { Text("Reel").font(.headline); Spacer(); Button("Close") { browser.closeReel() } }.padding()
                    Pane(browser: reel)
                }.presentationDragIndicator(.visible)
            }
        }
        .sheet(isPresented: $browser.search) {
            NavigationStack {
                Form {
                    Section("Instagram username") {
                        TextField("@username", text: $handle).textInputAutocapitalization(.never)
                            .autocorrectionDisabled().onSubmit(openAccount).submitLabel(.go)
                        if invalid { Text("Enter an Instagram username of up to 30 letters, numbers, periods or underscores.").foregroundStyle(.secondary) }
                        Button("Open profile", action: openAccount)
                    }
                }.navigationTitle("Find an account").navigationBarTitleDisplayMode(.inline)
                    .toolbar { Button("Done") { browser.search = false } }
            }.presentationDetents([.medium])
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

    private func openAccount() {
        var name = handle.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.hasPrefix("@") { name.removeFirst() }
        guard name.range(of: "^[A-Za-z0-9_][A-Za-z0-9._]{0,29}$", options: .regularExpression) != nil,
              ![".", ".."].contains(name) else { invalid = true; return }
        browser.search = false
        handle = ""; invalid = false
        browser.go(URL(string: "https://www.instagram.com/")!.appendingPathComponent(name, isDirectory: true))
    }
}
