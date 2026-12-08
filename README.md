<p align="center">
  <img src="docs/images/icon.png" width="128" alt="LemonMusic icon">
</p>

<h1 align="center">LemonMusic</h1>

A light, fast music player for macOS 26 that plays a folder of music files. Pick your music folder once and it opens there every time. Music keeps playing from a tiny background engine after you close the window, with controls in the menu bar, Control Center and your keyboard's media keys.

> [!NOTE]
> **This app is vibe coded.** It was built by describing what I wanted to an AI coding assistant ([Claude Code](https://claude.com/claude-code)) and iterating on the results. It works and I use it, but expect rough edges, and read the code before trusting it with anything important.

## Memory usage

LemonMusic is split in two, so music playing in the background stays small:

| What's running | Memory | CPU |
|---|---|---|
| **Playing in the background** (window closed: only the engine runs) | **~22 MB** | ~0.3% |
| Window open (the window app, *in addition* to the engine) | ~55–63 MB | ~0% |
| Nothing playing and no window | **0 MB**: the engine quits itself | – |

Measured on an M5 Mac running macOS 26 while playing music: the "physical footprint" of each process, which is what Activity Monitor shows as *Memory*.

How it stays light:
- **Two processes.** The window is only a remote control and **quits when you close it**. Playback lives in `LemonMusicPlayer`, a background engine with no SwiftUI, no Dock icon and no window.
- **Nothing is polled.** The engine pushes changes; the window works out the playing position itself instead of asking every second.
- **Artwork is shrunk to 256 px** and full-size covers are never kept in memory.
- **The library is only held in memory while the window is open.** Tags are cached on disk, so rescans only read new or changed files.
- **The engine quits itself** about 20 seconds after you stop with nothing to resume, or after 5 minutes if a song is paused.

## Features

- **Plays a folder:** choose your music folder (⌘O) and every song in it, including subfolders, appears in a sortable, searchable list (Title, Artist, Album, Folder, Time).
- **Every common format:** MP3, AAC/ALAC, FLAC, WAV/AIFF, Ogg Vorbis, Opus, APE (Monkey's Audio), WavPack, Musepack, TTA, DSD (DSF/DFF), tracker modules (MOD/XM/IT/S3M) and more, through [SFBAudioEngine](https://github.com/sbooth/SFBAudioEngine).
- **Gapless playback:** the next song is queued before the current one ends.
- **Keeps playing after you close the window**, with a menu-bar player (artwork, scrubber, shuffle, repeat and volume) plus Control Center, media keys and AirPods controls.
- **Picks up where you left off:** the queue, position, shuffle and repeat are restored next time.
- **Shuffle, repeat all / repeat one**, keyboard shortcuts (⌘P play/pause, ⌘← / ⌘→ previous / next, ⌘↑ / ⌘↓ volume) and Space to play/pause in the list.

## Install

Requires **macOS 26 (Tahoe)**.

**Download:** grab `LemonMusic.dmg` from [Releases](https://github.com/notpolyglot/lemonmusic/releases), open it, and drag **LemonMusic** onto **Applications**. The app isn't notarized (it's a free side project), so the first time you open it macOS will block it. Go to **System Settings → Privacy & Security** and click **Open Anyway**.

**Build it yourself** (Swift 6.2+; Command Line Tools are enough, no Xcode needed):

```bash
git clone https://github.com/notpolyglot/lemonmusic.git
cd lemonmusic
scripts/build-app.sh --install   # builds LemonMusic.app and copies it to ~/Applications
```

Or `scripts/build-app.sh --dmg` to make an installer disk image, or `--run` to build and launch. (`swift run` isn't enough: the engine is started by launchd, which needs the app bundle.)

## Docs

See [`docs/`](docs/README.md): [how it works](docs/architecture.md), [building](docs/building.md) and [releasing](docs/releasing.md).

## License

[MIT](LICENSE): free to use, change and share, including in your own projects.

Audio decoding uses [SFBAudioEngine](https://github.com/sbooth/SFBAudioEngine) (MIT) and the codec libraries it bundles, each under its own license (for example FLAC, Ogg, Vorbis and Opus are BSD-style; LAME, mpg123 and TagLib are LGPL). They ship as separate frameworks inside the app.

---

## 🍋 Lemon Mac App Collection

LemonMusic is part of a little collection of minimal, slightly goofy macOS apps.

| App | What it is |
|---|---|
| [🍋 LemonFile](https://github.com/notpolyglot/lemonfile) | A minimal file explorer for macOS |
| [🍋 LemonSmartNotes](https://github.com/notpolyglot/lemonsmartnotes) | Menu-bar notes with next-morning reminders |
| [🍋 LemonShift](https://github.com/notpolyglot/lemonshift) | Blue light filter |
| **🍋 LemonMusic** | Light, fast music player for a folder of music |
