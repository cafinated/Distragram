import SwiftUI
import WebKit

// Keep the desktop composer in the selected account's session and preserve the mobile feed.
struct PostEditor: View {
    let store: WKWebsiteDataStore
    var preparedMedia: URL? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var phase = ComposerPhase.loading
    @State private var attempt = 0

    var body: some View {
        NavigationStack {
            ZStack {
                ComposerWebView(store: store, preparedMedia: preparedMedia, phase: $phase)
                    .id(attempt)
                    .opacity(phase == .editing ? 1 : 0)
                    .allowsHitTesting(phase == .editing)
                    .accessibilityHidden(phase != .editing)
                if phase == .loading { ProgressView("Opening post editor…") }
                if phase == .failed {
                    VStack {
                        Text("Instagram’s post editor did not open.")
                        Button("Try again") { phase = .loading; attempt += 1 }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if preparedMedia != nil && phase == .editing {
                    Text("Use Instagram’s media selection button to attach the edited file.")
                        .font(.footnote).padding(10)
                }
            }
            .navigationTitle("New post").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Close") { dismiss() } }
            .onChange(of: phase) { _, value in if value == .closed { dismiss() } }
        }
    }
}

private enum ComposerPhase { case loading, editing, closed, failed }

private struct ComposerWebView: UIViewRepresentable {
    let store: WKWebsiteDataStore
    var preparedMedia: URL? = nil
    @Binding var phase: ComposerPhase

    func makeCoordinator() -> Coordinator { Coordinator(phase: $phase, preparedMedia: preparedMedia) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = store
        config.defaultWebpagePreferences.preferredContentMode = .desktop
        let view = WKWebView(frame: .zero, configuration: config)
        view.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"
        view.navigationDelegate = context.coordinator
        if preparedMedia != nil { view.uiDelegate = context.coordinator }
        view.load(URLRequest(url: Browser.home))
        context.coordinator.observe(view)
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {}
    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
        coordinator.poll?.cancel()
        view.stopLoading()
    }

    @MainActor final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        let phase: Binding<ComposerPhase>
        var poll: Task<Void, Never>?
        let preparedMedia: URL?
        init(phase: Binding<ComposerPhase>, preparedMedia: URL?) {
            self.phase = phase
            self.preparedMedia = preparedMedia
        }

        @available(iOS 18.4, *)
        func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
                     initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void) {
            guard frame.isMainFrame, frame.securityOrigin.protocol == "https",
                  frame.securityOrigin.host == "www.instagram.com", phase.wrappedValue == .editing,
                  let preparedMedia, FileManager.default.isReadableFile(atPath: preparedMedia.path) else {
                completionHandler(nil)
                return
            }
            completionHandler([preparedMedia])
        }

        func observe(_ view: WKWebView) {
            poll = Task { [weak view] in
                var opened = false
                var misses = 0
                let deadline = ContinuousClock.now + .seconds(30)
                while !Task.isCancelled, let view {
                    try? await Task.sleep(for: .milliseconds(400))
                    guard !Task.isCancelled else { return }
                    let state = try? await view.callAsyncJavaScript(Self.inspect, arguments: ["opening": !opened], in: nil, contentWorld: .defaultClient)
                    guard !Task.isCancelled else { return }
                    if state as? String == "editor" {
                        opened = true
                        misses = 0
                        phase.wrappedValue = .editing
                    } else if opened {
                        misses += 1
                        if misses >= 3 { phase.wrappedValue = .closed; return }
                    } else if ContinuousClock.now >= deadline {
                        phase.wrappedValue = .failed
                        return
                    }
                }
            }
        }

        static let inspect = """
        if (location.origin !== 'https://www.instagram.com') return;
        const visible = el => el.getBoundingClientRect().width > 0 && el.getBoundingClientRect().height > 0;
        const dialogs = Array.from(document.querySelectorAll('[role="dialog"],dialog')).filter(visible);
        if (dialogs.some(d => !opening || /create new post|select from computer|drag photos and videos/i.test(d.innerText))) return 'editor';
        if (!opening || dialogs.length) return;
        const controls = Array.from(document.querySelectorAll('a,[role="button"],button')).filter(visible);
        const label = el => [el.innerText,el.getAttribute('aria-label'),el.querySelector('svg[aria-label]')?.getAttribute('aria-label')].map(x=>x?.trim().toLowerCase());
        const post = controls.find(el=>label(el).includes('post'));
        const create = controls.find(el=>label(el).some(x=>x==='create' || x==='new post'));
        const target = globalThis.didOpenCreate ? post : create;
        if (target && !globalThis.didClickPost) {
          if (globalThis.didOpenCreate) globalThis.didClickPost = true;
          globalThis.didOpenCreate = true;
          target.click();
        }
        """

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let frame = action.targetFrame, let url = action.request.url else { decisionHandler(.cancel); return }
            decisionHandler(!frame.isMainFrame || (url.scheme == "https" && url.host == "www.instagram.com" && url.path == "/") ? .allow : .cancel)
        }
    }
}
