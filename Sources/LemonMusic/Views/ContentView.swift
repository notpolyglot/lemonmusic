import LemonMusicShared
import SwiftUI

struct ContentView: View {
    @Environment(PlayerModel.self) private var player
    @State private var search = ""

    var body: some View {
        Group {
            if let problem = player.problem {
                ProblemView(problem: problem)
            } else if player.library.folder == nil {
                ContentUnavailableView {
                    Label("Choose Your Music Folder", systemImage: "music.note.list")
                } description: {
                    Text("LemonMusic opens this folder every time you start it.")
                } actions: {
                    Button("Choose Folder…") { player.chooseFolder() }
                        .buttonStyle(.glassProminent)
                        .controlSize(.large)
                }
            } else {
                TrackListView(search: search)
                    .safeAreaInset(edge: .bottom, spacing: 0) { PlayerBar() }
                    .searchable(text: $search, placement: .toolbar, prompt: "Search")
            }
        }
        .navigationTitle(folderName)
        .navigationSubtitle(subtitle)
        .toolbar {
            if player.library.folder != nil {
                ToolbarItem(placement: .navigation) {
                    Menu {
                        Button("Change Folder…", systemImage: "folder") { player.chooseFolder() }
                        Button("Rescan", systemImage: "arrow.clockwise") { player.rescan() }
                        Divider()
                        Button("Show in Finder", systemImage: "finder") {
                            if let f = player.library.folder {
                                NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: f)
                            }
                        }
                    } label: {
                        Label("Folder", systemImage: "folder")
                    }
                }
            }
        }
    }

    private var folderName: String {
        guard let f = player.library.folder else { return "LemonMusic" }
        return URL(fileURLWithPath: f).lastPathComponent
    }

    private var subtitle: String {
        guard player.library.folder != nil else { return "" }
        let n = player.library.tracks.count
        let count = "\(n) song\(n == 1 ? "" : "s")"
        return player.library.isScanning ? "\(count) · Scanning…" : count
    }
}

private struct ProblemView: View {
    @Environment(PlayerModel.self) private var player
    let problem: PlayerModel.Problem

    var body: some View {
        switch problem {
        case .notBundled:
            ContentUnavailableView(
                "Run the App Bundle",
                systemImage: "shippingbox",
                description: Text("The player engine is started by launchd, which needs the built app.\nRun scripts/build-app.sh --run")
            )
        case .failed(let message):
            ContentUnavailableView {
                Label("Can't Start the Player", systemImage: "exclamationmark.triangle")
            } description: {
                Text(message)
            } actions: {
                Button("Try Again") { player.retry() }
            }
        }
    }
}

