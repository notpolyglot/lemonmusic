import AppKit
import LemonMusicShared
import SFBAudioEngine

/// Owns playback and the queue. Everything here runs on the main thread;
/// SFBAudioEngine delegate callbacks are hopped onto it.
final class Engine: NSObject {
    static let shared = Engine()

    private let player = AudioPlayer()
    let library = LibraryStore()
    let service = PlayerXPCService()
    private var statusMenu: StatusMenu!
    private let nowPlaying = NowPlaying()

    /// Paths in the order they were given.
    private var queue: [String] = []
    /// Play order: indexes into `queue` (shuffled when shuffle is on).
    private var order: [Int] = []
    /// Position in `order` of the track that is playing.
    private var orderPos = 0
    /// Position in `order` of the track handed to the player for gapless playback.
    private var enqueuedPos: Int?
    /// Identity of the decoder handed to the player for `enqueuedPos`, so its
    /// "now playing" callback can't be confused with another copy of the same file.
    private var enqueuedDecoder: ObjectIdentifier?
    /// Position to jump to as soon as the track that was just started is playing.
    private var pendingSeek: Double?
    /// True once the player has been given a file this run. A restored session
    /// is only loaded when play is pressed.
    private var loaded = false

    private(set) var state = PlayerState()
    private var idleTimer: Timer?

    private let defaults = UserDefaults.standard

    // MARK: Lifecycle

    func start() {
        player.delegate = self
        if let v = defaults.object(forKey: "volume") as? Double {
            state.volume = v
            try? player.setVolume(Float(v))
        }
        restoreSession()
        statusMenu = StatusMenu(engine: self)
        nowPlaying.install(engine: self)
        service.start()
        publishState()
        scheduleIdleExit()
    }

    /// Quit when nothing is playing and no app is connected: quickly if there's
    /// nothing to resume, after a few minutes if a track is paused.
    func scheduleIdleExit() {
        idleTimer?.invalidate()
        idleTimer = nil
        guard service.clientCount == 0, !player.isPlaying else { return }
        let delay: TimeInterval = (loaded && !player.isStopped) ? 5 * 60 : 20
        idleTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { _ in
            Engine.shared.quit(alsoApp: false)
        }
    }

    func quit(alsoApp: Bool) {
        if alsoApp {
            for app in NSRunningApplication.runningApplications(withBundleIdentifier: LemonMusicIDs.app) {
                app.terminate()
            }
        }
        if player.isPlaying { player.pause() }
        saveSession()
        NSApp.terminate(nil)
    }

    // MARK: Commands

    func play(paths: [String], startAt index: Int) {
        guard !paths.isEmpty else { return }
        queue = paths
        let start = max(0, min(index, paths.count - 1))
        order = Array(queue.indices)
        if state.shuffle {
            order.removeAll { $0 == start }
            order.shuffle()
            order.insert(start, at: 0)
            orderPos = 0
        } else {
            orderPos = start
        }
        playCurrent(seekTo: nil)
    }

    func togglePlayPause() {
        if !loaded {
            guard !queue.isEmpty else { return }
            playCurrent(seekTo: state.position > 1 ? state.position : nil)
            return
        }
        if player.isStopped {
            playCurrent(seekTo: nil)
        } else {
            _ = try? player.togglePlayPause()
        }
    }

    func pause() { if player.isPlaying { player.pause() } }
    func resume() { if !player.isPlaying { togglePlayPause() } }

    func next() {
        guard !queue.isEmpty else { return }
        if orderPos + 1 < order.count {
            orderPos += 1
        } else if state.repeatMode == .all {
            orderPos = 0
        } else {
            return
        }
        playCurrent(seekTo: nil)
    }

    func previous() {
        guard !queue.isEmpty else { return }
        // Like every player: restart the track unless we're near its start.
        if (player.currentTime ?? 0) > 3 || orderPos == 0 {
            seek(to: 0)
            return
        }
        orderPos -= 1
        playCurrent(seekTo: nil)
    }

