import SwiftUI

@main
struct LaunchProbe: App {
    var body: some Scene {
        WindowGroup { LaunchView() }
    }
}

private struct LaunchView: View {
    @State private var tested = false
    var body: some View {
        ZStack {
            Color(red: 0.03, green: 0.12, blue: 0.18).ignoresSafeArea()
            VStack(spacing: 24) {
                Image(systemName: tested ? "checkmark.circle.fill" : "power.circle.fill")
                    .font(.system(size: 64)).foregroundStyle(.mint)
                Text("OS Launch Test").font(.title.bold())
                Text(tested ? "Launch and tap passed" : "Launch passed").font(.headline)
                Button(tested ? "Reset test" : "Test tap") { tested.toggle() }
                    .buttonStyle(.borderedProminent).tint(.mint).foregroundStyle(.black)
                Text("Diagnostic only • No microphone or camera").font(.footnote)
            }.padding().foregroundStyle(.white).multilineTextAlignment(.center)
        }
    }
}
