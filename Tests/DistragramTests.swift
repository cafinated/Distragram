import XCTest
import WebKit
@testable import Distragram

@MainActor
final class DistragramTests: XCTestCase, WKScriptMessageHandler, WKNavigationDelegate {
    private var view: WKWebView!
    private var messages = [[String:String]]()
    private var loaded: XCTestExpectation?
    private let origin = "https://www.instagram.com"
    private func resource(_ name: String, _ ext: String) throws -> String {
        try String(contentsOf: XCTUnwrap(Bundle.main.url(forResource: name, withExtension: ext)), encoding: .utf8)
    }

    func testRoutes() throws {
        let rules = try JSONDecoder().decode(Rules.self, from: Data(resource("Rules", "json").utf8))
        let cases: [(String, Rules.Route)] = [
            ("/", .social), ("/direct/t/123", .social), ("/stories/friend/123/", .social),
            ("/accounts/login/", .social), ("/challenge/", .social), ("/accounts/activity/", .social),
            ("/friend/reels/", .social), ("/p/abc/", .social), ("/reels", .blocked), ("/reels/?q=yes", .blocked),
            ("/reel/a_1-2/", .reel("a_1-2")), ("/reels/X/", .reel("X")), ("/friend/reel/X/", .reel("X")),
            ("/reels/audio/123/", .blocked), ("/reels/trending", .blocked), ("/explore/?q=x", .blocked),
            ("/explore/tags/example/", .blocked), ("/%65xplore/", .blocked), ("/reels%2Faudio/", .blocked),
            ("/explorer/", .social), ("/reel/123/extra", .blocked), ("/reels/%252F", .blocked)
        ]
        for (path, expected) in cases { XCTAssertEqual(rules.route(URL(string: origin + path)!), expected, path) }
        for bad in ["http://www.instagram.com/", "https://www.instagram.com:444/", "https://other@instagram.com/", "javascript:alert(1)", "file:///tmp/test"] {
            XCTAssertEqual(rules.route(URL(string: bad)!), .blocked)
        }
        XCTAssertEqual(rules.route(URL(string:"https://instagram.com.example.org/")!), .external)
        XCTAssertEqual(rules.route(URL(string:"https://accountscenter.instagram.com/")!), .auth)
    }

