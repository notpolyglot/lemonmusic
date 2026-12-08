import SwiftUI

/// Menu bar commands for the window app.
struct PlaybackCommands: Commands {
    let player: PlayerModel

    var body: some Commands {
        // Single-window app: no File ▸ New Window.
        CommandGroup(replacing: .newItem) {
            Button("Choose Music Folder…") { player.chooseFolder() }
                .keyboardShortcut("o")
            Button("Rescan Folder") { player.rescan() }
                .keyboardShortcut("r")
        }
        CommandMenu("Playback") {
            Button("Play/Pause") { player.togglePlayPause() }
                .keyboardShortcut("p")
            Button("Next") { player.next() }
                .keyboardShortcut(.rightArrow)
            Button("Previous") { player.previous() }
                .keyboardShortcut(.leftArrow)
            Divider()
            Button("Shuffle") { player.toggleShuffle() }
                .keyboardShortcut("s")
            Button("Repeat") { player.cycleRepeat() }
                .keyboardShortcut("l")
            Divider()
            Button("Volume Up") { player.setVolume(min(1, player.state.volume + 0.1)) }
                .keyboardShortcut(.upArrow)
            Button("Volume Down") { player.setVolume(max(0, player.state.volume - 0.1)) }
                .keyboardShortcut(.downArrow)
        }
    }
}
