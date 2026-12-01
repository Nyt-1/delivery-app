import SwiftUI

/// The app's two tabs: the order list and the delivery map.
struct RootView: View {
    var body: some View {
        TabView {
            ContentView()
                .tabItem { Label("Orders", systemImage: "list.bullet") }
            MapTabView()
                .tabItem { Label("Map", systemImage: "map") }
        }
    }
}
