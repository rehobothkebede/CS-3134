import CoreLocation
import MapLibre
import SwiftUI
import UIKit

struct MapDisplay: View {
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var mapID = UUID()

    var body: some View {
        SimpleMap(isLoading: $isLoading, errorMessage: $errorMessage)
            .id(mapID)
            .overlay(alignment: .top) {
                if let errorMessage {
                    VStack(spacing: 8) {
                        Text(errorMessage)
                            .multilineTextAlignment(.center)
                        Button("Retry") {
                            self.errorMessage = nil
                            isLoading = true
                            mapID = UUID()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding()
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                    .padding()
                } else if isLoading {
                    ProgressView("Loading campus map…")
                        .padding()
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                        .padding()
                }
            }
            .navigationTitle("Virginia Tech")
            .navigationBarTitleDisplayMode(.inline)
    }
}

// Wrap MapLibre's UIKit view so it can be displayed in the SwiftUI app.
private struct SimpleMap: UIViewRepresentable {
    @Binding var isLoading: Bool
    @Binding var errorMessage: String?

    func makeCoordinator() -> Coordinator {
        Coordinator(isLoading: $isLoading, errorMessage: $errorMessage)
    }

    func makeUIView(context: Context) -> MLNMapView {
        // This hosted style requires internet; offline map packs are a separate step.
        let styleURL = URL(string: "https://tiles.openfreemap.org/styles/liberty")!
        let mapView = MLNMapView(frame: .zero, styleURL: styleURL)
        mapView.delegate = context.coordinator
        mapView.setCenter(
            CLLocationCoordinate2D(latitude: 37.2296, longitude: -80.4220),
            zoomLevel: 15,
            animated: false
        )
        return mapView
    }

    // Keep the user's pan and zoom when SwiftUI refreshes the view.
    func updateUIView(_ uiView: MLNMapView, context: Context) {}

    static func dismantleUIView(_ uiView: MLNMapView, coordinator: Coordinator) {
        uiView.delegate = nil
    }

    final class Coordinator: NSObject, MLNMapViewDelegate {
        @Binding private var isLoading: Bool
        @Binding private var errorMessage: String?

        init(isLoading: Binding<Bool>, errorMessage: Binding<String?>) {
            _isLoading = isLoading
            _errorMessage = errorMessage
        }

        func mapViewDidFinishLoadingMap(_ mapView: MLNMapView) {
            isLoading = false
            errorMessage = nil
        }

        func mapView(_ mapView: MLNMapView, didFailLoadingMapWithError error: Error) {
            isLoading = false
            errorMessage = "Could not load the campus map. Check your internet connection and try again."
        }
    }
}
