import CoreLocation
import MapLibre
import SwiftUI
import UIKit

struct MapDisplay: View {
    var photoLocation: GPSMetadata?
    @StateObject private var model = CampusMapModel()
    @State private var query = ""
    @State private var selectedPlace: CampusPlace?
    @State private var mapError: String?
    @State private var isVisible = false
    @State private var replayID = 0
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isSearching: Bool

    private var origin: CampusCoordinate? {
        photoLocation.map { .init(latitude: $0.latitude, longitude: $0.longitude) }
    }
    private var requestKey: String {
        "\(origin?.latitude.description ?? "")/\(origin?.longitude.description ?? "")/\(selectedPlace?.id ?? "")/\(model.directory != nil)"
    }
    private var matches: [CampusPlace] { model.directory?.search(query) ?? [] }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: "magnifyingglass")
                    TextField("Campus destination, e.g. Newman Library", text: $query)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .focused($isSearching)
                        .submitLabel(.search)
                        .onSubmit { if matches.count == 1, let place = matches.first { select(place) } }
                        .accessibilityIdentifier("destinationSearch")
                    if !query.isEmpty {
                        Button { query = ""; selectedPlace = nil } label: { Image(systemName: "xmark.circle.fill") }
                            .accessibilityLabel("Clear destination")
                    }
                }
                .padding(12)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                .disabled(model.directory == nil)

                if selectedPlace == nil && !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    if matches.isEmpty {
                        Text("No matching destination in the offline campus directory.").font(.caption)
                    } else {
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 0) {
                                ForEach(matches) { place in
                                    Button { select(place) } label: {
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(place.name).font(.subheadline.bold())
                                            Text("\(place.category.replacingOccurrences(of: "_", with: " ")) · \(place.latitude, specifier: "%.5f"), \(place.longitude, specifier: "%.5f")")
                                                .font(.caption).foregroundStyle(.secondary)
                                        }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 9)
                                    }.buttonStyle(.plain)
                                    Divider()
                                }
                            }
                        }.frame(maxHeight: 180)
                    }
                }
                if photoLocation == nil {
                    Text("Take a photo in the Camera tab to set your starting location.").font(.caption)
                }
            }.padding()

            if let style = model.styleJSON {
                OfflineCampusMap(styleJSON: style, route: model.route, origin: origin,
                                 destination: selectedPlace, isActive: isVisible && scenePhase == .active,
                                 reduceMotion: reduceMotion, replayID: replayID, errorMessage: $mapError)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay(alignment: .bottomLeading) {
                        Text("© OpenStreetMap contributors · ODbL\nOffline campus map")
                            .font(.caption2).padding(6).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6)).padding(8)
                    }
                    .accessibilityIdentifier("offlineCampusMap")
            } else if model.errorMessage == nil {
                ProgressView("Opening offline campus map…").frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ContentUnavailableView("Campus map unavailable", systemImage: "map")
            }

            VStack(alignment: .leading, spacing: 6) {
                if model.isRouting { ProgressView("Finding walking route…") }
                if let error = model.errorMessage ?? mapError {
                    Text(error).font(.callout).foregroundStyle(.red)
                }
                if let route = model.route, let selectedPlace {
                    HStack {
                        Text(selectedPlace.name).font(.headline)
                        Spacer()
                        Button { replayID += 1 } label: {
                            Label("Replay", systemImage: "arrow.clockwise")
                        }
                        .disabled(route.coordinates.count < 2)
                        .accessibilityLabel("Replay walking route animation")
                    }
                    Text("\(route.distance, specifier: "%.0f") m · about \(route.estimatedMinutes) min walking")
                        .font(.subheadline).accessibilityIdentifier("routeSummary")
                    Text(route.distance < 0.01 ? "Both locations meet the same point on the walking path." :
                         "Green S: path start · Blue line: walking route")
                        .font(.caption).foregroundStyle(.secondary)
                    Text("Walking path starts \(route.startOffset, specifier: "%.0f") m from the gray photo marker and ends \(route.destinationOffset, specifier: "%.0f") m from the destination marker. Those gaps are not mapped walking directions or included in the estimate.")
                        .font(.caption2).foregroundStyle(.secondary)
                } else if selectedPlace != nil && !model.isRouting && model.errorMessage == nil {
                    Text("Destination selected. Take a campus photo to find your route.").font(.callout)
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(12)
        }
        .navigationTitle("Virginia Tech")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { isVisible = true }
        .onDisappear { isVisible = false }
        .task { await model.load() }
        .task(id: requestKey) { await model.calculate(from: origin, to: selectedPlace) }
        .onChange(of: query) { _, value in
            if value != selectedPlace?.name { selectedPlace = nil }
        }
    }

    private func select(_ place: CampusPlace) {
        selectedPlace = place
        query = place.name
        isSearching = false
    }
}

