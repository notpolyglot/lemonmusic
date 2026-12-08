import LemonMusicShared
import SwiftUI

struct TrackListView: View {
    @Environment(PlayerModel.self) private var player
    let search: String
    @State private var selection = Set<Track.ID>()
    @State private var sortOrder: [KeyPathComparator<Track>] = []

    /// What's on screen, in on-screen order. Playing a song queues this list.
    private var rows: [Track] {
        var t = player.library.tracks
        let q = search.trimmingCharacters(in: .whitespaces)
        if !q.isEmpty {
            t = t.filter {
                $0.title.localizedCaseInsensitiveContains(q)
                    || $0.artist.localizedCaseInsensitiveContains(q)
                    || $0.album.localizedCaseInsensitiveContains(q)
                    || $0.folder.localizedCaseInsensitiveContains(q)
            }
        }
        if !sortOrder.isEmpty { t.sort(using: sortOrder) }
        return t
    }

    var body: some View {
        let rows = rows
        Table(rows, selection: $selection, sortOrder: $sortOrder) {
            TableColumn("Title", value: \.title) { track in
                HStack(spacing: 6) {
                    if track.id == player.state.path {
                        Image(systemName: player.state.isPlaying ? "speaker.wave.2.fill" : "speaker.fill")
                            .foregroundStyle(.tint)
                            .frame(width: 16)
                    }
                    Text(track.title)
                        .fontWeight(track.id == player.state.path ? .semibold : .regular)
                }
            }
            .width(min: 160, ideal: 280)
            TableColumn("Artist", value: \.artist)
                .width(min: 80, ideal: 160)
            TableColumn("Album", value: \.album)
                .width(min: 80, ideal: 160)
            TableColumn("Folder", value: \.folder)
                .width(min: 60, ideal: 120)
            TableColumn("Time", value: \.duration) { track in
                Text(formatTime(track.duration))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .width(min: 44, ideal: 56, max: 70)
        }
        .tableStyle(.inset(alternatesRowBackgrounds: true))
        .contextMenu(forSelectionType: Track.ID.self) { ids in
            if let id = ids.first {
                Button("Play", systemImage: "play.fill") { play(id, in: rows) }
                Button("Show in Finder", systemImage: "finder") {
                    NSWorkspace.shared.activateFileViewerSelecting(ids.map { URL(fileURLWithPath: $0) })
                }
            }
        } primaryAction: { ids in
            if let id = ids.first { play(id, in: rows) }
        }
        .onKeyPress(.space) {
            player.togglePlayPause()
            return .handled
        }
        .onKeyPress(.return) {
            guard let id = selection.first else { return .ignored }
            play(id, in: rows)
            return .handled
        }
        .overlay {
            if player.library.tracks.isEmpty {
                if player.library.isScanning {
                    ProgressView("Scanning…")
                } else {
                    ContentUnavailableView("No Music Here", systemImage: "music.note",
                                           description: Text("This folder has no audio files."))
                }
            } else if rows.isEmpty {
                ContentUnavailableView.search(text: search)
            }
        }
    }

    private func play(_ id: Track.ID, in rows: [Track]) {
        guard let i = rows.firstIndex(where: { $0.id == id }) else { return }
        player.play(rows, startAt: i)
    }
}

func formatTime(_ t: Double) -> String {
    guard t.isFinite, t > 0 else { return "0:00" }
    let s = Int(t.rounded(.down))
    return s >= 3600
        ? String(format: "%d:%02d:%02d", s / 3600, (s / 60) % 60, s % 60)
        : String(format: "%d:%02d", s / 60, s % 60)
}
