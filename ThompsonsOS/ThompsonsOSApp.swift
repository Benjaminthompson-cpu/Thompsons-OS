import SwiftUI

@main
struct ThompsonsOSApp: App {
    var body: some Scene {
        WindowGroup {
            DesktopView()
                .preferredColorScheme(.dark)
        }
    }
}

struct DesktopView: View {
    @State private var showLauncher = false
    @State private var selectedApp: String?

    private let apps = ["Files", "Browser", "Gallery", "Settings", "Terminal", "About"]

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.07, green: 0.10, blue: 0.20), Color(red: 0.18, green: 0.12, blue: 0.30), .black], startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    Image(systemName: "circle.hexagongrid.fill")
                    Text("Thompsons OS").fontWeight(.semibold)
                    Spacer()
                    Text(Date.now, style: .time)
                        .monospacedDigit()
                }
                .font(.subheadline)
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .background(.ultraThinMaterial)

                Spacer()

                VStack(spacing: 12) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 44, weight: .light))
                    Text("Thompsons OS")
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                    Text("A desktop-inspired experience for iPhone")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.72))
                }

                Spacer()

                if showLauncher {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 18) {
                        ForEach(apps, id: \.self) { app in
                            Button {
                                selectedApp = app
                                showLauncher = false
                            } label: {
                                VStack(spacing: 8) {
                                    Image(systemName: icon(for: app))
                                        .font(.system(size: 25))
                                        .frame(width: 58, height: 58)
                                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 17))
                                    Text(app).font(.caption)
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(20)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26))
                    .padding(.horizontal, 18)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                HStack(spacing: 24) {
                    Button {
                        withAnimation(.spring(response: 0.35)) { showLauncher.toggle() }
                    } label: {
                        Image(systemName: "square.grid.2x2.fill")
                            .font(.system(size: 22))
                            .frame(width: 54, height: 54)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
                    }
                    ForEach(["folder.fill", "globe", "gearshape.fill"], id: \.self) { symbol in
                        Image(systemName: symbol)
                            .font(.system(size: 20))
                            .frame(width: 48, height: 48)
                            .background(.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 15))
                    }
                }
                .padding(12)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(.bottom, 14)
            }
            .foregroundStyle(.white)
        }
        .sheet(item: Binding(
            get: { selectedApp.map(AppSheet.init) },
            set: { selectedApp = $0?.name }
        )) { item in
            AppWindow(name: item.name)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }

    private func icon(for app: String) -> String {
        switch app {
        case "Files": return "folder.fill"
        case "Browser": return "globe"
        case "Gallery": return "photo.on.rectangle"
        case "Settings": return "gearshape.fill"
        case "Terminal": return "terminal.fill"
        default: return "info.circle.fill"
        }
    }
}

struct AppSheet: Identifiable {
    let name: String
    var id: String { name }
    init(_ name: String) { self.name = name }
}

struct AppWindow: View {
    let name: String

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Image(systemName: symbol)
                    .font(.system(size: 46))
                    .foregroundStyle(.tint)
                Text(name).font(.title2.bold())
                Text(description)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(30)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle(name)
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var symbol: String {
        switch name {
        case "Files": return "folder"
        case "Browser": return "globe"
        case "Gallery": return "photo"
        case "Settings": return "gearshape"
        case "Terminal": return "terminal"
        default: return "desktopcomputer"
        }
    }

    private var description: String {
        switch name {
        case "Files": return "Your files workspace. File browsing and document management are coming soon."
        case "Browser": return "A browser-style workspace. Web browsing integration is coming soon."
        case "Gallery": return "A place for your photos and visual projects."
        case "Settings": return "Personalise the Thompsons OS experience."
        case "Terminal": return "A terminal-inspired panel. This is a visual interface, not a Linux shell."
        default: return "Thompsons OS is a native iPhone recreation inspired by the GleamOS desktop concept. It does not run Debian or Linux."
        }
    }
}