private extension CampusCoordinate {
    var clCoordinate: CLLocationCoordinate2D { .init(latitude: latitude, longitude: longitude) }
}

// Fit only after SwiftUI has given the map a real size. updateUIView can run
// while the representable still has a zero-sized frame.
private final class CampusMapView: MLNMapView {
    var onLayout: ((CampusMapView) -> Void)?
    override func layoutSubviews() {
        super.layoutSubviews()
        onLayout?(self)
    }
}

private struct OfflineCampusMap: UIViewRepresentable {
    let styleJSON: String
    let route: WalkingRoute?
    let origin: CampusCoordinate?
    let destination: CampusPlace?
    let isActive: Bool
    let reduceMotion: Bool
    let replayID: Int
    @Binding var errorMessage: String?

    func makeCoordinator() -> Coordinator { Coordinator(errorMessage: $errorMessage) }

    func makeUIView(context: Context) -> CampusMapView {
        // Attach the delegate before loading the campus style. Both styles are
        // local JSON: neither initialization nor reloading needs a tile server.
        let map = CampusMapView(frame: .zero, styleJSON: #"{"version":8,"sources":{},"layers":[]}"#)
        map.delegate = context.coordinator
        map.onLayout = { [weak coordinator = context.coordinator] map in coordinator?.fitRouteIfNeeded(on: map) }
        map.styleJSON = styleJSON
        map.setCenter(.init(latitude: 37.2296, longitude: -80.4220), zoomLevel: 15, animated: false)
        map.minimumZoomLevel = 13
        map.maximumZoomLevel = 20
        map.logoView.isHidden = true
        map.attributionButton.isHidden = true // Persistent attribution is displayed above.
        return map
    }

    func updateUIView(_ map: CampusMapView, context: Context) {
        context.coordinator.update(map, route: route, origin: origin, destination: destination,
                                   isActive: isActive, reduceMotion: reduceMotion, replayID: replayID)
    }

    static func dismantleUIView(_ map: CampusMapView, coordinator: Coordinator) {
        coordinator.stopAnimation()
        map.onLayout = nil
        map.delegate = nil
    }

    final class Coordinator: NSObject, MLNMapViewDelegate {
        @Binding var errorMessage: String?
        private var routeSource: MLNShapeSource?
        private var overviewSource: MLNShapeSource?
        private var line = CampusPolyline([])
        private var origin: CampusCoordinate?
        private var destination: CampusPlace?
        private var photoAnnotation: MLNPointAnnotation?
        private var destinationAnnotation: MLNPointAnnotation?
        private var startAnnotation: MLNPointAnnotation?
        private var endAnnotation: MLNPointAnnotation?
        private var timer: Timer?
        private var animationStartedAt: TimeInterval = 0
        private var isActive = false
        private var reduceMotion = false
        private var replayID = 0
        private var needsCameraFit = false

        init(errorMessage: Binding<String?>) { _errorMessage = errorMessage }
        deinit { timer?.invalidate() }

        func update(_ map: MLNMapView, route: WalkingRoute?, origin: CampusCoordinate?, destination: CampusPlace?,
                    isActive: Bool, reduceMotion: Bool, replayID: Int) {
            if self.origin != origin {
                self.origin = origin
                if let photoAnnotation { map.removeAnnotation(photoAnnotation) }
                photoAnnotation = nil
                if let origin, origin.isValid {
                    let point = annotation(at: origin, title: "Photo location", subtitle: "GPS saved with the photo; the walk begins at the green S")
                    photoAnnotation = point
                    map.addAnnotation(point)
                }
                needsCameraFit = true
            }
            if self.destination != destination {
                self.destination = destination
                if let destinationAnnotation { map.removeAnnotation(destinationAnnotation) }
                destinationAnnotation = nil
                if let destination {
                    let point = annotation(at: destination.coordinate, title: destination.name, subtitle: "OpenStreetMap destination")
                    destinationAnnotation = point
                    map.addAnnotation(point)
                }
                needsCameraFit = true
            }
            let points = route?.coordinates ?? []
            let routeChanged = line.coordinates != points
            let playbackChanged = self.isActive != isActive || self.reduceMotion != reduceMotion || self.replayID != replayID
            self.isActive = isActive
            self.reduceMotion = reduceMotion
            self.replayID = replayID
            if routeChanged {
                line = CampusPolyline(points)
                needsCameraFit = true
                updatePathMarkers(on: map)
            }
            // The inline style may finish before a SwiftUI update, or a route may
            // arrive before the style. Reconcile both orders and any style reload.
            let installed = installRouteLayersIfNeeded(on: map)
            if !installed && (routeChanged || playbackChanged) { startAnimation() }
            fitRouteIfNeeded(on: map)
        }

        private func updatePathMarkers(on map: MLNMapView) {
            if let startAnnotation { map.removeAnnotation(startAnnotation) }
            if let endAnnotation { map.removeAnnotation(endAnnotation) }
            startAnnotation = nil
            endAnnotation = nil
            guard let first = line.coordinates.first else { return }
            let start = annotation(at: first, title: "Walking path start", subtitle: "Closest point on the mapped walking path")
            startAnnotation = start
            map.addAnnotation(start)
            if let last = line.coordinates.last, first.distance(to: last) > 0.1 {
                let end = annotation(at: last, title: "Walking path end", subtitle: "Mapped path nearest the destination")
                endAnnotation = end
                map.addAnnotation(end)
            }
        }

        func fitRouteIfNeeded(on map: MLNMapView) {
            guard needsCameraFit, isActive, map.style != nil, !line.coordinates.isEmpty,
                  map.bounds.width > 100, map.bounds.height > 140 else { return }
            needsCameraFit = false
            var coordinates = line.coordinates.map(\.clCoordinate)
            if let origin { coordinates.append(origin.clCoordinate) }
            if let destination { coordinates.append(destination.coordinate.clCoordinate) }
            let first = line.coordinates[0]
            if coordinates.allSatisfy({ first.distance(to: .init(latitude: $0.latitude, longitude: $0.longitude)) < 1 }) {
                map.setCenter(first.clCoordinate, zoomLevel: 18, animated: false)
            } else {
                map.setVisibleCoordinates(&coordinates, count: UInt(coordinates.count),
                                          edgePadding: UIEdgeInsets(top: 45, left: 35, bottom: 65, right: 35), animated: false)
            }
        }

        private func annotation(at coordinate: CampusCoordinate, title: String, subtitle: String) -> MLNPointAnnotation {
            let annotation = MLNPointAnnotation()
            annotation.coordinate = coordinate.clCoordinate
            annotation.title = title
            annotation.subtitle = subtitle
            return annotation
        }

        @discardableResult
        private func installRouteLayersIfNeeded(on map: MLNMapView) -> Bool {
            guard let style = map.style, style.source(withIdentifier: "paths") != nil else { return false }
            if let current = style.source(withIdentifier: "walking-route") as? MLNShapeSource,
               current === routeSource, style.layer(withIdentifier: "walking-route-line") != nil { return false }
            stopAnimation()
            let overview = (style.source(withIdentifier: "walking-route-overview") as? MLNShapeSource) ??
                MLNShapeSource(identifier: "walking-route-overview", shape: nil, options: nil)
            if style.source(withIdentifier: overview.identifier) == nil { style.addSource(overview) }
            let animated = (style.source(withIdentifier: "walking-route") as? MLNShapeSource) ??
                MLNShapeSource(identifier: "walking-route", shape: nil, options: nil)
            if style.source(withIdentifier: animated.identifier) == nil { style.addSource(animated) }
            overviewSource = overview
            routeSource = animated

            // Keep a faint full route visible while the blue foreground draws.
            // Layers are added above the campus paths/buildings with an opaque halo.
            addLine("walking-route-halo", source: overview, color: .white, width: 10, to: style)
            addLine("walking-route-preview", source: overview,
                    color: UIColor(red: 0.64, green: 0.76, blue: 0.95, alpha: 1), width: 6, to: style)
            addLine("walking-route-line", source: animated,
                    color: UIColor(red: 0.02, green: 0.32, blue: 0.92, alpha: 1), width: 6, to: style)
            startAnimation()
            return true
        }

        private func addLine(_ id: String, source: MLNShapeSource, color: UIColor, width: Double, to style: MLNStyle) {
            guard style.layer(withIdentifier: id) == nil else { return }
            let layer = MLNLineStyleLayer(identifier: id, source: source)
            layer.lineColor = NSExpression(forConstantValue: color)
            layer.lineWidth = NSExpression(forConstantValue: width)
            layer.lineCap = NSExpression(forConstantValue: "round")
            layer.lineJoin = NSExpression(forConstantValue: "round")
            style.addLayer(layer)
        }

        private func shape(_ points: [CampusCoordinate]) -> MLNPolylineFeature? {
            guard points.count >= 2 else { return nil }
            var coordinates = points.map(\.clCoordinate)
            return MLNPolylineFeature(coordinates: &coordinates, count: UInt(coordinates.count))
        }

        private func startAnimation() {
            stopAnimation()
            overviewSource?.shape = shape(line.coordinates)
            routeSource?.shape = nil
            guard routeSource != nil, line.coordinates.count >= 2 else { return }
            guard isActive, !reduceMotion, line.length > 0 else {
                routeSource?.shape = shape(line.coordinates)
                return
            }
            // Use distance and elapsed time, not number of OSM vertices. Even a
            // two-coordinate path animates smoothly; long routes finish in seconds.
            animationStartedAt = ProcessInfo.processInfo.systemUptime
            drawFrame()
            let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in self?.drawFrame() }
            self.timer = timer
            RunLoop.main.add(timer, forMode: .common)
        }

        private func drawFrame() {
            let duration = min(5, max(1.5, line.length / 180))
            let elapsed = ProcessInfo.processInfo.systemUptime - animationStartedAt
            let progress = min(1, max(0.001, elapsed / duration))
            routeSource?.shape = shape(line.prefix(progress: progress))
            if progress >= 1 { stopAnimation() } // The completed line stays visible.
        }

        func stopAnimation() {
            timer?.invalidate()
            timer = nil
        }

        func mapViewWillStartLoadingMap(_ mapView: MLNMapView) {
            stopAnimation()
            routeSource = nil
            overviewSource = nil
        }

        func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle) {
            installRouteLayersIfNeeded(on: mapView)
            fitRouteIfNeeded(on: mapView)
            errorMessage = nil
        }

