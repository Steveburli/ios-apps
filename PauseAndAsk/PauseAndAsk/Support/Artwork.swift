import ImageIO
import SwiftUI
import UIKit

/// Loads covers and shrinks them. Podcast covers are often 3000 pixels wide, which would use a
/// lot of memory in a list.
enum ArtworkLoader {
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 150
        return cache
    }()

    private static func key(_ url: URL, _ pixels: Int) -> NSString {
        "\(pixels)|\(url.absoluteString)" as NSString
    }

    static func cached(_ url: URL, pixels: Int) -> UIImage? {
        cache.object(forKey: key(url, pixels))
    }

    static func image(_ url: URL, pixels: Int) async -> UIImage? {
        if let found = cached(url, pixels: pixels) { return found }
        guard let (data, _) = try? await URLSession.shared.data(from: url) else { return nil }
        let image = await Task.detached(priority: .utility) { shrink(data, pixels: pixels) }.value
        if let image { cache.setObject(image, forKey: key(url, pixels)) }
        return image
    }

    private static func shrink(_ data: Data, pixels: Int) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: pixels,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary).map { UIImage(cgImage: $0) }
    }
}

/// A show's or episode's cover, or its initials on a color while there's no picture.
struct Artwork: View {
    let url: URL?
    let title: String
    let size: CGFloat

    @Environment(\.displayScale) private var scale
    @State private var image: UIImage?

    private var pixels: Int { Int(size * scale) }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: max(6, size * 0.09)) }

    var body: some View {
        ZStack {
            if let image = image ?? url.flatMap({ ArtworkLoader.cached($0, pixels: pixels) }) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay { shape.strokeBorder(.black.opacity(0.08)) }
        .accessibilityHidden(true)
        .task(id: url) {
            image = nil
            guard let url else { return }
            image = await ArtworkLoader.image(url, pixels: pixels)
        }
    }

    private static let colors: [UInt32] = [0x8C4A3C, 0x3F6B57, 0x3E5C8A, 0x7A5C93, 0x9A6B2F, 0x2F6F7A]

    private var placeholder: some View {
        let sum = title.unicodeScalars.reduce(0) { ($0 + Int($1.value)) % 9973 }
        let initials = title.split(separator: " ").filter { $0.first?.isLetter == true }.prefix(2)
            .compactMap(\.first).map { String($0).uppercased() }.joined()
        return ZStack {
            Color(uiColor: UIColor(hex: Artwork.colors[sum % Artwork.colors.count]))
            Text(initials)
                .font(.system(size: size * 0.36, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(0.92))
        }
    }
}