    func seek(to seconds: Double) {
        if !loaded {
            state.position = seconds
            publishState()
            return
        }
        _ = player.seek(time: max(0, seconds))
        refreshPosition()
        publishState()
    }

    func setVolume(_ v: Double) {
        let v = max(0, min(1, v))
        try? player.setVolume(Float(v))
        state.volume = v
        defaults.set(v, forKey: "volume")
        publishState()
    }

    func setShuffle(_ on: Bool) {
        guard on != state.shuffle else { return }
        state.shuffle = on
        if !order.isEmpty {
            let current = order[orderPos]
            if on {
                var rest = Array(queue.indices).filter { $0 != current }
                rest.shuffle()
                order = [current] + rest
                orderPos = 0
            } else {
                order = Array(queue.indices)
                orderPos = current
            }
            requeueNext()
        }
        publishState()
    }

    func setRepeatMode(_ mode: RepeatMode) {
        state.repeatMode = mode
        requeueNext()
        publishState()
    }

    // MARK: Playback internals

    private func url(at pos: Int) -> URL { URL(fileURLWithPath: queue[order[pos]]) }

    private func playCurrent(seekTo: Double?) {
        guard orderPos < order.count else { return }
        enqueuedPos = nil
        enqueuedDecoder = nil
        do {
            try player.play(url(at: orderPos))
            loaded = true
            // Seeking right after play() is ignored; apply it once the track
            // is actually playing (see nowPlayingChanged).
            pendingSeek = (seekTo ?? 0) > 0 ? seekTo : nil
        } catch {
            NSLog("LemonMusic: can't play \(queue[order[orderPos]]): \(error)")
            skipAfterError()
            return
        }
        trackChanged()
    }

    /// Next position after the current one, honoring repeat.
    private func followingPos() -> Int? {
        if state.repeatMode == .one { return orderPos }
        if orderPos + 1 < order.count { return orderPos + 1 }
        if state.repeatMode == .all, !order.isEmpty { return 0 }
        return nil
    }

    /// Hand the following track to the player now, so it starts with no gap.
    private func enqueueFollowing() {
        enqueuedPos = nil
        enqueuedDecoder = nil
        guard let pos = followingPos() else { return }
        do {
            let decoder = try AudioDecoder(url: url(at: pos))
            let id = ObjectIdentifier(decoder)
            try player.enqueue(decoder)
            enqueuedPos = pos
            enqueuedDecoder = id
        } catch {
            NSLog("LemonMusic: can't queue \(queue[order[pos]]): \(error)")
        }
    }

    /// Shuffle/repeat changed: replace whatever was queued up next.
    private func requeueNext() {
        guard loaded, !player.isStopped else { return }
        player.clearQueue()
        enqueueFollowing()
    }

    private func skipAfterError() {
        if let pos = followingPos(), pos != orderPos {
            orderPos = pos
            playCurrent(seekTo: nil)
        } else {
            player.stop()
            publishState()
        }
    }

    /// A new track is the current one: update metadata, queue the next one.
    private func trackChanged() {
        let path = queue[order[orderPos]]
        let info = TrackInfo.read(path: path)
        state.path = path
        state.title = info.title
        state.artist = info.artist
        state.album = info.album
        state.duration = player.totalTime ?? info.duration
        state.artwork = info.artwork
        state.queueIndex = orderPos
        state.queueCount = order.count
        state.position = 0
        enqueueFollowing()
        refreshPosition()
        publishState()
        saveSession()
        // Reading tags and artwork churns through a few MB; hand it back to
        // the system instead of keeping it around until the next track.
        malloc_zone_pressure_relief(nil, 0)
    }

