#!/usr/bin/env bash
# Builds LemonMusic.app into ./build (release, ad-hoc signed).
#   scripts/build-app.sh [--install] [--run] [--dmg]
#   BUILD_DIR=/some/dir scripts/build-app.sh   # build somewhere else
# Layout:
#   LemonMusic.app/Contents/MacOS/LemonMusic                        window app
#   LemonMusic.app/Contents/Helpers/LemonMusicPlayer.app            background engine (+ codec frameworks)
#   LemonMusic.app/Contents/Library/LaunchAgents/app.lemon.LemonMusic.Player.plist
set -euo pipefail
cd "$(dirname "$0")/.."

OUT="${BUILD_DIR:-build}"
APP=$OUT/LemonMusic.app
HELPER=$APP/Contents/Helpers/LemonMusicPlayer.app
# The C/C++ codecs embed source file paths (for their asserts). Map the home
# folder away so builds don't contain your username. (Swift code doesn't
# embed paths in release builds.) The linker then prints "ModuleCache/….pcm:
# No such file or directory" warnings about debug info: harmless, since the
# shipped binaries are stripped.
PREFIX_MAP=(-Xcc -ffile-prefix-map="$HOME=~" -Xcxx -ffile-prefix-map="$HOME=~")
swift build -c release "${PREFIX_MAP[@]}"
BIN="$(swift build -c release "${PREFIX_MAP[@]}" --show-bin-path)"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Library/LaunchAgents" \
         "$HELPER/Contents/MacOS" "$HELPER/Contents/Frameworks" "$HELPER/Contents/Resources"
cp "$BIN/LemonMusic" "$APP/Contents/MacOS/"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/app.lemon.LemonMusic.Player.plist "$APP/Contents/Library/LaunchAgents/"
cp "$BIN/LemonMusicPlayer" "$HELPER/Contents/MacOS/"
cp Resources/Player/Info.plist "$HELPER/Contents/Info.plist"
# App icon (generated once, then cached next to the build)
if [ ! -f "$OUT/AppIcon.icns" ]; then
  ICONSET="$(swift scripts/make-icon.swift "$OUT")"
  iconutil -c icns "$ICONSET" -o "$OUT/AppIcon.icns"
fi
cp "$OUT/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
cp "$OUT/AppIcon.icns" "$HELPER/Contents/Resources/AppIcon.icns"
# SFBAudioEngine's codecs (FLAC, Ogg, Opus, …) are dynamic frameworks.
for fw in "$BIN"/*.framework; do ditto "$fw" "$HELPER/Contents/Frameworks/$(basename "$fw")"; done
install_name_tool -add_rpath @executable_path/../Frameworks "$HELPER/Contents/MacOS/LemonMusicPlayer" 2>/dev/null || true

strip -x "$APP/Contents/MacOS/LemonMusic" "$HELPER/Contents/MacOS/LemonMusicPlayer"
xattr -cr "$APP"
# Sign inside-out, ad hoc (no identity, no team ID).
for fw in "$HELPER"/Contents/Frameworks/*.framework; do codesign --force --sign - "$fw" >/dev/null; done
codesign --force --sign - "$HELPER" >/dev/null
codesign --force --sign - "$APP" >/dev/null
echo "Built $APP"

for arg in "$@"; do
  case "$arg" in
    --install) mkdir -p ~/Applications; rm -rf ~/Applications/LemonMusic.app
               cp -R "$APP" ~/Applications/; echo "Installed to ~/Applications/LemonMusic.app" ;;
    --run) open "$APP" ;;
    --dmg)
      # Installer disk image: the app + an Applications shortcut, staged
      # without resource forks/xattrs/quarantine.
      STAGE="$OUT/dmg"
      rm -rf "$STAGE" "$OUT/LemonMusic.dmg"
      mkdir -p "$STAGE"
      ditto --norsrc --noextattr --noqtn "$APP" "$STAGE/LemonMusic.app"
      ln -s /Applications "$STAGE/Applications"
      xattr -cr "$STAGE" 2>/dev/null || true
      hdiutil create -quiet -volname "LemonMusic" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$OUT/LemonMusic.dmg"
      rm -rf "$STAGE"
      echo "Packaged $OUT/LemonMusic.dmg" ;;
  esac
done
