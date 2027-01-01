import Foundation
import SwiftUI
import CryptoKit
import UIKit

@MainActor
final class MonitorUpdates: ObservableObject {
    @Published private(set) var available: UpdateManifest?
    @Published private(set) var status = "Checking app version…"
    @Published private(set) var working = false
    @Published var downloaded: URL?
    private var lastCheck = Date.distantPast

    var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.1.0"
    }

    private func session(timeout: TimeInterval) -> URLSession {
        let conf = URLSessionConfiguration.ephemeral
        conf.timeoutIntervalForRequest = timeout
        conf.timeoutIntervalForResource = timeout
        conf.requestCachePolicy = .reloadIgnoringLocalCacheData
        conf.urlCache = nil
        return URLSession(configuration: conf)
    }

    func check(force: Bool = false) async {
        guard !working, force || Date().timeIntervalSince(lastCheck) > 60 else { return }
        working = true
        lastCheck = Date()
        status = "Checking app version…"
        defer { working = false }
        let client = session(timeout: 6)
        defer { client.finishTasksAndInvalidate() }
        do {
            let (data, response) = try await client.data(from: UpdateManifest.manifestURL)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  response.url == UpdateManifest.manifestURL, data.count <= 16_384 else { throw UpdateError.badResponse }
            let manifest = try JSONDecoder().decode(UpdateManifest.self, from: data)
            guard manifest.validatedDownloadURL() != nil else { throw UpdateError.badResponse }
            if manifest.isNewer(than: currentVersion) {
                available = manifest
                status = "Version \(manifest.version) is available."
            } else {
                available = nil
                status = "You're up to date (v\(currentVersion))."
            }
        } catch {
            status = "Update check unavailable. Your live studio still works."
        }
    }

    func download() async {
        guard !working, let release = available, let url = release.validatedDownloadURL() else { return }
        working = true
        status = "Downloading v\(release.version)…"
        defer { working = false }
        let client = session(timeout: 30)
        defer { client.finishTasksAndInvalidate() }
        do {
            let (file, response) = try await client.download(from: url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200, response.url == url else { throw UpdateError.badResponse }
            let values = try file.resourceValues(forKeys: [.fileSizeKey])
            guard let size = values.fileSize, size == release.size_bytes, size <= UpdateManifest.maxBytes else { throw UpdateError.integrity }
            let data = try Data(contentsOf: file)
            let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            guard digest == release.sha256 else { throw UpdateError.integrity }
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ThompsonClipsUpdates", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let target = dir.appendingPathComponent("ThompsonClips-\(release.version)-unsigned.ipa")
            try data.write(to: target, options: [.atomic])
            downloaded = target
            status = "Downloaded and verified. Share to Files or FlekDeck, then sign and install."
        } catch {
            status = "Couldn't verify the update. Nothing was installed. Try again later."
        }
    }
    private enum UpdateError: Error { case badResponse, integrity }
}

struct UpdateShareSheet: UIViewControllerRepresentable {
    let file: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [file], applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
