import Foundation

@main struct UpdateManifestTests {
    static func main() {
        let hash = String(repeating: "a", count: 64)
        func make(_ version: String, url: String? = nil, size: Int = 100, sha: String? = nil) -> UpdateManifest {
            UpdateManifest(version: version, download_url: url ?? UpdateManifest.base + "ThompsonClips-" + version + "-unsigned.ipa", sha256: sha ?? hash, size_bytes: size, notes: nil)
        }
        precondition(make("1.2.0").validatedDownloadURL() != nil)
        precondition(make("1.10.0").isNewer(than: "1.9.9"))
        precondition(!make("1.1.0").isNewer(than: "1.1.0"))
        precondition(!make("1.0.9").isNewer(than: "1.1.0"))
        precondition(make("01.2.0").validatedDownloadURL() == nil)
        precondition(make("1.2.0", url: "https://example.com/ThompsonClips-1.2.0-unsigned.ipa").validatedDownloadURL() == nil)
        precondition(make("1.2.0", size: 0).validatedDownloadURL() == nil)
        precondition(make("1.2.0", size: UpdateManifest.maxBytes + 1).validatedDownloadURL() == nil)
        precondition(make("1.2.0", sha: "bad").validatedDownloadURL() == nil)
        print("Update manifest validation tests passed.")
    }
}
