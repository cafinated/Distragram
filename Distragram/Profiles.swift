import SwiftUI
import WebKit

struct Profile: Codable, Identifiable, Equatable {
    let id: UUID
    let name: String

    // Existing installs use the original default store, including their current login.
    static let original = Profile(id: UUID(uuidString: "00000000-0000-0000-0000-000000000000")!, name: "Main profile")
    var store: WKWebsiteDataStore { id == Self.original.id ? .default() : WKWebsiteDataStore(forIdentifier: id) }
}

@MainActor
final class Profiles: ObservableObject {
    @Published private(set) var items: [Profile]
    @Published private(set) var selected: Profile
    @Published private(set) var browser: Browser
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let saved = defaults.data(forKey: "profiles").flatMap { try? JSONDecoder().decode([Profile].self, from: $0) } ?? []
        let available: [Profile] = [.original] + saved.filter { $0.id != Profile.original.id }
        items = available
        let active = available.first { $0.id.uuidString == defaults.string(forKey: "activeProfile") } ?? .original
        selected = active
        browser = Browser(store: active.store)
    }

    func add(_ name: String) {
        let label = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !label.isEmpty else { return }
        let profile = Profile(id: UUID(), name: String(label.prefix(60)))
        items.append(profile)
        defaults.set(try? JSONEncoder().encode(Array(items.dropFirst())), forKey: "profiles")
        select(profile)
    }

    func select(_ profile: Profile) {
        guard profile.id != selected.id, items.contains(profile) else { return }
        browser.closeReel()
        browser.dispose()
        selected = profile
        defaults.set(profile.id.uuidString, forKey: "activeProfile")
        browser = Browser(store: profile.store)
    }
}
