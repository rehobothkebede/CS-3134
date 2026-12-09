import Foundation

struct CampusCoordinate: Codable, Equatable, Sendable {
    let latitude: Double
    let longitude: Double

    var isValid: Bool {
        latitude.isFinite && longitude.isFinite && (-90...90).contains(latitude) && (-180...180).contains(longitude)
    }

    func distance(to other: Self) -> Double {
        let lat1 = latitude * .pi / 180, lat2 = other.latitude * .pi / 180
        let dlat = lat2 - lat1, dlon = (other.longitude - longitude) * .pi / 180
        let a = min(1, max(0, pow(sin(dlat / 2), 2) + cos(lat1) * cos(lat2) * pow(sin(dlon / 2), 2)))
        return 2 * 6_371_000 * atan2(sqrt(a), sqrt(1 - a))
    }
}

// Shared geometry for snapping and distance-based route animation. All calculations
// use a local tangent plane for projection and haversine meters along the polyline.
struct CampusPolyline: Sendable {
    let coordinates: [CampusCoordinate]
    let cumulativeDistances: [Double]
    var length: Double { cumulativeDistances.last ?? 0 }

    init(_ coordinates: [CampusCoordinate]) {
        self.coordinates = coordinates
        var distances = coordinates.isEmpty ? [] : [0.0]
        for index in coordinates.indices.dropFirst() {
            distances.append(distances[index - 1] + coordinates[index - 1].distance(to: coordinates[index]))
        }
        cumulativeDistances = distances
    }

    func coordinate(at distance: Double) -> CampusCoordinate? {
        guard let first = coordinates.first, let last = coordinates.last else { return nil }
        if distance <= 0 { return first }
        if distance >= length { return last }
        for index in 1..<coordinates.count where cumulativeDistances[index] >= distance {
            let segmentLength = cumulativeDistances[index] - cumulativeDistances[index - 1]
            guard segmentLength > 0 else { continue }
            let fraction = (distance - cumulativeDistances[index - 1]) / segmentLength
            return interpolate(coordinates[index - 1], coordinates[index], fraction: fraction)
        }
        return last
    }

    func slice(from start: Double, to end: Double) -> [CampusCoordinate] {
        guard let first = coordinate(at: start), let last = coordinate(at: end), end >= start else { return [] }
        var result = [first]
        for index in coordinates.indices where cumulativeDistances[index] > start && cumulativeDistances[index] < end {
            if result.last != coordinates[index] { result.append(coordinates[index]) }
        }
        if result.last != last { result.append(last) }
        return result
    }

    func prefix(progress: Double) -> [CampusCoordinate] {
        if progress >= 1 { return coordinates }
        return slice(from: 0, to: length * max(0, progress))
    }

    func projection(of point: CampusCoordinate) -> (coordinate: CampusCoordinate, along: Double, offset: Double)? {
        guard coordinates.count >= 2 else { return nil }
        let longitudeScale = cos(point.latitude * .pi / 180)
        var best: (coordinate: CampusCoordinate, along: Double, offset: Double)?
        for index in 1..<coordinates.count {
            let a = coordinates[index - 1], b = coordinates[index]
            let dx = (b.longitude - a.longitude) * longitudeScale
            let dy = b.latitude - a.latitude
            let squaredLength = dx * dx + dy * dy
            let fraction = squaredLength == 0 ? 0 : min(1, max(0,
                ((point.longitude - a.longitude) * longitudeScale * dx + (point.latitude - a.latitude) * dy) / squaredLength))
            let projected = interpolate(a, b, fraction: fraction)
            let offset = point.distance(to: projected)
            if best == nil || offset < best!.offset {
                let along = cumulativeDistances[index - 1] + fraction * (cumulativeDistances[index] - cumulativeDistances[index - 1])
                best = (projected, along, offset)
            }
        }
        return best
    }

    private func interpolate(_ a: CampusCoordinate, _ b: CampusCoordinate, fraction: Double) -> CampusCoordinate {
        .init(latitude: a.latitude + (b.latitude - a.latitude) * fraction,
              longitude: a.longitude + (b.longitude - a.longitude) * fraction)
    }
}

