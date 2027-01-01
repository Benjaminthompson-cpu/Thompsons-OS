import SwiftUI
import SafariServices
import UIKit

@main
struct ThompsonClipsMonitorApp: App {
    var body: some Scene {
        WindowGroup { DashboardHome() }
    }
}

private struct StudioDestination: Identifiable {
    let url: URL
    var id: URL { url }
}

private struct DashboardHome: View {
    @AppStorage("studioURL") private var savedURL = ""
    @AppStorage("autoOpen") private var autoOpen = true
    @State private var inputURL = ""
    @State private var errorText: String?
    @State private var destination: StudioDestination?
    @State private var openedOnLaunch = false
    @State private var editing = false
    @StateObject private var updates = MonitorUpdates()
    @State private var shareUpdate = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    private let teal = Color(red: 0.44, green: 0.9, blue: 0.78)
    private let navy = Color(red: 0.04, green: 0.065, blue: 0.12)
    private let card = Color(red: 0.08, green: 0.13, blue: 0.21)

    private func studioURL(_ value: String) -> URL? {
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let full = text.contains("://") ? text : "https://" + text
        guard var parts = URLComponents(string: full),
              parts.scheme?.lowercased() == "https",
              let host = parts.host?.lowercased(),
              host.hasSuffix(".chatgpt.site"),
              host.count > ".chatgpt.site".count,
              parts.user == nil, parts.password == nil, parts.port == nil else { return nil }
        // No tokens or credentials in app preferences. Store the verified domain only.
        parts.path = "/studio.html"
        parts.query = nil
        parts.fragment = nil
        return parts.url
    }

    private func saveAndOpen() {
        guard let url = studioURL(inputURL) else {
            errorText = "Enter the HTTPS address of your existing private chatgpt.site studio."
            return
        }
        savedURL = url.absoluteString
        inputURL = savedURL
        errorText = nil
        editing = false
        destination = StudioDestination(url: url)
    }

    private var configured: Bool { studioURL(savedURL) != nil }

