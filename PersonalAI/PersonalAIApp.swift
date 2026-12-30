import SwiftUI
import AppIntents

struct OpenThompsonsAI: AppIntent {
    static var title: LocalizedStringResource = "Open personal AI"
    static var description = IntentDescription("Open your local personal AI assistant.")
    static var openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult { .result() }
}
struct ThompsonsAIShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: OpenThompsonsAI(), phrases: ["Open \(.applicationName)", "Ask \(.applicationName)"], shortTitle: "Open AI", systemImageName: "sparkle")
    }
}

@main
struct ThompsonsAIApp: App {
    var body: some Scene {
        WindowGroup {
            PersonalAIOrbHost(startOpen: true) {
                ZStack {
                    LinearGradient(colors: [Color(red: 0.025, green: 0.035, blue: 0.10), Color(red: 0.07, green: 0.11, blue: 0.22)], startPoint: .top, endPoint: .bottomTrailing)
                        .ignoresSafeArea()
                    VStack(spacing: 18) {
                        Image(systemName: "sparkle").font(.system(size: 65, weight: .light)).foregroundStyle(.cyan)
                        Text("THOMPSONS").font(.caption.monospaced().tracking(7)).foregroundStyle(.secondary)
                        Text("Personal AI").font(.largeTitle.bold())
                        Text("Your device. Your assistant.").foregroundStyle(.secondary)
                        Text("Private local model · no API fee").font(.caption).padding(10).background(.white.opacity(0.08), in: Capsule())
                        Spacer().frame(height: 30)
                        Text("Tap the floating orb to chat.\nDrag it to move it.").multilineTextAlignment(.center).font(.callout).foregroundStyle(.secondary)
                    }.padding()
                }
            }.preferredColorScheme(.dark)
        }
    }
}
