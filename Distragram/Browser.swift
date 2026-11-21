import SwiftUI
import WebKit
import AVFAudio

struct Transport {
    var paused = true, muted = false
    var time = 0.0, duration = 0.0, start = 0.0, end = 0.0
}

@MainActor
final class Browser: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, UIGestureRecognizerDelegate {
    static let home = URL(string: "https://www.instagram.com/")!
    @Published var chooseCreation = false
    @Published var showPostEditor = false
    static let following = URL(string: "https://www.instagram.com/?variant=following")!
    @Published private(set) var web: WKWebView?
    @Published private(set) var player: WKWebView?
    @Published var reel: Browser?
    @Published var inlineReel = false
    func searchAccounts() { go(URL(string: "https://www.instagram.com/explore/search/")!) }
    @Published var external: URL?
    @Published var notice: String?
    @Published var failure: String?
    @Published var ready = false
    @Published var loading = true
    @Published private(set) var transport: Transport?
    private var volumeObservation: NSKeyValueObservation?
    private var playbackScript = ""

    func command(_ name: String, _ value: Double = 0) {
        (player ?? web)?.callAsyncJavaScript("await globalThis.reelCommand?.(name,value);return true", arguments: ["name":name,"value":value], in:nil, in:.defaultClient) { [weak self] result in
            if case .failure = result, name == "toggle" {
                self?.notice = "Playback couldn’t start. Try the play button again."
            }
        }
    }