    private func refreshPosition() {
        state.isPlaying = player.isPlaying
        state.timestamp = Date()
        // Right after a track change the player still reports the previous
        // track's time for a moment. Only trust it once it's on our track.
        guard let path = state.path,
              player.nowPlaying?.inputSource.url?.standardizedFileURL.path
                == URL(fileURLWithPath: path).standardizedFileURL.path
        else { return }
        if let t = player.currentTime { state.position = t }
        if let total = player.totalTime { state.duration = total }
    }

    func publishState() {
        if loaded { refreshPosition() } else { state.isPlaying = false }
        state.queueCount = order.count
        state.queueIndex = orderPos
        service.broadcastState(state)
        statusMenu?.update(state)
        nowPlaying.update(state)
    }

    // MARK: Session (resume after the engine has quit)

    private struct Session: Codable {
        var queue: [String]
        var order: [Int]
        var orderPos: Int
        var position: Double
        var shuffle: Bool
        var repeatMode: RepeatMode
    }

    func saveSession() {
        guard !queue.isEmpty else { return }
        let s = Session(queue: queue, order: order, orderPos: orderPos,
                        position: loaded ? (player.currentTime ?? state.position) : state.position,
                        shuffle: state.shuffle, repeatMode: state.repeatMode)
        defaults.set(try? JSONEncoder.lemon.encode(s), forKey: "session")
    }

    private func restoreSession() {
        guard let data = defaults.data(forKey: "session"),
              let s = try? JSONDecoder.lemon.decode(Session.self, from: data),
              !s.queue.isEmpty, s.order.count == s.queue.count, s.orderPos < s.order.count
        else { return }
        queue = s.queue
        order = s.order
        orderPos = s.orderPos
        state.shuffle = s.shuffle
        state.repeatMode = s.repeatMode
        let path = queue[order[orderPos]]
        let info = TrackInfo.read(path: path)
        state.path = path
        state.title = info.title
        state.artist = info.artist
        state.album = info.album
        state.duration = info.duration
        state.artwork = info.artwork
        state.position = s.position
        state.timestamp = Date()
    }
}

// MARK: - AudioPlayer.Delegate

extension Engine: AudioPlayer.Delegate {
    func audioPlayer(_ audioPlayer: AudioPlayer, nowPlayingChanged nowPlaying: (any PCMDecoding)?) {
        let id = nowPlaying.map { ObjectIdentifier($0 as AnyObject) }
        DispatchQueue.main.async { [self] in
            if let t = pendingSeek, id != nil {
                pendingSeek = nil
                _ = player.seek(time: t)
                publishState()
                return
            }
            guard let id, id == enqueuedDecoder, let pos = enqueuedPos, pos < order.count else {
                // A track we started directly is now audible: send its real time.
                publishState()
                return
            }
            // The gapless-queued track just started.
            orderPos = pos
            enqueuedPos = nil
            trackChanged()
        }
    }

    func audioPlayer(_ audioPlayer: AudioPlayer, playbackStateChanged playbackState: AudioPlayer.PlaybackState) {
        DispatchQueue.main.async { [self] in
            publishState()
            if playbackState != .playing { saveSession() }
            scheduleIdleExit()
        }
    }

    func audioPlayerEndOfAudio(_ audioPlayer: AudioPlayer) {
        DispatchQueue.main.async { [self] in
            // Queue finished. Rewind to the first track, stopped.
            orderPos = 0
            state.position = 0
            loaded = false
            if !order.isEmpty {
                let info = TrackInfo.read(path: queue[order[0]])
                state.path = queue[order[0]]
                state.title = info.title
                state.artist = info.artist
                state.album = info.album
                state.duration = info.duration
                state.artwork = info.artwork
            }
            publishState()
            saveSession()
            scheduleIdleExit()
        }
    }

    func audioPlayer(_ audioPlayer: AudioPlayer, encounteredError error: any Error) {
        DispatchQueue.main.async { [self] in
            NSLog("LemonMusic: playback error: \(error)")
            skipAfterError()
        }
    }
}
