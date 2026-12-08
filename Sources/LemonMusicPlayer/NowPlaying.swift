import AppKit
import LemonMusicShared
import MediaPlayer

/// Control Center "Now Playing", the keyboard's media keys and AirPods controls.
final class NowPlaying {
    private var artworkFor: String?
    private var artwork: MPMediaItemArtwork?

    func install(engine: Engine) {
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { _ in engine.resume(); return .success }
        c.pauseCommand.addTarget { _ in engine.pause(); return .success }
        c.togglePlayPauseCommand.addTarget { _ in engine.togglePlayPause(); return .success }
        c.nextTrackCommand.addTarget { _ in engine.next(); return .success }
        c.previousTrackCommand.addTarget { _ in engine.previous(); return .success }
        c.changePlaybackPositionCommand.addTarget { event in
            guard let e = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            engine.seek(to: e.positionTime)
            return .success
        }
    }

    func update(_ s: PlayerState) {
        let center = MPNowPlayingInfoCenter.default()
        guard s.path != nil else {
            center.nowPlayingInfo = nil
            center.playbackState = .stopped
            return
        }
        if artworkFor != s.path {
            artworkFor = s.path
            artwork = s.artwork.flatMap(NSImage.init(data:)).map { img in
                MPMediaItemArtwork(boundsSize: img.size) { _ in img }
            }
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: s.title ?? "",
            MPMediaItemPropertyArtist: s.artist ?? "",
            MPMediaItemPropertyAlbumTitle: s.album ?? "",
            MPMediaItemPropertyPlaybackDuration: s.duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: s.position,
            MPNowPlayingInfoPropertyPlaybackRate: s.isPlaying ? 1.0 : 0.0,
        ]
        if let artwork { info[MPMediaItemPropertyArtwork] = artwork }
        center.nowPlayingInfo = info
        center.playbackState = s.isPlaying ? .playing : .paused
    }
}
