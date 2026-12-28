import SwiftUI

@main
struct XxApp: App {
    @StateObject private var app = AppState()
    init() { Notify.requestIfNeeded() }
    var body: some Scene {
        WindowGroup {
            ContentView().environmentObject(app)
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var app: AppState
    var body: some View {
        TabView(selection: $app.tab) {
            EditorView()
                .tabItem { Label("修图", systemImage: "wand.and.stars") }
                .tag(0)
            HistoryView()
                .tabItem { Label("历史", systemImage: "clock.arrow.circlepath") }
                .tag(1)
            AssistantView()
                .tabItem { Label("AI助手", systemImage: "bubble.left.and.bubble.right") }
                .tag(2)
            MaterialsView()
                .tabItem { Label("素材", systemImage: "square.grid.2x2") }
                .tag(3)
            ProfileView()
                .tabItem { Label("我的", systemImage: "person.crop.circle") }
                .tag(4)
        }
        .onChange(of: app.tab) { _, _ in Haptics.selection() }
    }
}
