import CoreLocation
import MapLibre
import SwiftUI
import UIKit

struct MapDisplay: View {
    // Pass the ordered coordinates returned by the walking-route algorithm.
    var routeCoordinates: [CLLocationCoordinate2D] = []
    var photoLocation: GPSMetadata?

    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var mapID = UUID()
    @State private var isVisible = false

    var body: some View {
        SimpleMap(
            routeCoordinates: routeCoordinates,
            photoLocation: photoLocation,
            isVisible: isVisible,
            isLoading: $isLoading,
            errorMessage: $errorMessage
        )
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
            .onAppear { isVisible = true }
            .onDisappear { isVisible = false }
    }
}

// Wrap MapLibre's UIKit view so it can be displayed in the SwiftUI app.
private struct SimpleMap: UIViewRepresentable {
    let routeCoordinates: [CLLocationCoordinate2D]
    let photoLocation: GPSMetadata?
    let isVisible: Bool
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

    // Ordinary refreshes preserve pan and zoom; a new photo centers its marker.
    func updateUIView(_ uiView: MLNMapView, context: Context) {
        context.coordinator.updateRoute(routeCoordinates, isVisible: isVisible)
        context.coordinator.updatePhotoLocation(photoLocation, on: uiView)
    }

    static func dismantleUIView(_ uiView: MLNMapView, coordinator: Coordinator) {
        coordinator.stopAnimation()
        uiView.delegate = nil
    }

    final class Coordinator: NSObject, MLNMapViewDelegate {
        @Binding private var isLoading: Bool
        @Binding private var errorMessage: String?
        private var routeCoordinates: [CLLocationCoordinate2D] = []
        private var isVisible = false
        private var routeSource: MLNShapeSource?
        private var timer: Timer?
        private var visibleCoordinateCount = 2
        private var photoAnnotation: MLNPointAnnotation?

        init(isLoading: Binding<Bool>, errorMessage: Binding<String?>) {
            _isLoading = isLoading
            _errorMessage = errorMessage
        }

        deinit {
            timer?.invalidate()
        }

        func updatePhotoLocation(_ location: GPSMetadata?, on mapView: MLNMapView) {
            guard let location else { return }
            let coordinate = CLLocationCoordinate2D(
                latitude: location.latitude,
                longitude: location.longitude
            )
            guard CLLocationCoordinate2DIsValid(coordinate) else { return }
            if let photoAnnotation,
               photoAnnotation.coordinate.latitude == coordinate.latitude,
               photoAnnotation.coordinate.longitude == coordinate.longitude {
                return
            }

            if let photoAnnotation { mapView.removeAnnotation(photoAnnotation) }
            let annotation = MLNPointAnnotation()
            annotation.coordinate = coordinate
            annotation.title = "Photo location"
            annotation.subtitle = "Your most recent geotagged photo"
            photoAnnotation = annotation
            mapView.addAnnotation(annotation)
            mapView.setCenter(coordinate, zoomLevel: 16, animated: false)
        }

        func mapView(_ mapView: MLNMapView, annotationCanShowCallout annotation: MLNAnnotation) -> Bool {
            annotation is MLNPointAnnotation
        }

        // Style sources and layers can only be added after the style loads.
        func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle) {
            stopAnimation()
            let source = MLNShapeSource(identifier: "walking-route", shape: nil, options: nil)
            style.addSource(source)
            routeSource = source

            let layer = MLNLineStyleLayer(identifier: "walking-route-line", source: source)
            layer.lineColor = NSExpression(forConstantValue: UIColor.systemBlue)
            layer.lineWidth = NSExpression(forConstantValue: 5)
            layer.lineCap = NSExpression(forConstantValue: "round")
            layer.lineJoin = NSExpression(forConstantValue: "round")
            style.addLayer(layer)
            animateRoute()
        }

        func updateRoute(_ coordinates: [CLLocationCoordinate2D], isVisible: Bool) {
            // Reject invalid input rather than drawing across missing route points.
            let validCoordinates = coordinates.allSatisfy { CLLocationCoordinate2DIsValid($0) }
                ? coordinates : []
            let isSameRoute = routeCoordinates.count == validCoordinates.count &&
                zip(routeCoordinates, validCoordinates).allSatisfy {
                    $0.latitude == $1.latitude && $0.longitude == $1.longitude
                }
            guard !isSameRoute || self.isVisible != isVisible else { return }
            routeCoordinates = validCoordinates
            self.isVisible = isVisible
            animateRoute()
        }

        private func animateRoute() {
            stopAnimation()
            routeSource?.shape = nil
            guard isVisible, routeSource != nil, routeCoordinates.count >= 2 else { return }

            // A line needs at least two points. Reveal one more point per tick.
            visibleCoordinateCount = 2
            drawVisibleRoute()
            guard visibleCoordinateCount < routeCoordinates.count else { return }

            let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
                guard let self else { return }
                self.visibleCoordinateCount += 1
                self.drawVisibleRoute()
                if self.visibleCoordinateCount >= self.routeCoordinates.count {
                    self.stopAnimation()
                }
            }
            self.timer = timer
            RunLoop.main.add(timer, forMode: .common)
        }

        private func drawVisibleRoute() {
            var coordinates = Array(routeCoordinates.prefix(visibleCoordinateCount))
            routeSource?.shape = MLNPolylineFeature(
                coordinates: &coordinates,
                count: UInt(coordinates.count)
            )
        }

        func stopAnimation() {
            timer?.invalidate()
            timer = nil
        }

        func mapViewDidFinishLoadingMap(_ mapView: MLNMapView) {
            isLoading = false
            errorMessage = nil
        }

        func mapView(_ mapView: MLNMapView, didFailLoadingMapWithError error: Error) {
            stopAnimation()
            isLoading = false
            errorMessage = "Could not load the campus map. Check your internet connection and try again."
        }
    }
}
