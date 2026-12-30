import Foundation

/// Everything the app knows about places.
public struct Catalog: Sendable {
    public var places: [Place]
    public var trails: [Trail]
    public var routes: [OutingRoute]
    /// Made-up data, so the app can say so on screen.
    public var isSample: Bool

    public init(places: [Place], trails: [Trail] = [], routes: [OutingRoute] = [], isSample: Bool = false) {
        self.places = places
        self.trails = trails
        self.routes = routes
        self.isSample = isSample
    }

    public func place(_ id: String) -> Place? {
        places.first { $0.id == id }
    }
}

/// Where places come from. The real data replaces the sample by changing only
/// which source the app uses, or the files in `Resources/data`.
public protocol PlaceSource {
    func load() throws -> Catalog
}

public enum CatalogError: Error, Equatable {
    case missing(String)
    case unreadable(String)
}

/// Reads a folder laid out as `kids/index.json`, `kids/<category>.json` and
/// `routes/{routes,pairs,trails}.json`. See DATA-HOOKUP.md.
public struct FolderPlaceSource: PlaceSource {
    public let root: URL

    public init(root: URL) {
        self.root = root
    }

    /// The sample data bundled with the package.
    public static var bundled: FolderPlaceSource {
        FolderPlaceSource(root: Bundle.module.url(forResource: "data", withExtension: nil)
                          ?? Bundle.module.bundleURL.appendingPathComponent("data", isDirectory: true))
    }

    private struct Index: Decodable {
        struct Entry: Decodable { let file: String }
        let sample: Bool?
        let categories: [Entry]
    }

    private struct CategoryFile: Decodable {
        let places: [Place]
    }

    private struct PairsFile: Decodable {
        struct Pair: Decodable {
            let place: String
            let with: [String]
        }
        let pairs: [Pair]
    }

    private struct TrailsFile: Decodable { let trails: [Trail] }
    private struct RoutesFile: Decodable { let routes: [OutingRoute] }

    public func load() throws -> Catalog {
        guard let index: Index = try read("kids/index.json") else { throw CatalogError.missing("kids/index.json") }
        var places: [Place] = []
        var seen: Set<String> = []
        for entry in index.categories {
            guard let file: CategoryFile = try read("kids/" + entry.file) else {
                throw CatalogError.missing("kids/" + entry.file)
            }
            for place in file.places where seen.insert(place.id).inserted {
                places.append(place)
            }
        }
        // The route files are optional.
        let pairs: PairsFile? = try read("routes/pairs.json")
        for pair in pairs?.pairs ?? [] {
            guard let i = places.firstIndex(where: { $0.id == pair.place }) else { continue }
            for other in pair.with where !places[i].pairsWellWith.contains(other) {
                places[i].pairsWellWith.append(other)
            }
        }
        let trails: TrailsFile? = try read("routes/trails.json")
        let routes: RoutesFile? = try read("routes/routes.json")
        return Catalog(places: places, trails: trails?.trails ?? [], routes: routes?.routes ?? [],
                       isSample: index.sample ?? false)
    }

    /// Nil when the file isn't there; throws when it is but can't be read.
    private func read<T: Decodable>(_ path: String) throws -> T? {
        let url = root.appendingPathComponent(path)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        do {
            return try JSONDecoder().decode(T.self, from: Data(contentsOf: url))
        } catch {
            throw CatalogError.unreadable("\(path): \(error)")
        }
    }
}