    private func fixture(_ html: String, path: String = "/", code: String? = nil) async throws {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.userContentController.add(self, contentWorld: .defaultClient, name: "focus")
        let encoded = try JSONEncoder().encode(code)
        let source = "(() => {const rules = \(try resource("Rules","json"));const selectedCode = \(String(decoding:encoded,as:UTF8.self));\n\(try resource("Filter","js"))\n})();"
        config.userContentController.addUserScript(.init(source: source,injectionTime:.atDocumentStart,forMainFrameOnly:true,in:.defaultClient))
        view = WKWebView(frame:CGRect(x:0,y:0,width:390,height:844),configuration:config)
        // Rendering callbacks need an on-screen view, just like the production web surface.
        if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first,
           let window = scene.windows.first(where: { $0.isKeyWindow }) ?? scene.windows.first {
            window.addSubview(view)
        }
        view.navigationDelegate = self
        loaded = expectation(description:"Local fixture loaded")
        view.loadHTMLString("<meta name='viewport' content='width=device-width'><meta http-equiv='Content-Security-Policy' content=\"default-src 'none'; style-src 'unsafe-inline'; media-src blob:\">" + html, baseURL:URL(string:origin + path)!)
        await fulfillment(of:[loaded!],timeout:10)
        try await settle()
    }
    private func settle() async throws { try await Task.sleep(for:.milliseconds(220)) }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { loaded?.fulfill(); loaded = nil }
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        if let data = message.body as? [String:String] { messages.append(data) }
    }
    private func js(_ code:String) async throws -> Any? { try await view.evaluateJavaScript(code) }

    func testDynamicFeedAndRecycledArticles() async throws {
        try await fixture("<article id='friend'><p>Suggested for you</p></article>")
        _ = try await js("document.body.insertAdjacentHTML('beforeend','<article id=s><header><span>Suggested for you</span></header></article>');true")
        try await settle()
        let hidden = try await js("s.hasAttribute('data-so-hidden') && !friend.hasAttribute('data-so-hidden')")
        XCTAssertEqual(hidden as? Bool,true)
        _ = try await js("s.querySelector('span').textContent='Friend';true")
        try await settle()
        let restored = try await js("!s.hasAttribute('data-so-hidden')")
        XCTAssertEqual(restored as? Bool,true)
    }
    func testDMRepeatAndExplore() async throws {
        try await fixture("<a id='r' href='/reels/A/'>Watch</a><a id='e' href='/explore/'>Explore</a>",path:"/direct/t/fixture/")
        _ = try await js("r.click();r.click();e.click();true")
        try await settle()
        XCTAssertEqual(messages.map{$0["action"]},["open","open","search"])
        let path = try await js("location.pathname")
        XCTAssertEqual(path as? String,"/direct/t/fixture/")
    }
    func testAmbiguousOverlay() async throws {
        try await fixture("<div role='dialog' aria-label='Reels' id='overlay'><video></video></div>",path:"/direct/t/fixture/")
        try await Task.sleep(for: .milliseconds(3300))
        let hidden = try await js("overlay.hasAttribute('data-so-hidden')")
        XCTAssertEqual(hidden as? Bool,true)
        XCTAssertEqual(messages.last?["action"],"overlay")
    }
    func testCarouselAndStoryGesturesSurvive() async throws {
        try await fixture("<div role='dialog' id='story'><video></video><a href='/reel/A/'>Shared by friend</a></div>",path:"/stories/friend/1/")
        let intact = try await js("!story.hasAttribute('data-so-hidden') && story.dispatchEvent(new Event('touchmove',{bubbles:true,cancelable:true}))")
        XCTAssertEqual(intact as? Bool,true)
        XCTAssertTrue(messages.isEmpty)
    }
    func testCollectionsAndSingleLinksAfterHistoryChange() async throws {
        try await fixture("<a id='c' href='/reels/audio/123/'>Audio collection</a><a id='p' href='/friend/reel/A/'>A</a>")
        let stayed = try await js("history.pushState({},'', '/friend/');c.click();p.click();location.pathname")
        try await settle()
        XCTAssertEqual(stayed as? String,"/friend/")
        XCTAssertEqual(messages.compactMap{$0["code"]},["A"])
    }
    func testAccountResultsAndEqualTabSlots() async throws {
        try await fixture("<input type=search><a id='person' href='/another.account/'>Another Account</a><a id='tag' href='/explore/tags/name/'>Name</a><a id='ai' href='/ai/'>AI</a><a id='tile' href='/reel/X/'>Clip</a>",path:"/explore/search/")
        _ = try await js("let f=document.querySelector('input');f.value='an';f.dispatchEvent(new Event('input',{bubbles:true}));true")
        let results = try await js("Array.from(document.querySelectorAll('[data-so-account]'),a=>a.id)")
        XCTAssertEqual(results as? [String],["person"])
        _ = try await js("history.replaceState({},'', '/');document.body.innerHTML='<nav><div><a href=/ >Home</a></div><div><a href=/reels/>Reels</a></div><div><a href=/explore/>Search</a></div></nav>';true")
        try await settle()
        let slots = try await js("document.querySelectorAll('[data-so-slot]').length===2 && getComputedStyle(document.querySelector('[data-so-reel-slot]')).display==='none'")
        XCTAssertEqual(slots as? Bool,true)
    }
    func testDMBlobVideoPlaysAndStopsAtEnd() async throws {
        try await fixture("<div role='dialog' aria-label='Reels'><video playsinline muted style='width:100vw;height:100vh'></video><video style='display:none'></video></div>",path:"/direct/t/fixture/")
        let clip = try Data(contentsOf:XCTUnwrap(Bundle(for:Self.self).url(forResource:"fixture",withExtension:"mp4"))).base64EncodedString()
        _ = try await js("const v=document.querySelector('video');v.src=URL.createObjectURL(new Blob([Uint8Array.from(atob('"+clip+"'),c=>c.charCodeAt(0))],{type:'video/mp4'}));v.load();true")
        try await settle()
        XCTAssertEqual(messages.last?["action"],"inline")
        _ = try await js("window.fixtureEnded=false;v.play().then(()=>{},()=>{});true")
        try await Task.sleep(for:.seconds(2))
        let stopped = try await js("v.ended && v.matches(':popover-open') && document.querySelectorAll('video')[1].paused")
        XCTAssertEqual(stopped as? Bool,true)
        let swipe = try await js("v.dispatchEvent(new Event('touchmove',{bubbles:true,cancelable:true}))")
        XCTAssertEqual(swipe as? Bool,false)
        _ = try await js("v.remove();true")
        try await settle()
        XCTAssertEqual(messages.last?["action"],"changed")
    }
    func testOrdinaryChatVideoStaysVisible() async throws {
        try await fixture("<div role='dialog' id='chat'><video></video><p>Video attachment</p></div>",path:"/direct/t/fixture/")
        let visible = try await js("!chat.hasAttribute('data-so-hidden')")
        XCTAssertEqual(visible as? Bool,true)
        XCTAssertTrue(messages.isEmpty)
    }
    func testSelectedMetadataOnly() async throws {
        try await fixture("<meta property='og:url' content='https://www.instagram.com/reel/A/'><meta property='og:video' content='https://scontent.cdninstagram.com/test.mp4'>",path:"/reel/A/",code:"A")
        XCTAssertEqual(messages.last?["source"],"https://scontent.cdninstagram.com/test.mp4")
    }
    func testNoBindingToUnrelatedOrExternalVideo() async throws {
        try await fixture("<meta property='og:url' content='https://www.instagram.com/reel/B/'><meta property='og:video' content='https://scontent.cdninstagram.com/wrong.mp4'><video></video>",path:"/reel/A/",code:"A")
        XCTAssertTrue(messages.isEmpty)
        _ = try await js("document.querySelector('[property=\"og:video\"]').content='https://cdninstagram.com.fixture.invalid/a';document.querySelector('[property=\"og:url\"]').content=location.href;true")
        try await settle()
        XCTAssertTrue(messages.isEmpty)
    }
}
