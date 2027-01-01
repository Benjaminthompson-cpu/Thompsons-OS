import Foundation

// This feed is the public, user-authorised, build-only branch. The private
// monitoring address and credentials are never sent here.
struct UpdateManifest: Decodable {
    let version: String
    let download_url: String
    let sha256: String
    let size_bytes: Int
    let notes: String?

    static let base = "https://raw.githubusercontent.com/Benjaminthompson-cpu/Thompsons-OS/thompson-clips-monitor-ios/updates/"
    static let manifestURL = URL(string: base + "latest.json")!
    static let maxBytes = 20 * 1024 * 1024

    static func components(_ value: String) -> [Int]? {
        let tokens = value.split(separator: ".", omittingEmptySubsequences: false)
        guard tokens.count == 3, tokens.allSatisfy({ !$0.isEmpty && $0.count <= 4 && $0.allSatisfy { $0.isASCII && $0.isNumber } }),
              tokens.allSatisfy({ $0.count == 1 || $0.first != "0" }) else { return nil }
        let values = tokens.compactMap { Int($0) }
        return values.count == 3 ? values : nil
    }

    func validatedDownloadURL() -> URL? {
        guard Self.components(version) != nil,
              size_bytes > 0, size_bytes <= Self.maxBytes,
              sha256.count == 64, sha256.allSatisfy({ "0123456789abcdef".contains($0) }),
              download_url == Self.base + "ThompsonClips-" + version + "-unsigned.ipa" else { return nil }
        return URL(string: download_url)
    }

    func isNewer(than current: String) -> Bool {
        guard let remote = Self.components(version), let local = Self.components(current) else { return false }
        for (a, b) in zip(remote, local) {
            if a != b { return a > b }
        }
        return false
    }
}
