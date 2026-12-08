# Building & running

## Requirements

- macOS 26 (Tahoe)
- Swift 6.2+ (Command Line Tools are enough; Xcode is not needed)

SwiftPM downloads SFBAudioEngine and its codec frameworks on the first build.

## Commands

```bash
scripts/build-app.sh              # release build → build/LemonMusic.app
scripts/build-app.sh --run        # …and launch it
scripts/build-app.sh --install    # …and copy to ~/Applications
scripts/build-app.sh --dmg        # …and package build/LemonMusic.dmg (drag-to-Applications installer)
BUILD_DIR=/tmp/x scripts/build-app.sh   # build somewhere else (e.g. while a copy in build/ is running)
```

`swift run` isn't enough: the engine is started by launchd, which needs the app bundle. The window shows "Run the App Bundle" in that case.

## Bundle layout

```
LemonMusic.app/Contents/MacOS/LemonMusic                          window app
LemonMusic.app/Contents/Helpers/LemonMusicPlayer.app               background engine
    └─ Contents/Frameworks/*.framework                             codec frameworks (FLAC, Ogg, Opus, …)
LemonMusic.app/Contents/Library/LaunchAgents/app.lemon.LemonMusic.Player.plist
```

## What `build-app.sh` does

1. `swift build -c release` with `-ffile-prefix-map=$HOME=~` for C and C++. The codecs embed their source file paths for asserts (for example Speex did: `…/lemonmusic/.build/checkouts/CSpeex/…`). This keeps your username out of the binaries. The linker then prints `ModuleCache/….pcm: No such file or directory` warnings about debug info. They're harmless, because the shipped binaries are stripped.
2. Assembles both bundles, copies the codec frameworks into the engine, and adds an rpath.
3. Draws the icon on the first run (`scripts/make-icon.swift`, cached as `build/AppIcon.icns`).
4. Strips the binaries, removes extended attributes, and ad-hoc signs inside-out (frameworks, engine, app), with no signing identity or team ID.
5. With `--dmg`, builds a compressed disk image with an `Applications` shortcut, staged without resource forks, extended attributes or quarantine flags.

**Audit:** a verified build had **no occurrences of the builder's home path** in any binary. The prebuilt codec frameworks (Opus, mpg123) contain `/Users/sbooth/…` paths from their upstream author's build machine. Those are public, belong to upstream, and can't be changed without rebuilding the codecs, so the CI check looks for *its own* home folder instead of every `/Users/` path. The only attribute that can't be removed is `com.apple.provenance` (3 opaque bytes that macOS stamps on files).

## Automatic builds

`.github/workflows/build.yml` builds every push to `main` on GitHub's `macos-26` runner. It fails if any binary contains the runner's home path, and it publishes a release when the version is new. See [releasing.md](releasing.md).

The app is ad-hoc signed, not notarized, so people who download it allow it once in System Settings → Privacy & Security → Open Anyway.
