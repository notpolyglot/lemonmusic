import Foundation
import LemonMusicShared
import ServiceManagement

/// Installs the engine as a per-user launchd agent:
/// ~/Library/LaunchAgents/app.lemon.LemonMusic.Player.plist
///
/// The agent only declares a Mach service, so launchd starts the engine on
/// demand when the app (or widget) connects, never at login. A plain user agent
/// is used instead of `SMAppService.agent` because SMAppService pins the
/// engine's code signature at registration; with ad-hoc signing that changes
/// on every update, and launchd then refuses to start it.
enum AgentInstaller {
    static let label = LemonMusicIDs.player

    static var plistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }

    static var enginePath: String {
        Bundle.main.bundleURL
            .appendingPathComponent("Contents/Helpers/LemonMusicPlayer.app/Contents/MacOS/LemonMusicPlayer").path
    }

    /// Makes sure the agent is installed, points at this copy of the app, and is loaded.
    static func ensureInstalled() async throws {
        await removeLegacyRegistration()

        let desired: [String: Any] = [
            "Label": label,
            "Program": enginePath,
            "MachServices": [LemonMusicIDs.machService: true],
            "AssociatedBundleIdentifiers": [LemonMusicIDs.app],
            "ProcessType": "Interactive",
            "LimitLoadToSessionType": "Aqua",
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: desired, format: .xml, options: 0)
        let changed = (try? Data(contentsOf: plistURL)) != data

        if changed {
            try FileManager.default.createDirectory(at: plistURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try data.write(to: plistURL, options: .atomic)
            launchctl("bootout", "gui/\(getuid())/\(label)")
        }
        if changed || !isLoaded() {
            let status = launchctl("bootstrap", "gui/\(getuid())", plistURL.path)
            if status != 0, !isLoaded() {
                throw NSError(domain: "LemonMusic", code: Int(status), userInfo: [
                    NSLocalizedDescriptionKey: "launchctl bootstrap failed (\(status)).",
                ])
            }
        }
    }

    private static func isLoaded() -> Bool {
        launchctl("print", "gui/\(getuid())/\(label)") == 0
    }

    /// Early builds registered the engine with SMAppService, which claims the
    /// same label. Drop it once.
    private static func removeLegacyRegistration() async {
        let legacy = SMAppService.agent(plistName: LemonMusicIDs.agentPlist)
        if legacy.status == .enabled || legacy.status == .requiresApproval {
            try? await legacy.unregister()
        }
    }

    @discardableResult
    private static func launchctl(_ args: String...) -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return -1 }
        p.waitUntilExit()
        return p.terminationStatus
    }
}