struct CampusPlace: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let aliases: [String]
    let latitude: Double
    let longitude: Double
    let category: String
    var coordinate: CampusCoordinate { .init(latitude: latitude, longitude: longitude) }
}

struct CampusDirectory: Codable, Sendable {
    let version: Int
    let places: [CampusPlace]

    func search(_ query: String) -> [CampusPlace] {
        let term = Self.normalize(query)
        guard !term.isEmpty else { return [] }
        let words = term.split(separator: " ")
        return places.compactMap { place -> (CampusPlace, Int)? in
            let names = ([place.name] + place.aliases).map(Self.normalize)
            let rank: Int
            if names.contains(term) { rank = 0 }
            else if names.contains(where: { $0.hasPrefix(term) }) { rank = 1 }
            else if names.contains(where: { name in words.allSatisfy { name.contains($0) } }) { rank = 2 }
            else { return nil }
            return (place, rank)
        }.sorted {
            if $0.1 != $1.1 { return $0.1 < $1.1 }
            if $0.0.name != $1.0.name { return $0.0.name < $1.0.name }
            return $0.0.id < $1.0.id
        }.map(\.0)
    }

    private static func normalize(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: " ")
    }
}

struct CampusGraph: Codable, Sendable {
    struct Node: Codable, Sendable {
        let id: String
        let latitude: Double
        let longitude: Double
        var coordinate: CampusCoordinate { .init(latitude: latitude, longitude: longitude) }
    }
    struct Edge: Codable, Sendable {
        let source: Int
        let target: Int
        let length: Double
        // GeoJSON order: longitude, latitude. Preserve bends in simplified OSM edges.
        let coordinates: [[Double]]
    }
    let version: Int
    let nodes: [Node]
    let edges: [Edge]
}

struct WalkingRoute: Sendable {
    let nodeIDs: [String]
    let coordinates: [CampusCoordinate]
    let distance: Double
    let startOffset: Double
    let destinationOffset: Double
    // Constant walking speed: shortest distance is also fastest under this assumption.
    var estimatedMinutes: Int { distance < 0.01 ? 0 : max(1, Int(ceil(distance / 1.4 / 60))) }
}

enum RoutingError: LocalizedError {
    case invalidData, invalidCoordinate, outsideCampus(String), noRoute
    var errorDescription: String? {
        switch self {
        case .invalidData: return "The bundled campus data is missing or invalid. Reinstall the app."
        case .invalidCoordinate: return "The location has invalid coordinates. Take another photo."
        case .outsideCampus(let endpoint): return "\(endpoint) is too far from a mapped campus path. Choose a campus destination or take a photo closer to a campus path."
        case .noRoute: return "No connected walking route exists between these locations in the offline map."
        }
    }
}

struct OfflineRouter: Sendable {
    let graph: CampusGraph
    private let outgoing: [[Int]]
    private let edgeLines: [CampusPolyline]
    private let heuristicScale: Double
    static let maximumSnapDistance = 100.0

    init(graph: CampusGraph) throws {
        guard graph.version == 1, !graph.nodes.isEmpty,
              graph.nodes.allSatisfy({ $0.coordinate.isValid }), !graph.edges.isEmpty else { throw RoutingError.invalidData }
        var outgoing = Array(repeating: [Int](), count: graph.nodes.count)
        var lines = [CampusPolyline]()
        var scale = 1.0
        for (index, edge) in graph.edges.enumerated() {
            guard graph.nodes.indices.contains(edge.source), graph.nodes.indices.contains(edge.target),
                  edge.length.isFinite, edge.length > 0, edge.coordinates.count >= 2,
                  edge.coordinates.allSatisfy({ $0.count == 2 && CampusCoordinate(latitude: $0[1], longitude: $0[0]).isValid }) else {
                throw RoutingError.invalidData
            }
            outgoing[edge.source].append(index)
            lines.append(CampusPolyline(edge.coordinates.map { .init(latitude: $0[1], longitude: $0[0]) }))
            let direct = graph.nodes[edge.source].coordinate.distance(to: graph.nodes[edge.target].coordinate)
            if direct > 0 { scale = min(scale, edge.length / direct) }
        }
        self.graph = graph
        self.outgoing = outgoing
        self.edgeLines = lines
        // Keep the heuristic admissible even if a future dataset rounds lengths down.
        self.heuristicScale = scale
    }