    var body: some View {
        NavigationStack {
            ZStack {
                navy.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 21) {
                        HStack(spacing: 15) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 21).fill(teal).frame(width: 65, height: 65)
                                Image(systemName: "play.fill").font(.system(size: 28, weight: .heavy)).foregroundStyle(navy)
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                Text("THOMPSON").font(.system(.title2, design: .rounded, weight: .heavy))
                                Text("CLIPS").font(.system(.title2, design: .rounded, weight: .heavy)).foregroundStyle(teal)
                            }
                            Spacer()
                            Label("PRIVATE", systemImage: "lock.fill").font(.caption2.weight(.bold)).foregroundStyle(teal)
                        }
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Your creator studio").font(.title.bold())
                            Text("Monitor clips, campaign reviews, views and earnings from the private live dashboard.")
                                .font(.body).foregroundStyle(.secondary)
                            Label("Live website • secure sign-in", systemImage: "lock.shield")
                                .font(.subheadline.weight(.semibold)).foregroundStyle(teal)
                        }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
                         .background(card, in: RoundedRectangle(cornerRadius: 19))

                        if !configured || editing {
                            VStack(alignment: .leading, spacing: 12) {
                                Text(configured ? "Edit studio address" : "Connect your studio").font(.headline)
                                Text("Paste your private Thompson Clips website link once. It is saved on this iPhone only.")
                                    .font(.subheadline).foregroundStyle(.secondary)
                                TextField("https://your-studio.chatgpt.site", text: $inputURL)
                                    .keyboardType(.URL)
                                    .textContentType(.URL)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .padding(13)
                                    .background(navy, in: RoundedRectangle(cornerRadius: 12))
                                    .accessibilityLabel("Private studio website address")
                                if let errorText {
                                    Label(errorText, systemImage: "exclamationmark.circle").font(.footnote).foregroundStyle(.orange)
                                }
                                Button(action: saveAndOpen) {
                                    Label("Save and open studio", systemImage: "arrow.up.right.square")
                                        .frame(maxWidth: .infinity).padding(14)
                                        .foregroundStyle(navy).font(.headline)
                                        .background(teal, in: RoundedRectangle(cornerRadius: 12))
                                }.buttonStyle(.plain)
                                if configured { Button("Cancel") { editing = false; errorText = nil }.foregroundStyle(teal) }
                            }.padding(18).background(card, in: RoundedRectangle(cornerRadius: 19))
                        } else {
                            VStack(alignment: .leading, spacing: 12) {
                                Button {
                                    if let url = studioURL(savedURL) { destination = StudioDestination(url: url) }
                                } label: {
                                    Label("Open live studio", systemImage: "play.rectangle.fill")
                                        .frame(maxWidth: .infinity).padding(15)
                                        .foregroundStyle(navy).font(.headline)
                                        .background(teal, in: RoundedRectangle(cornerRadius: 13))
                                }.buttonStyle(.plain)
                                Text("One connected dashboard: Drafts • Creator search • Growth & earnings • Channels")
                                    .font(.subheadline).foregroundStyle(.secondary)
                                Toggle("Open studio automatically", isOn: $autoOpen).tint(teal)
                                Button {
                                    if let url = studioURL(savedURL) { openURL(url) }
                                } label: { Label("Open in Safari instead", systemImage: "safari") }
                                .foregroundStyle(teal)
                                Button {
                                    inputURL = savedURL
                                    editing = true
                                } label: { Label("Change studio address", systemImage: "gearshape") }
                                .foregroundStyle(teal)
                            }.padding(18).background(card, in: RoundedRectangle(cornerRadius: 19))
                        }

                        VStack(alignment: .leading, spacing: 10) {
                            Text("App updates").font(.headline)
                            Text(updates.status).font(.subheadline).foregroundStyle(.secondary)
                            if let release = updates.available {
                                Text("New version: \(release.version)").font(.subheadline.weight(.bold)).foregroundStyle(teal)
                                if let notes = release.notes { Text(notes).font(.footnote).foregroundStyle(.secondary) }
                                Button {
                                    Task { await updates.download(); if updates.downloaded != nil { shareUpdate = true } }
                                } label: { Label("Download verified IPA", systemImage: "arrow.down.circle") }
                                    .foregroundStyle(teal).disabled(updates.working)
                            }
                            if updates.downloaded != nil {
                                Button { shareUpdate = true } label: { Label("Share or save downloaded IPA", systemImage: "square.and.arrow.up") }.foregroundStyle(teal)
                            }
                            Button {
                                Task { await updates.check(force: true) }
                            } label: { Label("Check for updates", systemImage: "arrow.clockwise") }
                            .foregroundStyle(teal).disabled(updates.working)
                            Text("Checks on launch. FlekDeck signing and installation are manual. App updates never alter the private studio.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }.padding(18).background(card, in: RoundedRectangle(cornerRadius: 19))

                        VStack(alignment: .leading, spacing: 7) {
                            Text("Private by design").font(.headline)
                            Text("Sign in through the normal secure website. This app never collects your password, video files or earnings data. Processing continues on the existing cloud studio; your iPhone is just the monitor.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }.padding(18).background(card, in: RoundedRectangle(cornerRadius: 19))
                    }.padding(19).frame(maxWidth: 580)
                }
            }.navigationBarHidden(true)
             .preferredColorScheme(.dark)
        }
        .task {
            guard !openedOnLaunch else { return }
            openedOnLaunch = true
            inputURL = savedURL
            await updates.check()
            // If a newer IPA is available, show the update and studio buttons
            // instead of covering them with the browser.
            if updates.available == nil, autoOpen, let url = studioURL(savedURL), destination == nil {
                destination = StudioDestination(url: url)
            }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active && openedOnLaunch {
                Task { await updates.check() }
            }
        }
        .sheet(isPresented: $shareUpdate) {
            if let file = updates.downloaded { UpdateShareSheet(file: file) }
        }
        .fullScreenCover(item: $destination) { item in
            // Let the system browser apply native iPhone safe-area insets.
            SecureStudioBrowser(url: item.url) { destination = nil }
        }
    }
}

private struct SecureStudioBrowser: UIViewControllerRepresentable {
    let url: URL
    let finished: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(finished: finished) }
    func makeUIViewController(context: Context) -> SFSafariViewController {
        let config = SFSafariViewController.Configuration()
        config.entersReaderIfAvailable = false
        let browser = SFSafariViewController(url: url, configuration: config)
        browser.delegate = context.coordinator
        browser.dismissButtonStyle = .close
        browser.preferredBarTintColor = UIColor(red: 0.04, green: 0.065, blue: 0.12, alpha: 1)
        browser.preferredControlTintColor = UIColor(red: 0.44, green: 0.9, blue: 0.78, alpha: 1)
        return browser
    }
    func updateUIViewController(_ uiViewController: SFSafariViewController, context: Context) {}
    final class Coordinator: NSObject, SFSafariViewControllerDelegate {
        let finished: () -> Void
        init(finished: @escaping () -> Void) { self.finished = finished }
        func safariViewControllerDidFinish(_ controller: SFSafariViewController) { finished() }
    }
}
