import Foundation

/// Names shared by the app, the engine and the launchd agent plist.
public enum LemonMusicIDs {
    /// Bundle ID of the window app.
    public static let app = "app.lemon.LemonMusic"
    /// Bundle ID of the background engine (and the launchd label).
    public static let player = "app.lemon.LemonMusic.Player"
    /// Mach service the engine listens on. launchd starts the engine on demand
    /// the first time something connects to it.
    public static let machService = "app.lemon.LemonMusic.Player"
    /// File name of the agent plist inside LemonMusic.app/Contents/Library/LaunchAgents.
    public static let agentPlist = "app.lemon.LemonMusic.Player.plist"
}

/// Calls the app (or anything else) makes on the engine.
/// Payloads are JSON `Data` so no NSSecureCoding class lists are needed.
@objc public protocol PlayerService {
    /// Current `PlayerState` as JSON.
    func fetchState(reply: @escaping (Data) -> Void)
    /// Current `Library` as JSON. Also kicks off a background rescan; the
    /// result arrives later through `PlayerClient.libraryChanged`.
    func fetchLibrary(reply: @escaping (Data) -> Void)
    func setMusicFolder(_ path: String)
    func rescan()

    /// Replace the queue with `paths` and start playing `paths[index]`.
    func play(_ paths: [String], startAt index: Int)
    func togglePlayPause()
    func next()
    func previous()
    func seek(to seconds: Double)
    func setVolume(_ volume: Double)
    func setShuffle(_ on: Bool)
    func setRepeatMode(_ mode: Int)
}

/// Pushes from the engine to connected apps.
@objc public protocol PlayerClient {
    func stateChanged(_ json: Data)
    func libraryChanged(_ json: Data)
}

public enum RepeatMode: Int, Codable, Sendable {
    case off = 0, all = 1, one = 2
}

/// Snapshot of playback. Sent only when something changes (play/pause, track
/// change, seek). Apps extrapolate the position from `position` + `timestamp`,
/// so nothing has to be polled while music plays.
public struct PlayerState: Codable, Equatable, Sendable {
    public var isPlaying = false
    public var path: String?
    public var title: String?
    public var artist: String?
    public var album: String?
    public var duration: Double = 0
    /// Position in seconds at `timestamp`.
    public var position: Double = 0
    public var timestamp: Date = .distantPast
    public var volume: Double = 1
    public var queueIndex = 0
    public var queueCount = 0
    public var shuffle = false
    public var repeatMode: RepeatMode = .off
    /// Small JPEG of the cover art (≤ 256 px), or nil.
    public var artwork: Data?

    public init() {}

    /// Position extrapolated to `date`.
    public func position(at date: Date) -> Double {
        guard isPlaying else { return position }
        let p = position + date.timeIntervalSince(timestamp)
        return duration > 0 ? min(p, duration) : p
    }
}

public struct Track: Codable, Identifiable, Hashable, Sendable {
    /// Absolute file path.
    public var id: String
    public var title: String
    public var artist: String
    public var album: String
    public var trackNumber: Int
    public var duration: Double
    /// Folder path relative to the music folder ("" for the top level).
    public var folder: String

    public init(id: String, title: String, artist: String, album: String,
                trackNumber: Int, duration: Double, folder: String) {
        self.id = id; self.title = title; self.artist = artist; self.album = album
        self.trackNumber = trackNumber; self.duration = duration; self.folder = folder
    }
}

public struct Library: Codable, Equatable, Sendable {
    public var folder: String?
    public var tracks: [Track] = []
    public var isScanning = false
    public init(folder: String? = nil, tracks: [Track] = [], isScanning: Bool = false) {
        self.folder = folder; self.tracks = tracks; self.isScanning = isScanning
    }
}

public extension JSONEncoder {
    static let lemon: JSONEncoder = JSONEncoder()
}
public extension JSONDecoder {
    static let lemon: JSONDecoder = JSONDecoder()
}

public extension NSXPCInterface {
    static var playerService: NSXPCInterface { NSXPCInterface(with: PlayerService.self) }
    static var playerClient: NSXPCInterface { NSXPCInterface(with: PlayerClient.self) }
}
