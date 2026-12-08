import Foundation
import LemonMusicShared
import SFBAudioEngine

/// The music folder and the tracks in it.
///
/// Tags are cached on disk (keyed by path + modification date + size), so a
/// rescan only opens files that are new or changed. The track list is only kept
/// in memory while an app is connected; `releaseMemory()` drops it.
final class LibraryStore {
    private(set) var library = Library()
    private var generation = 0
    private let queue = DispatchQueue(label: "LemonMusic.library", qos: .utility)

    private struct CachedTrack: Codable {
        var modified: Double
        var size: Int
        var track: Track
    }

    var folder: String? {
        get { UserDefaults.standard.string(forKey: "musicFolder") }
        set { UserDefaults.standard.set(newValue, forKey: "musicFolder") }
    }

    private var cacheURL: URL {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(LemonMusicIDs.player, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("library-v1.json")
    }

    /// Extensions SFBAudioEngine can decode.
    static let audioExtensions: Set<String> = {
        Set(AudioDecoder.supportedPathExtensions.map { $0.lowercased() })
            .union(DSDDecoder.supportedPathExtensions.map { $0.lowercased() })
    }()

    func setFolder(_ path: String) {
        folder = path
        library = Library(folder: path, tracks: [], isScanning: true)
        Engine.shared.service.broadcastLibrary(library)
        rescan()
    }

    /// Current library; loads the on-disk cache if the list was released.
    func current() -> Library {
        if library.folder != folder || (library.tracks.isEmpty && !library.isScanning) {
            library = Library(folder: folder, tracks: cachedTracks(for: folder), isScanning: false)
        }
        return library
    }

    func releaseMemory() {
        generation += 1 // cancels a running scan
        library = Library(folder: folder)
    }

    /// Walks the folder on a background queue and publishes the result.
    func rescan() {
        guard let folder else {
            library = Library()
            Engine.shared.service.broadcastLibrary(library)
            return
        }
        generation += 1
        let gen = generation
        library.isScanning = true
        library.folder = folder
        Engine.shared.service.broadcastLibrary(library)
        let cacheURL = self.cacheURL

        queue.async { [weak self] in
            let tracks = Self.scan(folder: folder, cacheURL: cacheURL) { self?.generation != gen }
            DispatchQueue.main.async {
                guard let self, self.generation == gen, let tracks else { return }
                self.library = Library(folder: folder, tracks: tracks, isScanning: false)
                Engine.shared.service.broadcastLibrary(self.library)
            }
        }
    }

    private func cachedTracks(for folder: String?) -> [Track] {
        guard let folder,
              let data = try? Data(contentsOf: cacheURL),
              let cache = try? JSONDecoder.lemon.decode([String: CachedTrack].self, from: data)
        else { return [] }
        let prefix = folder.hasSuffix("/") ? folder : folder + "/"
        return cache.values.map(\.track).filter { $0.id.hasPrefix(prefix) }.sorted(by: Self.order)
    }

    private static func order(_ a: Track, _ b: Track) -> Bool {
        a.id.localizedStandardCompare(b.id) == .orderedAscending
    }

    /// Returns nil if cancelled.
    private static func scan(folder: String, cacheURL: URL, cancelled: () -> Bool) -> [Track]? {
        let root = URL(fileURLWithPath: folder, isDirectory: true)
        var cache: [String: CachedTrack] = [:]
        if let data = try? Data(contentsOf: cacheURL),
           let c = try? JSONDecoder.lemon.decode([String: CachedTrack].self, from: data) {
            cache = c
        }

        let keys: [URLResourceKey] = [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey]
        guard let walker = FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return [] }

        let rootPath = root.standardizedFileURL.path
        var tracks: [Track] = []
        var fresh: [String: CachedTrack] = [:]
        var read = 0
        for case let url as URL in walker {
            if cancelled() { return nil }
            guard audioExtensions.contains(url.pathExtension.lowercased()),
                  let rv = try? url.resourceValues(forKeys: Set(keys)), rv.isRegularFile == true
            else { continue }
            let path = url.standardizedFileURL.path
            let modified = rv.contentModificationDate?.timeIntervalSince1970 ?? 0
            let size = rv.fileSize ?? 0

            let track: Track
            if let c = cache[path], c.modified == modified, c.size == size {
                track = c.track
            } else {
                let info = TrackInfo.read(path: path, artwork: false)
                var rel = url.deletingLastPathComponent().standardizedFileURL.path
                rel = rel.count > rootPath.count ? String(rel.dropFirst(rootPath.count + 1)) : ""
                track = Track(id: path, title: info.title, artist: info.artist, album: info.album,
                              trackNumber: info.trackNumber, duration: info.duration, folder: rel)
                read += 1
            }
            fresh[path] = CachedTrack(modified: modified, size: size, track: track)
            tracks.append(track)
        }

        // Keep cache entries for other folders (switching back is then instant).
        let prefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
        for (k, v) in cache where !k.hasPrefix(prefix) { fresh[k] = v }
        if read > 0 || fresh.count != cache.count,
           let data = try? JSONEncoder.lemon.encode(fresh) {
            try? data.write(to: cacheURL, options: .atomic)
        }
        return tracks.sorted(by: order)
    }
}
