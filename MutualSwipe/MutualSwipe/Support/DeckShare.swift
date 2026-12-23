import CoreTransferable
import Foundation
import MutualKit
import UniformTypeIdentifiers

/// The file behind Share deck. It's written only when someone picks where to
/// send it, after looking up (in Apple Maps) any place that has no location.
struct DeckShare: Transferable {
    let file: DeckFile
    let looksUpPlaces: Bool

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .json) { share in
            SentTransferredFile(try await share.write())
        }
        .suggestedFileName { $0.file.fileName }
    }

    private func write() async throws -> URL {
        var file = file
        if looksUpPlaces {
            for index in file.places.indices where !file.places[index].hasLocation {
                // A place Maps can't find still goes in by name.
                guard let found = await PlaceFinder.find(file.places[index].searchText) else { continue }
                file.places[index].lat = found.latitude
                file.places[index].lon = found.longitude
                if file.places[index].address == nil, !found.address.isEmpty {
                    file.places[index].address = found.address
                }
            }
        }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(file.fileName)
        try file.data().write(to: url)
        return url
    }
}
