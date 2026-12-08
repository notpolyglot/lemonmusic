// swift-tools-version:6.2
import PackageDescription

let package = Package(
    name: "LemonMusic",
    platforms: [.macOS(.v26)],
    dependencies: [
        // Decoding for every common format (FLAC, Ogg, Opus, APE, WavPack, DSD, MOD…).
        // Only the background engine links it; the window app stays light.
        .package(url: "https://github.com/sbooth/SFBAudioEngine.git", from: "0.15.0")
    ],
    targets: [
        // XPC protocol + Codable models shared by the app and the engine.
        .target(name: "LemonMusicShared", path: "Sources/LemonMusicShared"),
        // Background engine: playback, queue, library scan, Now Playing, menu bar icon.
        .executableTarget(
            name: "LemonMusicPlayer",
            dependencies: [
                "LemonMusicShared",
                .product(name: "SFBAudioEngine", package: "SFBAudioEngine"),
            ],
            path: "Sources/LemonMusicPlayer"
        ),
        // The window app: a remote control for the engine. Quits when its window closes.
        .executableTarget(
            name: "LemonMusic",
            dependencies: ["LemonMusicShared"],
            path: "Sources/LemonMusic"
        ),
    ],
    // Swift 5 language mode: avoids strict-concurrency noise around AppKit/XPC types.
    swiftLanguageModes: [.v5]
)
