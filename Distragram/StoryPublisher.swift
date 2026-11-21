import CryptoKit
import Foundation
import Security
import SwiftUI

struct StoryPairing: Decodable, Sendable {
    let host: String
    let pin: String
    let token: String

    static func decode(_ code: String) -> Self? {
        let compact = code.filter { !$0.isWhitespace }
        guard compact.count <= 1024, let bytes = Data(base64Encoded: compact),
              let pairing = try? JSONDecoder().decode(Self.self, from: bytes),
              isPrivateIPv4(pairing.host),
              pairing.pin.range(of: "^[a-f0-9]{64}$", options: .regularExpression) != nil,
              pairing.token.range(of: "^[A-Za-z0-9_-]{43}$", options: .regularExpression) != nil else { return nil }
        return pairing
    }

    private static func isPrivateIPv4(_ host: String) -> Bool {
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        let bytes = parts.compactMap { UInt8($0) }
        guard parts.count == 4, bytes.count == 4, bytes.map(String.init).joined(separator: ".") == host else { return false }
        return bytes[0] == 10 || (bytes[0] == 172 && (16...31).contains(bytes[1])) ||
            (bytes[0] == 192 && bytes[1] == 168)
    }
}

final class StoryCompanion: NSObject, URLSessionTaskDelegate, Sendable {
    let pairing: StoryPairing
    init(pairing: StoryPairing) { self.pairing = pairing }

    struct Reply: Decodable {
        let account: String?
        let storyID: String?
        let error: String?
    }

    func account() async throws -> String {
        let reply = try await request(path: "/account")
        guard let account = reply.account,
              account.range(of: "^[A-Za-z0-9._]{1,30}$", options: .regularExpression) != nil else {
            throw Failure("The Mac did not identify an Instagram account.")
        }
        return account
    }

    func publish(file: URL, account: String, operation: UUID) async throws {
        let reply = try await request(path: "/story", file: file, account: account, operation: operation)
        guard let id = reply.storyID, !id.isEmpty else {
            throw Failure("The Mac did not confirm the upload. Check your Story before trying again.")
        }
    }

    private func request(path: String, file: URL? = nil, account: String? = nil, operation: UUID? = nil) async throws -> Reply {
        var request = URLRequest(url: URL(string: "https://\(pairing.host):8765\(path)")!)
        request.setValue("Bearer \(pairing.token)", forHTTPHeaderField: "Authorization")
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 180
        configuration.timeoutIntervalForResource = 200
        configuration.waitsForConnectivity = false
        let session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let (data, response): (Data, URLResponse)
        if let file, let account, let operation {
            let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard (1...(100 * 1024 * 1024)).contains(size) else {
                throw Failure("Choose a Story file up to 100 MB.")
            }
            request.httpMethod = "POST"
            request.setValue(account, forHTTPHeaderField: "X-Story-Account")
            request.setValue(operation.uuidString, forHTTPHeaderField: "X-Story-Operation")
            request.setValue(file.pathExtension == "mp4" ? "video/mp4" : "image/jpeg", forHTTPHeaderField: "Content-Type")
            request.setValue(String(size), forHTTPHeaderField: "Content-Length")
            (data, response) = try await session.upload(for: request, fromFile: file)
        } else {
            request.timeoutInterval = 12
            (data, response) = try await session.data(for: request)
        }
        let payload = try? JSONDecoder().decode(Reply.self, from: data)
        guard (response as? HTTPURLResponse)?.statusCode == 200, let payload else {
            throw Failure(payload?.error ?? "The Story companion returned an unexpected response.")
        }
        return payload
    }

    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping @Sendable (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              challenge.protectionSpace.host == pairing.host,
              let trust = challenge.protectionSpace.serverTrust,
              let certificates = SecTrustCopyCertificateChain(trust) as? [SecCertificate],
              let leaf = certificates.first else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }
        let digest = SHA256.hash(data: SecCertificateCopyData(leaf) as Data)
            .map { String(format: "%02x", $0) }.joined()
        guard digest == pairing.pin else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }
        completionHandler(.useCredential, URLCredential(trust: trust))
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }

    struct Failure: LocalizedError {
        let message: String
        init(_ message: String) { self.message = message }
        var errorDescription: String? { message }
    }
}

struct StoryPublishSheet: View {
    let media: URL
    let operation: UUID
    @Binding var pairingCode: String
    let onPublished: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var companion: StoryCompanion?
    @State private var account: String?
    @State private var busy = false
    @State private var confirming = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField("Pairing code", text: $pairingCode)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .disabled(busy)
                    Button("Connect to Mac") { checkAccount() }
                        .disabled(busy || StoryPairing.decode(pairingCode) == nil)
                } footer: {
                    Text("Open Publish Distragram Stories on your Mac. Connect both devices to the same Wi-Fi and paste the pairing code shown on the Mac.")
                }
                if let account {
                    Section {
                        Text("@\(account)")
                        Button("Publish Story") { confirming = true }.disabled(busy)
                    } header: { Text("Instagram account") }
                }
                if busy { ProgressView(account == nil ? "Connecting…" : "Publishing…") }
                if let error { Text(error).foregroundStyle(.secondary) }
            }
            .navigationTitle("Publish Story")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Close") { dismiss() }.disabled(busy) }
            .interactiveDismissDisabled(busy)
            .onChange(of: pairingCode) { _, _ in companion = nil; account = nil; error = nil }
            .confirmationDialog("Publish to @\(account ?? "")?", isPresented: $confirming, titleVisibility: .visible) {
                Button("Publish Story") { publish() }
            } message: {
                Text("The Mac will send this draft to Instagram using the account shown above.")
            }
        }
    }

    private func checkAccount() {
        guard !busy, let pairing = StoryPairing.decode(pairingCode) else { return }
        busy = true
        error = nil
        account = nil
        let client = StoryCompanion(pairing: pairing)
        let code = pairingCode
        Task {
            defer { busy = false }
            do {
                let destination = try await client.account()
                guard code == pairingCode else { return }
                companion = client
                account = destination
            } catch {
                self.error = "Couldn’t connect. Check the pairing code, local network permission, and that the Mac companion is still open."
            }
        }
    }

    private func publish() {
        guard !busy, let companion, let account else { return }
        busy = true
        error = nil
        Task {
            defer { busy = false }
            do {
                try await companion.publish(file: media, account: account, operation: operation)
                onPublished()
                dismiss()
            } catch let failure as StoryCompanion.Failure {
                self.error = failure.message
            } catch {
                self.error = "The connection ended before the Mac confirmed publication. Check your Story before trying again."
            }
        }
    }
}
