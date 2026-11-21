import XCTest
import WebKit
import AVFoundation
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

    func testPhotoDraftRendersStoryCropAndRotation() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let source = UIGraphicsImageRenderer(size: CGSize(width: 320, height: 180), format: format).image { renderer in
            UIColor.blue.setFill()
            renderer.fill(CGRect(x: 0, y: 0, width: 320, height: 180))
        }
        let story = try XCTUnwrap(PhotoEdits(crop: .story, text: "A story").render(source, maxSide: 160))
        XCTAssertEqual(story.size, CGSize(width: 90, height: 160))
        let rotated = try XCTUnwrap(PhotoEdits(turns: 1).render(source, maxSide: 500))
        XCTAssertEqual(rotated.size, CGSize(width: 180, height: 320))
        XCTAssertEqual(source.size, CGSize(width: 320, height: 180))
    }

    func testVideoDraftExportsRequestedRange() async throws {
        let input = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "fixture", withExtension: "mp4"))
        let video = try await DraftVideo(url: input)
        let output = try await video.export(start: 0.25, end: 0.5, music: nil, musicStart: 0,
                                            originalVolume: 0, musicVolume: 1)
        defer { MediaDraftEditor.remove(output) }
        let result = AVURLAsset(url: output)
        let duration = try await result.load(.duration).seconds
        let tracks = try await result.loadTracks(withMediaType: .video)
        XCTAssertEqual(duration, video.duration / 4, accuracy: 0.1)
        XCTAssertEqual(tracks.count, 1)
    }

    func testStoryVideoExportsPortraitFramingAndAudio() async throws {
        let input = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "fixture", withExtension: "mp4"))
        let video = try await DraftVideo(url: input)
        let output = try await video.export(start: 0, end: 0.25, music: input, musicStart: 1,
                                            originalVolume: 0, musicVolume: 0.5, crop: .story)
        defer { MediaDraftEditor.remove(output) }
        let result = AVURLAsset(url: output)
        let tracks = try await result.loadTracks(withMediaType: .video)
        let track = try XCTUnwrap(tracks.first)
        let size = try await track.load(.naturalSize)
        let audioTracks = try await result.loadTracks(withMediaType: .audio)
        XCTAssertEqual(size, CGSize(width: 36, height: 64))
        XCTAssertEqual(audioTracks.count, 1)
    }

    func testPhotoInkRendersAndCanBeRemoved() throws {
        let source = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).image { renderer in
            UIColor.black.setFill()
            renderer.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        }
        var edits = PhotoEdits()
        let baseline = try XCTUnwrap(edits.render(source, maxSide: 64)?.pngData())
        edits.strokes.append(.init(ink: .white, points: [CGPoint(x: 0.2, y: 0.2), CGPoint(x: 0.8, y: 0.8)]))
        let marked = try XCTUnwrap(edits.render(source, maxSide: 64)?.pngData())
        XCTAssertNotEqual(marked, baseline)
        edits.strokes.removeLast()
        XCTAssertEqual(edits.render(source, maxSide: 64)?.pngData(), baseline)
    }

    func testStoryPairingAcceptsOnlyPrivateMacAddressesAndValidSecrets() throws {
        func code(host: String, token: String = String(repeating: "x", count: 43)) throws -> String {
            try JSONSerialization.data(withJSONObject: [
                "host": host, "token": token, "pin": String(repeating: "a", count: 64)
            ]).base64EncodedString()
        }
        XCTAssertEqual(StoryPairing.decode(try code(host: "192.168.1.7"))?.host, "192.168.1.7")
        XCTAssertNotNil(StoryPairing.decode(try code(host: "172.31.0.20")))
        for host in ["172.32.0.20", "127.0.0.1", "8.8.8.8", "192.168.1.7@other.example", "story.example"] {
            XCTAssertNil(StoryPairing.decode(try code(host: host)))
        }
        XCTAssertNil(StoryPairing.decode(try code(host: "192.168.1.7", token: "short")))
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
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.userContentController.add(self, contentWorld: .defaultClient, name: "focus")
        let encoded = try JSONEncoder().encode(code)
        let source = "(() => {const rules = \(try resource("Rules","json"));const selectedCode = \(String(decoding:encoded,as:UTF8.self));\n\(try resource("Playback","js"))\n\(try resource("Filter","js"))\n})();"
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
        func command(_ name: String, _ value: Double = 0) async throws {
            let _: Any? = try await view.callAsyncJavaScript("await globalThis.reelCommand(name,value);return true",
                arguments:["name":name,"value":value],in:nil,in:.defaultClient)
        }
        try await command("unmute")
        try await command("toggle")
        for _ in 0..<20 {
            if try await js("v.currentTime>0") as? Bool == true { break }
            try await settle()
        }
        let playing = try await js("!v.muted && !v.paused && v.currentTime>0")
        XCTAssertEqual(playing as? Bool,true)
        try await command("mute")
        let muted = try await js("v.muted")
        XCTAssertEqual(muted as? Bool,true)
        try await command("toggle")
        let paused = try await js("v.paused")
        XCTAssertEqual(paused as? Bool,true)
        for (name,value,expected) in [("seek",2.0,2.0),("skip",10,12),("skip",-10,2),("seek",8,8),("seek",3,3)] {
            try await command(name,value)
            try await settle()
            let time = try await js("v.currentTime")
            XCTAssertEqual(try XCTUnwrap(time as? Double),expected,accuracy:0.15)
        }
        try await command("unmute")
        try await command("seek",13.5)
        try await command("toggle")
        for _ in 0..<30 {
            if try await js("v.ended") as? Bool == true { break }
            try await settle()
        }
        let stopped = try await js("v.ended && v.matches(':popover-open') && document.querySelectorAll('video')[1].paused")
        XCTAssertEqual(stopped as? Bool,true)
        let swipe = try await js("v.dispatchEvent(new Event('touchmove',{bubbles:true,cancelable:true}))")
        XCTAssertEqual(swipe as? Bool,false)
        _ = try await js("v.remove();true")
        try await settle()
        XCTAssertEqual(messages.last?["action"],"changed")
    }
    func testNativeTransportWithAudio() async throws {
        let browser = Browser()
        let web = try XCTUnwrap(browser.web)
        let window = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first)
        web.frame = window.bounds
        window.addSubview(web)
        defer { web.removeFromSuperview(); browser.dispose() }
        let clip = try Data(contentsOf:XCTUnwrap(Bundle(for:Self.self).url(forResource:"fixture",withExtension:"mp4"))).base64EncodedString()
        web.loadHTMLString("""
            <meta name="viewport" content="width=device-width"><div role="dialog" aria-label="Reels">
            <video muted playsinline style="width:100vw;height:100vh"></video></div>
            <script>const v=document.querySelector('video');v.src=URL.createObjectURL(new Blob([Uint8Array.from(atob('\(clip)'), c=>c.charCodeAt(0))],{type:'video/mp4'}));v.load();</script>
            """, baseURL:URL(string:origin+"/direct/t/fixture/"))
        for _ in 0..<25 {
            if browser.transport?.end ?? 0 > 12 { break }
            try await settle()
        }
        XCTAssertTrue(browser.inlineReel)
        XCTAssertGreaterThan(try XCTUnwrap(browser.transport?.end),12)
        browser.activateTransport()
        browser.command("toggle")
        for _ in 0..<25 {
            if browser.transport?.time ?? 0 > 0.2 { break }
            try await settle()
        }
        XCTAssertEqual(browser.transport?.muted,false)
        XCTAssertEqual(browser.transport?.paused,false)
        XCTAssertGreaterThan(try XCTUnwrap(browser.transport?.time),0.2)
        // Measure the decoded tone in the simulator's Web Audio output graph.
        let _: Any? = try await web.callAsyncJavaScript("""
            window.ctx=new AudioContext();window.meter=ctx.createAnalyser();
            window.source=ctx.createMediaElementSource(v);source.connect(meter);meter.connect(ctx.destination);
            await ctx.resume();return true;
            """,arguments:[:],in:nil,in:.page)
        var peak = 0.0
        for _ in 0..<15 {
            try await settle()
            let result = try await web.evaluateJavaScript("(()=>{const data=new Float32Array(meter.fftSize);meter.getFloatTimeDomainData(data);return Math.max(...data)})()")
            peak = max(peak,result as? Double ?? 0)
            if peak > 0.005 { break }
        }
        XCTAssertGreaterThan(peak,0.005,"Expected non-silent decoded audio")
        browser.command("toggle"); browser.command("mute")
        try await settle()
        XCTAssertEqual(browser.transport?.paused,true)
        XCTAssertEqual(browser.transport?.muted,true)
        browser.command("seek",9)
        try await settle()
        XCTAssertEqual(try XCTUnwrap(browser.transport?.time),9,accuracy:0.15)
        browser.command("seek",2)
        try await settle()
        XCTAssertEqual(try XCTUnwrap(browser.transport?.time),2,accuracy:0.15)
    }

    func testHomeTabClearsSecondaryPageContext() async throws {
        XCTAssertEqual(Browser.home.absoluteString,"https://www.instagram.com/")
        XCTAssertEqual(Browser.following.query,"variant=following")
        try await fixture("<nav><a id='home' href='/' aria-label='Home'>Home</a><button id='icon' aria-label='Home'></button></nav>",path:"/accounts/activity/")
        for path in ["/accounts/activity/","/notifications/","/direct/inbox/","/explore/search/","/friend/","/?variant=following"] {
            _ = try await js("history.replaceState({},'', '\(path)');home.click();true")
        }
        _ = try await js("icon.click();home.href='/?variant=following';home.click();true")
        try await settle()
        XCTAssertEqual(messages.compactMap{$0["action"]},Array(repeating:"home",count:8))
    }
    func testHeaderPlusCanOpenComposerAtHomeURL() async throws {
        try await fixture("""
            <nav><a id="create" href="/"><svg aria-label="New post"></svg></a></nav>
            <main></main>
            """,path:"/accounts/activity/")
        _ = try await js("""
            create.addEventListener('click', e => {
              e.preventDefault();
              history.pushState({}, '', '/');
              document.querySelector('main').innerHTML='<section role="dialog" aria-label="Create new post"><input type="file"></section>';
            });
            create.querySelector('svg').dispatchEvent(new MouseEvent('click',{bubbles:true,cancelable:true}));
            true
            """)
        try await settle()
        let open = try await js("location.pathname==='/' && !!document.querySelector('input[type=file]')")
        XCTAssertEqual(open as? Bool,true)
        XCTAssertFalse(messages.contains{$0["action"] == "home"})
    }

    func testMislabelledPlusBesideNotificationsUsesPostComposer() async throws {
        try await fixture("""
            <style>header,nav{position:fixed;right:0;height:48px;display:flex}header{top:0}nav{bottom:0}a{width:48px;height:48px}svg{width:24px;height:24px;margin:12px}</style>
            <header><a id='plus' href='/' aria-label='Home'><svg aria-label='Home'></svg></a><a href='/accounts/activity/'><svg aria-label='Notifications'></svg></a></header>
            <nav><a id='home' href='/' aria-label='Home'><svg aria-label='Home'></svg></a></nav>
            """)
        _ = try await js("plus.click();home.click();true")
        try await settle()
        XCTAssertEqual(messages.compactMap{$0["action"]},["createPost","home"])
    }

    func testHistoryOnlyHomeTransitionPreservesPageState() async throws {
        try await fixture("<header>Notifications</header>",path:"/accounts/activity/")
        _ = try await js("history.pushState({},'', '/');dispatchEvent(new PopStateEvent('popstate'));true")
        try await settle()
        _ = try await js("document.body.append(document.createElement('div'));true")
        try await settle()
        XCTAssertTrue(messages.isEmpty)
    }

    func testAdsFollowButtonsAndCaption() async throws {
        try await fixture("""
          <article id='a'><header><span>Spon<span>sored</span></span></header></article>
          <div role='article' id='s'><header><button><span>Follow</span></button></header></div>
          <article id='friend'><p><span>Sponsored</span></p><button>Like</button></article>
          <article id='geo'><div><span>Ad</span></div><video style='width:260px'></video></article>
          """)
        _ = try await js("document.body.append(document.createElement('div'));true")
        try await settle()
        let hidden = try await js("Array.from(document.querySelectorAll('[data-so-hidden]'), el=>el.id)")
        XCTAssertEqual(hidden as? [String],["a","s","geo"])
    }

    func testProfileStoresAndRestore() throws {
        let suite = UUID().uuidString
        let prefs = try XCTUnwrap(UserDefaults(suiteName:suite))
        defer { prefs.removePersistentDomain(forName:suite) }
        let profiles = Profiles(defaults:prefs)
        XCTAssertNil(profiles.browser.store.identifier)
        profiles.add("Work")
        let work = profiles.selected
        XCTAssertEqual(profiles.browser.web?.configuration.websiteDataStore.identifier,work.id)
        profiles.add("Art")
        XCTAssertNotEqual(profiles.selected.id,work.id)
        profiles.select(work)
        let restored = Profiles(defaults:prefs)
        XCTAssertEqual(restored.selected,work)
        XCTAssertEqual(restored.items.count,3)
        restored.select(.original)
        XCTAssertNil(restored.browser.web?.configuration.websiteDataStore.identifier)
    }

    func testComposerPreviewSurvivesReelFiltering() async throws {
        try await fixture("<div role='dialog' aria-label='Create new post' id='editor' style='scroll-snap-type:y mandatory'><input id='file' type='file' accept='image/*,video/*' multiple><video style='width:100vw;height:100vh'></video><button>Edit</button></div>",path:"/")
        let editable = try await js("!editor.inert && !editor.hasAttribute('data-so-hidden') && !editor.hasAttribute('data-so-waiting') && file.multiple")
        XCTAssertEqual(editable as? Bool,true)
        _ = try await js("history.pushState({},'', '/create/story/');editor.removeAttribute('aria-label');file.remove();editor.append(document.createElement('canvas'));true")
        try await settle()
        let untouched = try await js("!editor.inert && !editor.hasAttribute('data-so-waiting')")
        XCTAssertEqual(untouched as? Bool,true)
        XCTAssertTrue(messages.isEmpty)
    }
    func testCaptureUsageDescriptionsAreBundled() {
        for key in ["NSCameraUsageDescription","NSMicrophoneUsageDescription","NSPhotoLibraryUsageDescription"] {
            XCTAssertFalse((Bundle.main.object(forInfoDictionaryKey:key) as? String ?? "").isEmpty,key)
        }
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
