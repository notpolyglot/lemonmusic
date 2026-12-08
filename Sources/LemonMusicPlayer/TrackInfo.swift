import Foundation
import ImageIO
import SFBAudioEngine
import UniformTypeIdentifiers

/// Tags for one file, read with SFBAudioEngine (TagLib under the hood).
struct TrackInfo {
    var title: String
    var artist: String
    var album: String
    var trackNumber: Int
    var duration: Double
    var artwork: Data?

    /// Reads tags and properties. Artwork is only decoded when asked for, and is
    /// shrunk to a small JPEG so the engine never holds full-size images.
    static func read(path: String, artwork wantArtwork: Bool = true) -> TrackInfo {
        let url = URL(fileURLWithPath: path)
        let fallbackTitle = url.deletingPathExtension().lastPathComponent
        return autoreleasepool {
            guard let file = try? AudioFile(readingPropertiesAndMetadataFrom: url) else {
                return TrackInfo(title: fallbackTitle, artist: "", album: "", trackNumber: 0, duration: 0,
                                 artwork: wantArtwork ? folderArtwork(for: url) : nil)
            }
            let m = file.metadata
            var art: Data?
            if wantArtwork {
                let pic = m.attachedPictures(ofType: .frontCover).first ?? m.attachedPictures.first
                art = pic.flatMap { thumbnail(from: $0.imageData) } ?? folderArtwork(for: url)
            }
            return TrackInfo(
                title: nonEmpty(m.title) ?? fallbackTitle,
                artist: nonEmpty(m.artist) ?? nonEmpty(m.albumArtist) ?? "",
                album: nonEmpty(m.albumTitle) ?? "",
                trackNumber: m.trackNumber ?? 0,
                duration: file.properties.duration ?? 0,
                artwork: art
            )
        }
    }

    private static func nonEmpty(_ s: String?) -> String? {
        guard let s = s?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        return s
    }

    /// cover.jpg / folder.png / … next to the file.
    private static func folderArtwork(for url: URL) -> Data? {
        let dir = url.deletingLastPathComponent()
        for name in ["cover", "folder", "front", "album", "Cover", "Folder", "Front", "Album"] {
            for ext in ["jpg", "jpeg", "png", "webp"] {
                let f = dir.appendingPathComponent("\(name).\(ext)")
                if let data = try? Data(contentsOf: f), let t = thumbnail(from: data) { return t }
            }
        }
        return nil
    }

    /// Downscales image data to a small JPEG (256 px is plenty for the menu,
    /// Control Center and the window's player bar).
    ///
    /// Caching is off: otherwise ImageIO keeps the full-size decoded cover
    /// (often 1000–3000 px, several MB) around after the thumbnail is made.
    static func thumbnail(from data: Data, maxPixels: Int = 256) -> Data? {
        let noCache = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let src = CGImageSourceCreateWithData(data as CFData, noCache) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCache: false,
            kCGImageSourceShouldCacheImmediately: false,
        ]
        guard let img = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, img, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return out as Data
    }
}
