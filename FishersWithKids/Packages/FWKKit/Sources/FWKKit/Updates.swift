import Foundation

/// The list of data files and their versions: `data/version.json` on the site.
public struct DataVersion: Codable, Equatable, Sendable {
    public let built: String
    public let files: [String: String]

    public init(built: String, files: [String: String]) {
        self.built = built
        self.files = files
    }
}

/// Downloads only the files that changed. Anything that goes wrong leaves the
/// bundled copy, or the last good download, in place.
public struct DataUpdater: Sendable {
    public static let site = URL(string: "https://fisherswithkids.com/data/")!

    public let folder: URL
    public let bundled: URL
    public let fetch: @Sendable (URL) async throws -> Data

    public init(folder: URL, bundled: URL = Catalog.bundledRoot,
                fetch: @escaping @Sendable (URL) async throws -> Data = DataUpdater.download) {
        self.folder = folder
        self.bundled = bundled
        self.fetch = fetch
    }

    public static func download(_ url: URL) async throws -> Data {
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw CatalogError.missing(url.lastPathComponent) }
        return data
    }

    private static func version(at url: URL) -> DataVersion? {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(DataVersion.self, from: $0) }
    }

    /// Where the downloaded files are, or nil when the bundled copy is what to use.
    public var active: URL? {
        guard let mine = Self.version(at: folder.appendingPathComponent("version.json")),
              let base = Self.version(at: bundled.appendingPathComponent("version.json")),
              mine.built >= base.built else { return nil }
        return folder
    }

    /// Paths stay inside the data folder.
    static func safe(_ path: String) -> Bool {
        !path.hasPrefix("/") && !path.contains("..") && path.allSatisfy { $0.isLetter || $0.isNumber || "-_./".contains($0) }
    }

    /// The site's map of island places, which the app keeps only as `twins.json`.
    static let mapFile = "places.geojson"

    static func twins(fromMap data: Data) throws -> Data {
        struct Map: Decodable {
            struct Feature: Decodable {
                struct Properties: Decodable {
                    let slug: String
                    let category: String?
                    let open_season: String?
                    let closed_until: String?
                }
                let properties: Properties
            }
            let features: [Feature]
        }
        var twins: [String: [String: String]] = [:]
        for feature in try JSONDecoder().decode(Map.self, from: data).features {
            let place = feature.properties
            twins[place.slug] = ["category": place.category ?? "", "open_season": place.open_season ?? "",
                                 "closed_until": place.closed_until ?? ""]
        }
        return try JSONEncoder().encode(twins)
    }

    /// True when something new was saved.
    @discardableResult
    public func update() async -> Bool {
        guard let data = try? await fetch(Self.site.appendingPathComponent("version.json")),
              let remote = try? JSONDecoder().decode(DataVersion.self, from: data),
              let base = Self.version(at: bundled.appendingPathComponent("version.json")),
              remote.built >= base.built else { return false }
        let current = active.flatMap { Self.version(at: $0.appendingPathComponent("version.json")) } ?? base
        if remote.files == current.files { return false }

        let files = FileManager.default
        let staging = folder.deletingLastPathComponent().appendingPathComponent("data-download", isDirectory: true)
        try? files.removeItem(at: staging)
        defer { try? files.removeItem(at: staging) }
        do {
            for (path, version) in remote.files {
                guard Self.safe(path) else { return false }
                let isMap = path == Self.mapFile
                let name = isMap ? "twins.json" : path
                let target = staging.appendingPathComponent(name)
                try files.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                if base.files[path] == version { continue }
                if current.files[path] == version, let old = active?.appendingPathComponent(name),
                   files.fileExists(atPath: old.path) {
                    try files.copyItem(at: old, to: target)
                } else {
                    var body = try await fetch(Self.site.appendingPathComponent(path))
                    if isMap { body = try Self.twins(fromMap: body) }
                    try body.write(to: target)
                }
            }
            try files.createDirectory(at: staging, withIntermediateDirectories: true)
            try data.write(to: staging.appendingPathComponent("version.json"))
            // Only keep it if the whole set still loads.
            _ = try Catalog(root: bundled, updates: staging)
            try? files.removeItem(at: folder)
            try files.moveItem(at: staging, to: folder)
            return true
        } catch {
            return false
        }
    }
}