    func activateTransport() {
        guard volumeObservation == nil else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback)
        try? session.setActive(true)
        volumeObservation = session.observe(\.outputVolume, options: [.old,.new]) { [weak self] _, change in
            guard let old = change.oldValue, let new = change.newValue, new > old else { return }
            Task { @MainActor in self?.command("unmute") }
        }
        command("unmute")
    }

    func stopTransport() {
        let active = volumeObservation != nil
        volumeObservation = nil
        transport = nil
        if active { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
    }

    let code: String?
    private var rules: Rules?
    private var restoreAfterOverlay = false
    private var observation: NSKeyValueObservation?
    private var deadline: Task<Void, Never>?
    private var retryURL: URL

    let store: WKWebsiteDataStore

    init(code: String? = nil, store: WKWebsiteDataStore? = nil) {
        self.store = store ?? .default()
        self.code = code
        retryURL = code.map { URL(string: "https://www.instagram.com/reel/")!.appendingPathComponent($0) } ?? Self.home
        super.init()
        start(navigate: ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil)
    }

    private func start(navigate: Bool = true) {
        do {
            guard let configFile = Bundle.main.url(forResource: "Rules", withExtension: "json"),
                  let transportFile = Bundle.main.url(forResource: "Playback", withExtension: "js"),
                  let scriptFile = Bundle.main.url(forResource: "Filter", withExtension: "js") else {
                throw CocoaError(.fileNoSuchFile)
            }
            let data = try Data(contentsOf: configFile)
            rules = try JSONDecoder().decode(Rules.self, from: data)
            playbackScript = try String(contentsOf: transportFile, encoding: .utf8)
            let script = try playbackScript + "\n" + String(contentsOf: scriptFile, encoding: .utf8)
            let selection = try JSONEncoder().encode(code)
            let source = "(() => {const rules = \(String(decoding: data, as: UTF8.self)); const selectedCode = \(String(decoding: selection, as: UTF8.self));\n\(script)\n})();"
            let config = WKWebViewConfiguration()
            config.websiteDataStore = store
            config.allowsInlineMediaPlayback = true
            config.mediaTypesRequiringUserActionForPlayback = code == nil ? .audio : .all
            config.allowsPictureInPictureMediaPlayback = code == nil
            config.userContentController.addUserScript(WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .defaultClient))
            config.userContentController.add(WeakHandler(self), contentWorld: .defaultClient, name: "focus")
            let view = WKWebView(frame: .zero, configuration: config)
            view.navigationDelegate = self
            view.uiDelegate = self
            view.allowsLinkPreview = false
            if code == nil {
                let edge = UIScreenEdgePanGestureRecognizer(target: self, action: #selector(openCreationFromEdge))
                edge.edges = .left
                edge.delegate = self
                view.addGestureRecognizer(edge)
            }
            web = view
            observation = view.observe(\.url, options: [.new]) { [weak self] _, _ in
                Task { @MainActor in self?.checkLocation() }
            }
            if navigate { retry() }
        } catch { failure = "The bundled filters could not be loaded. Rebuild Distragram."; loading = false }
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let url = web?.url else { return false }
        return !inlineReel && reel == nil && !loading && failure == nil &&
            url.path == "/" && rules?.hosts.contains(url.host ?? "") == true
    }

    @objc private func openCreationFromEdge(_ gesture: UIScreenEdgePanGestureRecognizer) {
        if gesture.state == .ended && gesture.translation(in: web).x >= 50 {
            chooseCreation = true
        }
    }

    func retry() {
        guard let web else { return }
        stopTransport()
        player?.pauseAllMediaPlayback()
        player = nil
        failure = nil
        loading = true
        ready = false
        web.load(URLRequest(url: retryURL))
        if code != nil {
            deadline?.cancel()
            deadline = Task { [weak self] in
                try? await Task.sleep(for: .seconds(18))
                guard !Task.isCancelled, let self, !self.ready else { return }
                self.unavailable()
            }
        }
    }

    func go(_ url: URL) { inlineReel = false; retryURL = url; retry() }

    private func checkLocation() {
        guard let view = web, let url = view.url, let rules else { return }
        if let code {
            if rules.route(url) != .reel(code) { unavailable() }
        } else if rules.route(url) != .auth {
            view.evaluateJavaScript("globalThis.socialOnlyCheck?.()", in: nil, in: .defaultClient, completionHandler: nil)
        }
    }

    private func openReel(_ id: String) {
        guard code == nil, reel == nil, id.utf8.count <= 128,
              id.range(of: "^[A-Za-z0-9_-]+$", options: .regularExpression) != nil else { return }
        reel = Browser(code: id, store: store)
    }

    func closeReel() {
        reel?.dispose()
        reel = nil
        if restoreAfterOverlay {
            restoreAfterOverlay = false
            if let url = web?.url { go(url) }
        }
    }

    private func unavailable() {
        stopTransport()
        deadline?.cancel()
        ready = false
        loading = false
        failure = "Instagram didn’t provide a playable video tied to this Reel. Close to return to where you were."
        web?.stopLoading()
        web?.pauseAllMediaPlayback()
    }

    func dispose() {
        deadline?.cancel()
        stopTransport()
        player?.pauseAllMediaPlayback()
        player = nil
        observation = nil
        web?.stopLoading()
        web?.pauseAllMediaPlayback()
        web?.navigationDelegate = nil
        web?.uiDelegate = nil
        web = nil
    }

    func clearSession() async {
        closeReel()
        dispose()
        await store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
        retryURL = Self.home
        failure = nil
        external = nil
        notice = nil
        start()
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        if let body = message.body as? [String:Any], body["action"] as? String == "transport",
           message.frameInfo.isMainFrame, let sender = message.webView,
           (sender === player || (sender === web && (inlineReel || (code != nil && ready)) && rules?.hosts.contains(message.frameInfo.securityOrigin.host) == true)),
           let paused = body["paused"] as? Bool, let muted = body["muted"] as? Bool,
           let time = body["time"] as? Double, let duration = body["duration"] as? Double,
           let start = body["start"] as? Double, let end = body["end"] as? Double {
            transport = Transport(paused:paused, muted:muted, time:time, duration:duration, start:start, end:end)
            return
        }
        if let player, message.webView === player, message.frameInfo.isMainFrame,
           let payload = message.body as? [String:String] {
            if payload["action"] == "loaded", failure == nil { ready = true; loading = false; deadline?.cancel() }
            if payload["action"] == "failed" { unavailable() }
            return
        }
        guard message.webView === web, message.frameInfo.isMainFrame,
              message.frameInfo.securityOrigin.protocol == "https",
              rules?.hosts.contains(message.frameInfo.securityOrigin.host) == true,
              let payload = message.body as? [String:String] else { return }
        switch (code, payload["action"]) {
        case (nil, "open"): if let id = payload["code"] { openReel(id) }
        case (nil, "overlayOpen"):
            if let id = payload["code"] { restoreAfterOverlay = true; openReel(id) }
        case (nil, "home"):
            if web?.url == Self.home { web?.reload() }
            else { go(Self.home) }
        case (nil, "createPost"): chooseCreation = true
        case (nil, "search"): searchAccounts()
        case (nil, "inline"): inlineReel = true
        case (.some, "inline"):
            guard let page = web?.url, rules?.route(page) == .reel(code!) else { return }
            ready = true; loading = false; deadline?.cancel()
        case (_, "changed"):
            if code == nil { notice = "The selected Reel changed. Return to your original page to choose another." }
            else { unavailable() }
        case (nil, "overlay"): notice = "This viewer doesn’t identify one Reel. Use its permalink or return to your conversation."
        case (.some, "media"):
            guard failure == nil, player == nil, let page = web?.url, rules?.route(page) == .reel(code!),
                  let raw = payload["source"], let media = URL(string: raw), let host = media.host?.lowercased(),
                  media.scheme == "https", media.user == nil, media.password == nil,
                  media.port == nil || media.port == 443,
                  rules?.mediaDomains.contains(where: { host == $0 || host.hasSuffix("." + $0) }) == true else { return }
            showPlayer(media, page: page)
        case (.some, "unavailable"): unavailable()
        default: break
        }
    }

    // This document contains one fixed source and native media controls. Instagram's
    // page, event handlers, related links and overlays cannot run in this view.
    private func showPlayer(_ url: URL, page: URL) {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = store
        config.allowsInlineMediaPlayback = true
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        config.mediaTypesRequiringUserActionForPlayback = .all
        config.userContentController.add(WeakHandler(self), contentWorld: .defaultClient, name: "focus")
        let events = """
        const v = document.querySelector('video');
        const signal = action => window.webkit.messageHandlers.focus.postMessage({action});
        v.addEventListener('error', () => signal('failed'));
        v.addEventListener('loadedmetadata', () => signal('loaded'));
        globalThis.bindReelTransport(v, () => v.isConnected);
        if (v.error) signal('failed'); else if (v.readyState >= 1) signal('loaded');
        """
        config.userContentController.addUserScript(WKUserScript(source: playbackScript + "\n" + events, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: .defaultClient))
        let isolated = WKWebView(frame: .zero, configuration: config)
        isolated.allowsLinkPreview = false
        let src = url.absoluteString.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "\"", with: "&quot;").replacingOccurrences(of: "<", with: "&lt;")
        let html = """
        <!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; media-src https://*.cdninstagram.com https://cdninstagram.com https://*.fbcdn.net https://fbcdn.net https://*.instagram.com https://instagram.com; style-src 'unsafe-inline'">
        <style>html,body,video{width:100%;height:100%;margin:0;background:#000;display:block}</style>
        </head><body><video aria-label="Selected Reel" controls playsinline preload="metadata" src="\(src)"></video></body></html>
        """
        player = isolated
        web?.stopLoading()
        web?.pauseAllMediaPlayback()
        isolated.loadHTMLString(html, baseURL: page)
    }

    // Leave file input presentation to WebKit. iOS then offers the sources and
    // multi-selection supported by the page without copying media into app storage.
    func webView(_ view: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType,
                 decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        let instagramPage = view === web && code == nil && !inlineReel && frame.isMainFrame &&
            origin.protocol == "https" && rules?.hosts.contains(origin.host.lowercased()) == true
        decisionHandler(instagramPage ? .prompt : .deny)
    }

    func webView(_ view: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url, let rules else { decisionHandler(.cancel); return }
        let target = rules.route(url)
        if action.targetFrame?.isMainFrame == false {
            // Frames cannot become unfiltered, interactive Instagram browsing contexts.
            decisionHandler(target == .auth ? .allow : .cancel)
            return
        }
        if let code {
            let allowed = target == .reel(code) && (action.targetFrame != nil)
            decisionHandler(allowed ? .allow : .cancel)
            if !allowed { unavailable() }
            return
        }
        switch target {
        case .social, .auth:
            if action.targetFrame == nil {
                decisionHandler(.cancel)
                if action.sourceFrame.isMainFrame { view.load(action.request) }
            } else { decisionHandler(.allow) }
        case .reel(let id):
            decisionHandler(.cancel); openReel(id)
        case .blocked: decisionHandler(.cancel)
        case .external:
            decisionHandler(.cancel)
            if action.navigationType == .linkActivated && action.sourceFrame.isMainFrame { external = url }
        }
    }

    func webView(_ view: WKWebView, decidePolicyFor response: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        guard response.isForMainFrame, let url = response.response.url, let rules else { decisionHandler(.allow); return }
        let target = rules.route(url)
        let allowed = code.map { target == .reel($0) } ?? (target == .social || target == .auth)
        decisionHandler(allowed && response.canShowMIMEType ? .allow : .cancel)
    }

    func webView(_ view: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        stopTransport()
        inlineReel = false
        loading = true
        failure = nil
    }
    func webView(_ view: WKWebView, didFinish navigation: WKNavigation!) {
        if code == nil { loading = false; retryURL = view.url ?? Self.home }
    }
    func webView(_ view: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        guard (error as NSError).code != NSURLErrorCancelled && (error as NSError).code != 102 else { return }
        if code != nil { unavailable(); return }
        failure = "Instagram couldn’t load. Check your connection and try again."
        loading = false
    }
    func webView(_ view: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        webView(view, didFailProvisionalNavigation: navigation, withError: error)
    }
    func webViewWebContentProcessDidTerminate(_ view: WKWebView) {
        ready = false
        loading = false
        failure = "The web session paused. Reload to reconnect."
    }
}

@MainActor
private final class WeakHandler: NSObject, WKScriptMessageHandler {
    weak var browser: Browser?
    init(_ browser: Browser) { self.browser = browser }
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        browser?.userContentController(userContentController, didReceive: message)
    }
}
