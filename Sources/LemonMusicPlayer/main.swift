// LemonMusicPlayer: the background engine.
//
// launchd starts it on demand the first time the app (or widget) connects to
// its Mach service. It plays audio, owns the queue and the music folder, shows
// the menu bar icon and talks to Control Center / media keys. It never shows
// in the Dock or ⌘Tab, and it quits itself once nothing is playing and no app
// is connected (see `Engine.scheduleIdleExit`).
import AppKit

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = EngineAppDelegate()
app.delegate = delegate
app.run()

final class EngineAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        Engine.shared.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        Engine.shared.saveSession()
    }
}