        func mapViewDidFinishLoadingMap(_ mapView: MLNMapView) {
            installRouteLayersIfNeeded(on: mapView)
            fitRouteIfNeeded(on: mapView)
        }

        func mapView(_ mapView: MLNMapView, viewFor annotation: MLNAnnotation) -> MLNAnnotationView? {
            guard let point = annotation as? MLNPointAnnotation else { return nil }
            let letter: String
            let color: UIColor
            if point === startAnnotation { letter = "S"; color = .systemGreen }
            else if point === endAnnotation { letter = "E"; color = .systemOrange }
            else if point === photoAnnotation { letter = "P"; color = .darkGray }
            else { letter = "D"; color = .systemPurple }
            let view = MLNAnnotationView(reuseIdentifier: letter)
            view.frame = CGRect(x: 0, y: 0, width: 28, height: 28)
            view.backgroundColor = color
            view.layer.cornerRadius = 14
            view.layer.borderWidth = 2
            view.layer.borderColor = UIColor.white.cgColor
            let label = UILabel(frame: view.bounds)
            label.text = letter
            label.textColor = .white
            label.font = .boldSystemFont(ofSize: 14)
            label.textAlignment = .center
            view.addSubview(label)
            view.accessibilityLabel = point.title
            return view
        }

        func mapView(_ mapView: MLNMapView, annotationCanShowCallout annotation: MLNAnnotation) -> Bool { true }

        func mapView(_ mapView: MLNMapView, didFailLoadingMapWithError error: Error) {
            stopAnimation()
            errorMessage = "The bundled map could not be displayed: \(error.localizedDescription)"
        }
    }
}
