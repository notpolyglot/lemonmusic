import Foundation
import LemonMusicShared

/// Listens on the Mach service launchd gave us and keeps track of connected apps.
final class PlayerXPCService: NSObject, NSXPCListenerDelegate {
    private var listener: NSXPCListener?
    private var clients: [ObjectIdentifier: NSXPCConnection] = [:]

    var clientCount: Int { clients.count }

    func start() {
        let l = NSXPCListener(machServiceName: LemonMusicIDs.machService)
        l.delegate = self
        l.resume()
        listener = l
    }

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection c: NSXPCConnection) -> Bool {
        // Only our own app (and later the widget) may drive the engine.
        c.setCodeSigningRequirement(#"identifier "app.lemon.LemonMusic" or identifier "app.lemon.LemonMusic.Widget""#)
        c.exportedInterface = .playerService
        c.exportedObject = ServiceHandler()
        c.remoteObjectInterface = .playerClient
        let id = ObjectIdentifier(c)
        c.invalidationHandler = { [weak self] in
            DispatchQueue.main.async { self?.removeClient(id) }
        }
        c.interruptionHandler = c.invalidationHandler
        DispatchQueue.main.async {
            self.clients[id] = c
            Engine.shared.scheduleIdleExit()
        }
        c.resume()
        return true
    }

    private func removeClient(_ id: ObjectIdentifier) {
        guard clients.removeValue(forKey: id) != nil else { return }
        if clients.isEmpty { Engine.shared.library.releaseMemory() }
        Engine.shared.scheduleIdleExit()
    }

    func broadcastState(_ state: PlayerState) {
        guard !clients.isEmpty, let data = try? JSONEncoder.lemon.encode(state) else { return }
        for c in clients.values { (c.remoteObjectProxy as? PlayerClient)?.stateChanged(data) }
    }

    func broadcastLibrary(_ library: Library) {
        guard !clients.isEmpty, let data = try? JSONEncoder.lemon.encode(library) else { return }
        for c in clients.values { (c.remoteObjectProxy as? PlayerClient)?.libraryChanged(data) }
    }
}

/// Receives XPC calls (on an XPC queue) and runs them on the main thread.
private final class ServiceHandler: NSObject, PlayerService {
    private func main(_ work: @escaping (Engine) -> Void) {
        DispatchQueue.main.async { work(Engine.shared) }
    }

    func fetchState(reply: @escaping (Data) -> Void) {
        main { reply((try? JSONEncoder.lemon.encode($0.state)) ?? Data()) }
    }

    func fetchLibrary(reply: @escaping (Data) -> Void) {
        main { e in
            reply((try? JSONEncoder.lemon.encode(e.library.current())) ?? Data())
            e.library.rescan()
        }
    }

    func setMusicFolder(_ path: String) { main { $0.library.setFolder(path) } }
    func rescan() { main { $0.library.rescan() } }
    func play(_ paths: [String], startAt index: Int) { main { $0.play(paths: paths, startAt: index) } }
    func togglePlayPause() { main { $0.togglePlayPause() } }
    func next() { main { $0.next() } }
    func previous() { main { $0.previous() } }
    func seek(to seconds: Double) { main { $0.seek(to: seconds) } }
    func setVolume(_ volume: Double) { main { $0.setVolume(volume) } }
    func setShuffle(_ on: Bool) { main { $0.setShuffle(on) } }
    func setRepeatMode(_ mode: Int) { main { $0.setRepeatMode(RepeatMode(rawValue: mode) ?? .off) } }
}
