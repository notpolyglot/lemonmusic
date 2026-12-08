import AppKit
import LemonMusicShared
import Observation
import ServiceManagement

/// The app's view of the engine: connects over XPC, mirrors its state and
/// library, and forwards commands. Nothing is polled; the engine pushes changes.
@MainActor @Observable
final class PlayerModel {
    var state = PlayerState()
    var library = Library()
    var artwork: NSImage?
    /// Shown instead of the UI when the engine can't be reached.
    var problem: Problem?

    enum Problem: Equatable {
        case notBundled
        case failed(String)
    }

    @ObservationIgnored private var connection: NSXPCConnection?
    @ObservationIgnored private var receiver: ClientReceiver?
    @ObservationIgnored private var artworkPath: String?

    // MARK: Connection

    func connect() {
        guard connection == nil, !connecting else { return }
        connecting = true
        Task {
            defer { connecting = false }
            guard await registerAgent() else { return }
            openConnection()
        }
    }

    @ObservationIgnored private var connecting = false

    private func openConnection() {

        let c = NSXPCConnection(machServiceName: LemonMusicIDs.machService, options: [])
        c.remoteObjectInterface = .playerService
        c.exportedInterface = .playerClient
        let r = ClientReceiver(model: self)
        c.exportedObject = r
        receiver = r
        c.interruptionHandler = { [weak self] in
            // The engine crashed or was quit. Talking to it again makes launchd
            // start a fresh one.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self?.refresh() }
        }
        c.invalidationHandler = { [weak self] in
            DispatchQueue.main.async { self?.connection = nil }
        }
        c.resume()
        connection = c
        refresh()
    }

    /// Installs the launchd agent that starts the engine on demand.
    private func registerAgent() async -> Bool {
        guard Bundle.main.bundleURL.pathExtension == "app" else {
            problem = .notBundled
            return false
        }
        do {
            try await AgentInstaller.ensureInstalled()
            problem = nil
            return true
        } catch {
            problem = .failed(error.localizedDescription)
            return false
        }
    }

    func retry() {
        connection?.invalidate()
        connection = nil
        connect()
    }

    private var engine: PlayerService? {
        connection?.remoteObjectProxyWithErrorHandler { error in
            NSLog("LemonMusic: engine call failed: \(error)")
        } as? PlayerService
    }

    func refresh() {
        engine?.fetchState { data in
            Task { @MainActor [weak self] in self?.apply(stateJSON: data) }
        }
        engine?.fetchLibrary { data in
            Task { @MainActor [weak self] in self?.apply(libraryJSON: data) }
        }
    }

    func apply(stateJSON data: Data) {
        guard let s = try? JSONDecoder.lemon.decode(PlayerState.self, from: data) else { return }
        if s.path != artworkPath {
            artworkPath = s.path
            artwork = s.artwork.flatMap(NSImage.init(data:))
        }
        if s != state { state = s }
    }

    func apply(libraryJSON data: Data) {
        guard let l = try? JSONDecoder.lemon.decode(Library.self, from: data) else { return }
        if l != library { library = l }
    }

    // MARK: Commands

    func play(_ tracks: [Track], startAt index: Int) {
        engine?.play(tracks.map(\.id), startAt: index)
    }
    func togglePlayPause() { engine?.togglePlayPause() }
    func next() { engine?.next() }
    func previous() { engine?.previous() }
    func seek(to t: Double) { engine?.seek(to: t) }
    func setVolume(_ v: Double) {
        state.volume = v // feels instant while dragging
        engine?.setVolume(v)
    }
    func toggleShuffle() { engine?.setShuffle(!state.shuffle) }
    func cycleRepeat() {
        let nextMode: RepeatMode = switch state.repeatMode {
        case .off: .all
        case .all: .one
        case .one: .off
        }
        engine?.setRepeatMode(nextMode.rawValue)
    }
    func rescan() { engine?.rescan() }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Use This Folder"
        panel.message = "Choose the folder LemonMusic should open every time."
        if let f = library.folder {
            panel.directoryURL = URL(fileURLWithPath: f)
        } else {
            panel.directoryURL = FileManager.default.urls(for: .musicDirectory, in: .userDomainMask).first
        }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        library = Library(folder: url.path, tracks: [], isScanning: true)
        engine?.setMusicFolder(url.path)
    }
}

/// Receives pushes from the engine (on an XPC queue).
private final class ClientReceiver: NSObject, PlayerClient {
    weak var model: PlayerModel?
    init(model: PlayerModel) { self.model = model }

    func stateChanged(_ json: Data) {
        Task { @MainActor [weak model] in model?.apply(stateJSON: json) }
    }

    func libraryChanged(_ json: Data) {
        Task { @MainActor [weak model] in model?.apply(libraryJSON: json) }
    }
}
