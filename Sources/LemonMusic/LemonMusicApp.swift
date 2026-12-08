// LemonMusic: the window app. It's only a remote control for the background
// engine (LemonMusicPlayer). It shows in the Dock and ⌘Tab while its window is
// open, and quits as soon as the window closes; the music keeps playing in the
// engine.
import AppKit
import SwiftUI

@main
struct LemonMusicApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var player = PlayerModel()

    var body: some Scene {
        Window("LemonMusic", id: "main") {
            ContentView()
                .environment(player)
                .frame(minWidth: 620, minHeight: 380)
                .onAppear { player.connect() }
        }
        .defaultSize(width: 900, height: 600)
        .commands { PlaybackCommands(player: player) }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // `swift run` starts us as a bare binary; make it a normal app anyway.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
    }

    /// Closing the window quits the app. The engine keeps playing.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
