import Foundation
import CryptoKit

/// Each Local extension owns a random window token. Only an explicit click creates a request.
struct WindowFocus {
    let directory: URL
    init(root: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/MintDesk")) {
        directory = root.appendingPathComponent("Focus", isDirectory: true)
    }
    private struct Registration: Decodable {
        let pid: Int32
        let keys: [String]
    }
    enum Result: Equatable { case focused, unavailable, ambiguous, failed }

    private func registration(_ token: String) -> Registration? {
        guard token.utf8.count == 32, token.allSatisfy({ "0123456789abcdef".contains($0) }),
              let data = try? Data(contentsOf: directory.appendingPathComponent(token + ".window")),
              let record = try? JSONDecoder().decode(Registration.self, from: data),
              record.pid > 0, kill(record.pid, 0) == 0 else { return nil }
        return record
    }

    func request(project: String, ssh: Bool, token: String?) async -> Result {
        let target: String
        if ssh {
            guard let token, registration(token) != nil else { return .unavailable }
            target = token
        } else {
            // Match local workspace roots only. Never target a remote by its folder name.
            let bytes = Data(project.precomposedStringWithCanonicalMapping.utf8)
            let key = SHA256.hash(data: bytes).map { String(format:"%02x", $0) }.joined()
            let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
            let candidates = names.filter { $0.hasSuffix(".window") }
                .map { String($0.dropLast(7)) }.filter { registration($0)?.keys.contains(key) == true }
            guard let first = candidates.first else { return .unavailable }
            guard candidates.count == 1 else { return .ambiguous }
            target = first
        }
        let nonce = UUID().uuidString.lowercased().replacingOccurrences(of:"-",with:"")
        let file = directory.appendingPathComponent("\(target).\(nonce).request")
        let success = file.appendingPathExtension("ok"), failure = file.appendingPathExtension("failed")
        let fm = FileManager.default
        guard !Task.isCancelled, fm.createFile(atPath: file.path, contents: Data(),
              attributes: [.posixPermissions: 0o600]) else { return .unavailable }
        defer { for item in [file, success, failure] { try? fm.removeItem(at: item) } }
        for _ in 0..<50 {
            if fm.fileExists(atPath: success.path) { return .focused }
            if fm.fileExists(atPath: failure.path) { return .failed }
            do { try await Task.sleep(nanoseconds: 40_000_000) } catch { return .failed }
        }
        return .failed
    }
}
