import SwiftUI

@main
struct OneTicketApp: App {
    @StateObject private var store = AppStore.shared
    var body: some Scene {
        WindowGroup {
            RootView().environmentObject(store)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        TabView {
            SearchView()
                .tabItem { Label("首页", systemImage: "house.fill") }
            MonitorView()
                .tabItem { Label("监控", systemImage: "bolt.fill") }
            LoginView()
                .tabItem { Label("登录", systemImage: "person.crop.circle" ) }
        }
    }
}
