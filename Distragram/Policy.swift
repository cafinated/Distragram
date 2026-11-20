import Foundation

struct Rules: Decodable {
    let hosts, authHosts, reelWords, collections, suggestions, mediaDomains: [String]
    enum Route: Equatable { case social, auth, reel(String), blocked, external }

    func route(_ url: URL) -> Route {
        guard url.scheme?.lowercased() == "https", url.user == nil, url.password == nil,
              url.port == nil || url.port == 443, let host = url.host?.lowercased() else { return .blocked }
        if authHosts.contains(host) { return .auth }
        guard hosts.contains(host) else { return .external }
        let path = url.standardized.path(percentEncoded: false)
        guard !path.contains("\\"), !path.contains("%") else { return .blocked }
        let parts = path.split(separator: "/").map(String.init)
        guard let first = parts.first else { return .social }
        if first.lowercased() == "explore" { return parts == ["explore", "search"] ? .social : .blocked }
        let index = reelWords.contains(first.lowercased()) ? 0 : 1
        if parts.indices.contains(index), reelWords.contains(parts[index].lowercased()) {
            if index == 1, parts.count == 2 { return .social } // Profile's Reel grid
            guard parts.count == index + 2, let code = parts.last,
                  !collections.contains(code.lowercased()),
                  code.range(of: "^[a-zA-Z0-9_-]+$", options: .regularExpression) != nil else { return .blocked }
            return .reel(code)
        }
        return .social
    }
}