    private struct PathSnap {
        let edgeIndex: Int
        let coordinate: CampusCoordinate
        let along: Double
        let offset: Double
    }

    func route(from start: CampusCoordinate, to destination: CampusCoordinate) throws -> WalkingRoute {
        let source = try nearestPath(to: start, endpoint: "The photo location")
        let target = try nearestPath(to: destination, endpoint: "The destination")
        var nodes = graph.nodes
        var splits = [Int: [(along: Double, node: Int)]]()

        func samePath(_ first: Int, _ second: Int) -> Bool {
            let a = graph.edges[first], b = graph.edges[second]
            return (a.source == b.source && a.target == b.target && a.coordinates == b.coordinates) ||
                (a.source == b.target && a.target == b.source && a.coordinates == Array(b.coordinates.reversed()))
        }

        func insert(_ snap: PathSnap, id: String) -> Int {
            let edge = graph.edges[snap.edgeIndex]
            let line = edgeLines[snap.edgeIndex]
            // Exact endpoints keep their existing topology, including intersections.
            if snap.along <= 0.001 { return edge.source }
            if line.length - snap.along <= 0.001 { return edge.target }
            let node = nodes.count
            nodes.append(.init(id: id, latitude: snap.coordinate.latitude, longitude: snap.coordinate.longitude))
            for index in graph.edges.indices where samePath(index, snap.edgeIndex) {
                let isForward = graph.edges[index].coordinates == edge.coordinates
                let along = isForward ? snap.along : edgeLines[index].length - snap.along
                splits[index, default: []].append((along, node))
            }
            return node
        }

        let startNode = insert(source, id: "__photo_path_snap")
        let goalNode: Int
        if samePath(source.edgeIndex, target.edgeIndex) && source.coordinate.distance(to: target.coordinate) < 0.001 {
            goalNode = startNode
        } else {
            goalNode = insert(target, id: "__destination_path_snap")
        }
        var edges = [CampusGraph.Edge]()
        for (index, edge) in graph.edges.enumerated() {
            guard let interior = splits[index] else { edges.append(edge); continue }
            let line = edgeLines[index]
            let cuts = ([(along: 0.0, node: edge.source)] + interior + [(along: line.length, node: edge.target)])
                .sorted { $0.along < $1.along }
            for pair in zip(cuts, cuts.dropFirst()) {
                let span = pair.1.along - pair.0.along
                guard span > 0 else { continue }
                let geometry = line.slice(from: pair.0.along, to: pair.1.along)
                edges.append(.init(source: pair.0.node, target: pair.1.node,
                                   length: edge.length * span / line.length,
                                   coordinates: geometry.map { [$0.longitude, $0.latitude] }))
            }
        }
        // Temporary split nodes let the existing A* start/end inside an edge. Only
        // the selected physical paths (and their reverse edges) are split; crossing
        // paths without an OSM junction are never connected by proximity.
        let snappedRouter = try OfflineRouter(graph: .init(version: graph.version, nodes: nodes, edges: edges))
        let result = try snappedRouter.route(fromNode: startNode, toNode: goalNode)
        return WalkingRoute(nodeIDs: result.nodeIDs, coordinates: result.coordinates, distance: result.distance,
                            startOffset: source.offset, destinationOffset: target.offset)
    }

    private func nearestPath(to coordinate: CampusCoordinate, endpoint: String) throws -> PathSnap {
        guard coordinate.isValid else { throw RoutingError.invalidCoordinate }
        var best: PathSnap?
        for index in graph.edges.indices {
            guard let projection = edgeLines[index].projection(of: coordinate) else { continue }
            if best == nil || projection.offset < best!.offset {
                best = PathSnap(edgeIndex: index, coordinate: projection.coordinate,
                                along: projection.along, offset: projection.offset)
            }
        }
        guard let best, best.offset <= Self.maximumSnapDistance else { throw RoutingError.outsideCampus(endpoint) }
        return best
    }

