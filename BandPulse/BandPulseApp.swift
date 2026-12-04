import SwiftUI

@main
struct BandPulseApp: App {
    @StateObject private var band = BandController.shared
    @StateObject private var library = LibraryStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(band)
                .environmentObject(library)
                .preferredColorScheme(.dark)
                .tint(Color(red: 0.36, green: 0.86, blue: 0.72))
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var band: BandController
    @State private var tab: Int = 0

    var body: some View {
        TabView(selection: $tab) {
            BeatSyncView()
                .tabItem { Label("节拍", systemImage: "waveform.path.ecg") }
                .tag(0)

            SequenceEditorView()
                .tabItem { Label("谱面", systemImage: "square.grid.3x3") }
                .tag(1)

            LibraryView()
                .tabItem { Label("曲库", systemImage: "music.note.list") }
                .tag(2)

            ConnectView()
                .tabItem { Label("连接", systemImage: "dot.radiowaves.left.and.right") }
                .tag(3)

            ConsoleView()
                .tabItem { Label("指令", systemImage: "chevron.left.forwardslash.chevron.right") }
                .tag(4)
        }
        .overlay(alignment: .top) {
            if band.isPlaying, let name = band.nowPlayingName {
                HStack(spacing: 8) {
                    Circle().fill(Color(red: 0.36, green: 0.86, blue: 0.72)).frame(width: 7, height: 7)
                    Text("正在震 · \(name)")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(Capsule().fill(Color.black.opacity(0.75)))
                .padding(.top, 4)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: band.isPlaying)
    }
}
