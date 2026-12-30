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
                let target = staging.appendingPathComponent(path)
                try files.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                if base.files[path] == version { continue }
                if current.files[path] == version, let old = active?.appendingPathComponent(path),
                   files.fileExists(atPath: old.path) {
                    try files.copyItem(at: old, to: target)
                } else {
                    try await fetch(Self.site.appendingPathComponent(path)).write(to: target)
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
