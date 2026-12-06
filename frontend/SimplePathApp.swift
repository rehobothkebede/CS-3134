import SwiftUI

@main
struct SimplePathApp: App {
    @State private var photoLocation: GPSMetadata?

    var body: some Scene {
        WindowGroup {
            TabView {
                CameraView { location in
                    photoLocation = location
                }
                    .tabItem { Label("Camera", systemImage: "camera") }

                NavigationStack {
                    MapDisplay(photoLocation: photoLocation)
                }
                .tabItem { Label("Map", systemImage: "map") }
            }
        }
    }
}
