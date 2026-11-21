import SwiftUI
import WebKit

@main
struct DistragramApp: App {
    @StateObject private var profiles = Profiles()
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            Root(browser: profiles.browser, profiles: profiles).id(profiles.selected.id)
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

private struct ReelControls: View {
    @ObservedObject var browser: Browser
    @State private var visible = true
    @State private var scrub: Double?
    let close: () -> Void

    private func timeLabel(_ seconds: Double) -> String {
        let n = Int(max(0, seconds))
        return String(format: "%d:%02d", n / 60, n % 60)
    }

    private func control(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.title3.bold()).frame(width: 44, height: 44)
                .background(.black.opacity(0.72), in: Circle())
        }.accessibilityLabel(label)
    }

    var body: some View {
        ZStack {
            if let state = browser.transport, browser.failure == nil {
                Button { visible.toggle() } label: {
                    Color.clear.contentShape(Rectangle())
                }.accessibilityLabel(visible ? "Hide playback controls" : "Show playback controls")
                if visible {
                    VStack {
                        Spacer()
                        HStack(spacing: 20) {
                            control("gobackward.10", "Back ten seconds") { browser.command("skip", -10) }
                                .disabled(state.end <= state.start)
                            control(state.paused ? "play.fill" : "pause.fill", state.paused ? "Play" : "Pause") { browser.command("toggle") }
                            control("goforward.10", "Forward ten seconds") { browser.command("skip", 10) }
                                .disabled(state.end <= state.start)
                        }
                        Spacer()
                        HStack {
                            Text(timeLabel(scrub ?? state.time))
                            if state.end > state.start {
                                Slider(value: Binding(get: { min(state.end,max(state.start,scrub ?? state.time)) },
                                    set: { value in
                                        scrub = value
                                        browser.command("seek", value)
                                    }), in: state.start...state.end, onEditingChanged: { editing in
                                        if !editing { scrub = nil }
                                    }).accessibilityLabel("Reel position")
                            } else { Spacer(); Text("Loading timeline").font(.caption); Spacer() }
                            Text(timeLabel(state.duration))
                            control(state.muted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                                    state.muted ? "Unmute" : "Mute") { browser.command(state.muted ? "unmute" : "mute") }
                        }.font(.caption.monospacedDigit()).padding(.horizontal, 10)
                            .background(.black.opacity(0.75), in: Capsule()).padding()
                    }
                }
            }
            VStack {
                control("xmark", "Close Reel", close).padding(.top, 6)
                Spacer()
            }
        }.foregroundStyle(.white).tint(.white)
            .onChange(of: browser.transport != nil, initial: true) { _, available in
                if available { browser.activateTransport() }
            }
    }
}

private struct Root: View {
    @ObservedObject var browser: Browser
    @ObservedObject var profiles: Profiles
    @State private var clear = false
    @State private var draft: MediaDraftEditor.Destination?
    @State private var storyPairingCode = ""
    @State private var showMenu = false
    @State private var showingProfiles = false
    @State private var label = ""
    @AppStorage("menuOnLeft") private var onLeft = false
    @AppStorage("menuVerticalFraction") private var fraction = 0.5
    @GestureState private var drag = CGSize.zero