    // Native heap A* with a haversine heuristic,
    // shortest parallel edges, stale-entry skipping, and reopening improved nodes.
    func route(fromNode start: Int, toNode goal: Int) throws -> WalkingRoute {
        guard graph.nodes.indices.contains(start), graph.nodes.indices.contains(goal) else { throw RoutingError.invalidData }
        var queue = MinHeap()
        var scores = [start: 0.0]
        var previous = [Int: Int]() // node -> selected incoming edge (retains geometry)
        var serial = 0
        func heuristic(_ node: Int) -> Double {
            graph.nodes[node].coordinate.distance(to: graph.nodes[goal].coordinate) * heuristicScale
        }
        queue.push(.init(node: start, cost: 0, priority: heuristic(start), serial: serial))
        while let entry = queue.pop() {
            let current = entry.node
            guard entry.cost == scores[current] else { continue }
            if current == goal {
                var edgeIndexes = [Int]()
                var cursor = goal
                while cursor != start {
                    guard let edge = previous[cursor] else { throw RoutingError.invalidData }
                    edgeIndexes.append(edge)
                    cursor = graph.edges[edge].source
                }
                edgeIndexes.reverse()
                var points = [graph.nodes[start].coordinate]
                var ids = [graph.nodes[start].id]
                for index in edgeIndexes {
                    let edge = graph.edges[index]
                    ids.append(graph.nodes[edge.target].id)
                    points += edge.coordinates.dropFirst().map { CampusCoordinate(latitude: $0[1], longitude: $0[0]) }
                }
                return WalkingRoute(nodeIDs: ids, coordinates: points, distance: entry.cost, startOffset: 0, destinationOffset: 0)
            }
            // Preserve successor order and choose the shortest parallel edge,
            // retaining the first edge when lengths tie.
            var neighbors = [Int]()
            var bestEdges = [Int: Int]()
            for index in outgoing[current] {
                let edge = graph.edges[index]
                if let best = bestEdges[edge.target] {
                    if edge.length < graph.edges[best].length { bestEdges[edge.target] = index }
                } else {
                    neighbors.append(edge.target)
                    bestEdges[edge.target] = index
                }
            }
            for neighbor in neighbors {
                guard let index = bestEdges[neighbor] else { continue }
                let candidate = entry.cost + graph.edges[index].length
                if candidate < scores[neighbor, default: .infinity] {
                    scores[neighbor] = candidate
                    previous[neighbor] = index
                    serial += 1
                    queue.push(.init(node: neighbor, cost: candidate, priority: candidate + heuristic(neighbor), serial: serial))
                }
            }
        }
        throw RoutingError.noRoute
    }
}

private struct MinHeap {
    struct Entry {
        let node: Int
        let cost: Double
        let priority: Double
        let serial: Int
        func precedes(_ other: Self) -> Bool {
            priority == other.priority ? serial < other.serial : priority < other.priority
        }
    }
    private var entries = [Entry]()
    mutating func push(_ entry: Entry) {
        entries.append(entry)
        var child = entries.count - 1
        while child > 0 {
            let parent = (child - 1) / 2
            guard entries[child].precedes(entries[parent]) else { break }
            entries.swapAt(child, parent)
            child = parent
        }
    }
    mutating func pop() -> Entry? {
        guard !entries.isEmpty else { return nil }
        if entries.count == 1 { return entries.removeLast() }
        let first = entries[0]
        entries[0] = entries.removeLast()
        var parent = 0
        while parent * 2 + 1 < entries.count {
            let left = parent * 2 + 1, right = left + 1
            let child = right < entries.count && entries[right].precedes(entries[left]) ? right : left
            guard entries[child].precedes(entries[parent]) else { break }
            entries.swapAt(parent, child)
            parent = child
        }
        return first
    }
}
