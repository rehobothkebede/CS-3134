import Combine
import Foundation

@MainActor
final class CampusMapModel: ObservableObject {
    @Published private(set) var directory: CampusDirectory?
    @Published private(set) var styleJSON: String?
    @Published private(set) var route: WalkingRoute?
    @Published private(set) var errorMessage: String?
    @Published private(set) var isRouting = false
    private var router: OfflineRouter?
    private var isLoading = false
    private var routeGeneration = UUID()

    func load() async {
        guard router == nil, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            guard let graphURL = Bundle.main.url(forResource: "campus_graph", withExtension: "json"),
                  let placesURL = Bundle.main.url(forResource: "campus_places", withExtension: "json"),
                  let styleURL = Bundle.main.url(forResource: "campus_style", withExtension: "json") else {
                throw RoutingError.invalidData
            }
            let loaded = try await Task.detached(priority: .userInitiated) {
                let graph = try JSONDecoder().decode(CampusGraph.self, from: Data(contentsOf: graphURL))
                let directory = try JSONDecoder().decode(CampusDirectory.self, from: Data(contentsOf: placesURL))
                guard directory.version == 1, !directory.places.isEmpty,
                      directory.places.allSatisfy({ $0.coordinate.isValid }) else { throw RoutingError.invalidData }
                return (try OfflineRouter(graph: graph), directory, try String(contentsOf: styleURL, encoding: .utf8))
            }.value
            router = loaded.0
            directory = loaded.1
            styleJSON = loaded.2
            errorMessage = nil
        } catch {
            errorMessage = "Could not open the offline campus data: \(error.localizedDescription)"
        }
    }

    func calculate(from start: CampusCoordinate?, to destination: CampusPlace?) async {
        let generation = UUID()
        routeGeneration = generation
        route = nil
        isRouting = false
        guard let router else { return }
        errorMessage = nil
        guard let start, let destination else { return }
        isRouting = true
        defer { if routeGeneration == generation { isRouting = false } }
        do {
            let result = try await Task.detached(priority: .userInitiated) {
                try router.route(from: start, to: destination.coordinate)
            }.value
            guard !Task.isCancelled, routeGeneration == generation else { return }
            route = result
        } catch {
            guard !Task.isCancelled, routeGeneration == generation else { return }
            errorMessage = error.localizedDescription
        }
    }
}