    var body: some View {
        Pane(browser: browser)
            .overlay {
                if !browser.inlineReel {
                    GeometryReader { geometry in
                        let width = geometry.size.width
                        let travel = max(1, geometry.size.height - 48)
                        let x = onLeft ? 22.0 : width - 22
                        let y = 24 + travel * fraction
                        Image(systemName: onLeft ? "chevron.right" : "chevron.left").font(.caption.bold())
                                .frame(width: 22, height: 40).background(.regularMaterial, in: Capsule())
                                .frame(width: 44, height: 48, alignment: onLeft ? .leading : .trailing).contentShape(Rectangle())
                            .accessibilityLabel("Distragram menu")
                            .accessibilityAddTraits(.isButton)
                            .accessibilityAction { showMenu = true }
                            .accessibilityHint("Drag to move this button to either screen edge.")
                            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .global)
                                .updating($drag) { change, state, _ in state = change.translation }
                                .onEnded { change in
                                    if hypot(change.translation.width,change.translation.height) < 9 {
                                        showMenu = true
                                        return
                                    }
                                    onLeft = x + change.translation.width < width / 2
                                    fraction = min(1,max(0,(y + change.translation.height - 24) / travel))
                                })
                            .position(x:min(width - 22,max(22,x + drag.width)), y:min(travel + 24,max(24,y + drag.height)))
                    }
                }
            }
            .confirmationDialog("Distragram", isPresented: $showMenu) {
                Button("Back", systemImage: "chevron.backward") {
                    if let web = browser.web, web.canGoBack { web.goBack() } else { browser.go(Browser.home) }
                }
                Button("Create post", systemImage: "plus.square") { browser.showPostEditor = true }
                Button("Switch profile", systemImage: "person.2") { showingProfiles = true }
                Button("Search profiles", systemImage: "magnifyingglass") { browser.searchAccounts() }
                Button("Home", systemImage: "house") { browser.go(Browser.home) }
                Button("Following feed", systemImage: "person.2.crop.square.stack") { browser.go(Browser.following) }
                Button("Messages", systemImage: "paperplane") { browser.go(URL(string:"https://www.instagram.com/direct/inbox/")!) }
                Button("Reload", systemImage: "arrow.clockwise") { browser.go(browser.web?.url ?? Browser.home) }
                Button("Clear this profile’s site data", systemImage: "trash", role: .destructive) { clear = true }
            }
            .confirmationDialog("Create", isPresented: $browser.chooseCreation, titleVisibility: .visible) {
                Button("Edit post") { draft = .post }
                Button("Edit story") { draft = .story }
                Button("Post with Instagram web editor") { browser.showPostEditor = true }
            }
            .sheet(item: $draft) { destination in
                MediaDraftEditor(destination: destination, store: browser.store, storyPairingCode: $storyPairingCode)
            }
            .sheet(isPresented: $browser.showPostEditor) {
                PostEditor(store: browser.store)
            }
            .sheet(isPresented: $showingProfiles) {
                NavigationStack {
                    Form {
                        Section("Profiles on this iPhone") {
                            ForEach(profiles.items) { profile in
                                Button {
                                    showingProfiles = false
                                    profiles.select(profile)
                                } label: {
                                    HStack {
                                        Text(profile.name)
                                        Spacer()
                                        if profiles.selected == profile { Image(systemName:"checkmark") }
                                    }
                                }
                            }
                        }
                        Section("Add a profile") {
                            TextField("Profile nickname", text: $label)
                            Button("Add and sign in") {
                                showingProfiles = false
                                profiles.add(label)
                                label = ""
                            }.disabled(label.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                        }
                    }.navigationTitle("Switch profile")
                        .toolbar { Button("Done") { showingProfiles = false } }
                }.presentationDetents([.large])
            }
        .overlay {
            if browser.inlineReel {
                ReelControls(browser: browser) { browser.go(browser.web?.url ?? Browser.home) }
            }
        }
        .fullScreenCover(isPresented: Binding(get: { browser.reel != nil }, set: { if !$0 { browser.closeReel() } })) {
            if let reel = browser.reel {
                Pane(browser: reel)
                    .overlay { ReelControls(browser: reel) { browser.closeReel() } }

            }
        }
        .confirmationDialog("Clear your Distragram session?", isPresented: $clear) {
            Button("Clear login and site data", role: .destructive) { Task { await browser.clearSession() } }
        } message: { Text("Clears the login and website data for the selected profile on this iPhone.") }
        .alert("Open in browser?", isPresented: Binding(get: { browser.external != nil }, set: { if !$0 { browser.external = nil } }), presenting: browser.external) { url in
            Button("Open") { UIApplication.shared.open(url) }; Button("Cancel", role: .cancel) {}
        } message: { url in Text(url.host ?? "") }
        .alert("Reel unavailable", isPresented: Binding(get: { browser.notice != nil }, set: { if !$0 { browser.notice = nil } })) {
            Button("Return") { browser.go(browser.web?.url ?? Browser.home) }
        } message: { Text(browser.notice ?? "") }
    }

}
