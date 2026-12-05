import SwiftUI

@main
struct SimplePathApp: App {
    var body: some Scene {
        WindowGroup {
            TabView {
                CameraView()
                    .tabItem { Label("Camera", systemImage: "camera") }

                NavigationStack {
                    MapDisplay()
                }
                .tabItem { Label("Map", systemImage: "map") }
            }
        }
    }
}
