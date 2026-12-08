# Architecture

LemonMusic is two processes connected over XPC (Apple's inter-process messaging):

```
LemonMusic.app  (window, SwiftUI)                 LemonMusicPlayer  (engine, AppKit only)
  PlayerModel ── NSXPCConnection ──────────────▶  PlayerXPCService ─▶ Engine ─▶ SFBAudioEngine
  (remote control; mirrors state)  ◀── pushes ──  (stateChanged / libraryChanged)
  quits when its window closes                    menu bar · Control Center · media keys
                                                  quits itself when idle
```

## Source layout

```
Package.swift                     3 targets; SFBAudioEngine is a dependency of the engine only
Resources/Info.plist              window app bundle
Resources/Player/Info.plist       engine bundle (LSUIElement: no Dock icon)
Resources/app.lemon.LemonMusic.Player.plist   launchd agent template (bundled in the app)
Sources/
  LemonMusicShared/PlayerProtocol.swift   XPC protocols, IDs, Codable PlayerState/Track/Library
  LemonMusic/                              the window app
    LemonMusicApp.swift      single Window scene; quits after the last window closes
    PlayerModel.swift        XPC client, mirrors engine state, sends commands, folder picker
    AgentInstaller.swift     installs/updates the per-user launchd agent for the engine
    Views/                   ContentView, TrackListView (Table), PlayerBar, PlaybackCommands
  LemonMusicPlayer/                        the background engine
    main.swift               accessory app (no Dock icon / ⌘Tab)
    Engine.swift             playback, queue, shuffle/repeat, gapless, session save/restore, idle exit
    PlayerXPCService.swift   Mach-service listener, client tracking, broadcasts
    LibraryStore.swift       folder scan with an on-disk tag cache
    TrackInfo.swift          tags and artwork via TagLib (SFBAudioEngine), artwork thumbnails
    NowPlaying.swift         MPNowPlayingInfoCenter + MPRemoteCommandCenter
    StatusMenu.swift         menu bar icon with an AppKit Now Playing panel
scripts/
  build-app.sh               builds and signs the app (+ engine, frameworks), --dmg
  make-icon.swift            draws the app icon
  bump-version.sh            bumps the version in both Info.plists
```

## How it works

- **Starting the engine:** the app installs a per-user launchd agent (`~/Library/LaunchAgents/app.lemon.LemonMusic.Player.plist`) that declares a Mach service. launchd starts the engine **on demand** the first time the app connects, never at login. A plain launchd agent is used instead of `SMAppService.agent` because SMAppService records the engine's code signature, and with ad-hoc signing that changes on every update, after which launchd refuses to start it. `AgentInstaller` rewrites the plist when the app moves and removes any older SMAppService registration.
- **XPC:** `PlayerService` (app → engine commands) and `PlayerClient` (engine → app pushes). Payloads are JSON `Data`, so no secure-coding class lists are needed. The engine only accepts connections whose code-signing identifier is `app.lemon.LemonMusic` (or a future widget).
- **No polling:** `PlayerState` is sent only when something changes (play/pause, track change, seek). It carries `position` + `timestamp`, and the window extrapolates the playing position. Its progress row redraws once a second, and only while playing. The menu-bar panel ticks only while its menu is open.
- **Playback (`Engine`):** SFBAudioEngine's `AudioPlayer`. The following track is decoded and **enqueued** ahead of time for gapless playback, tracked by decoder identity so "now playing" callbacks can't be mixed up. Shuffle keeps the current song first and shuffles the rest. Previous restarts the song if more than 3 seconds in. A failing file is skipped.
- **Session:** queue, order, position, shuffle and repeat are saved to the engine's defaults, and restored next launch (loaded lazily on the first Play).
- **Idle exit:** with no app connected and nothing playing, the engine quits after 20 s, or after 5 min if a song is paused and can be resumed. That's why it uses no memory at all when you're not listening.
- **Library (`LibraryStore`):** walks the folder on a utility queue (skipping hidden files and package contents) and reads tags only for files that are new or changed. The cache lives at `~/Library/Caches/app.lemon.LemonMusic.Player/library-v1.json`, keyed by path, modification date and size. The track list is dropped from memory when the last app disconnects.
- **Artwork (`TrackInfo`):** embedded front cover, else `cover/folder/front/album.(jpg|png|webp)` next to the file, downscaled with ImageIO to a 256 px JPEG with caching off, so full-size images are never kept. `malloc_zone_pressure_relief` returns tag-reading memory to the system after each track change.

## Memory (measured)

On an M5 Mac with macOS 26, while playing music: the engine's physical footprint was **~22 MB** at ~0.3% CPU, and the window app (only while open) **~55–63 MB**. When nothing is playing and the window is closed, neither process runs.
