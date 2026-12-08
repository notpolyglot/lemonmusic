import LemonMusicShared
import SwiftUI

/// Now playing + controls, docked at the bottom of the window.
struct PlayerBar: View {
    @Environment(PlayerModel.self) private var player

    var body: some View {
        let s = player.state
        HStack(spacing: 16) {
            // Now playing
            HStack(spacing: 10) {
                Artwork(image: player.artwork)
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.title ?? "Not Playing")
                        .font(.headline)
                        .lineLimit(1)
                    Text([s.artist, s.album].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " — "))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(minWidth: 160, maxWidth: 260, alignment: .leading)

            // Controls + progress
            VStack(spacing: 4) {
                HStack(spacing: 18) {
                    Button { player.toggleShuffle() } label: {
                        Image(systemName: "shuffle")
                            .foregroundStyle(s.shuffle ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    }
                    .help("Shuffle")
                    Button { player.previous() } label: { Image(systemName: "backward.fill") }
                        .help("Previous")
                    Button { player.togglePlayPause() } label: {
                        Image(systemName: s.isPlaying ? "pause.fill" : "play.fill")
                            .font(.title2)
                            .frame(width: 28)
                    }
                    .help(s.isPlaying ? "Pause" : "Play")
                    Button { player.next() } label: { Image(systemName: "forward.fill") }
                        .help("Next")
                    Button { player.cycleRepeat() } label: {
                        Image(systemName: s.repeatMode == .one ? "repeat.1" : "repeat")
                            .foregroundStyle(s.repeatMode == .off ? AnyShapeStyle(.secondary) : AnyShapeStyle(.tint))
                    }
                    .help("Repeat")
                }
                .buttonStyle(.plain)
                .font(.title3)
                .disabled(s.path == nil)

                ProgressRow(state: s)
            }
            .frame(maxWidth: .infinity)

            // Volume
            HStack(spacing: 6) {
                Image(systemName: "speaker.fill").foregroundStyle(.secondary)
                Slider(value: Binding(get: { player.state.volume }, set: { player.setVolume($0) }), in: 0...1)
                    .controlSize(.small)
                    .frame(width: 90)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .glassEffect(.regular, in: .rect(cornerRadius: 18))
        .padding(10)
    }
}

private struct Artwork: View {
    let image: NSImage?
    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: "music.note")
                    .font(.title2)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.quaternary)
            }
        }
        .frame(width: 46, height: 46)
        .clipShape(.rect(cornerRadius: 8))
    }
}

/// Time labels + scrubber. Redraws once a second, and only while playing.
private struct ProgressRow: View {
    @Environment(PlayerModel.self) private var player
    let state: PlayerState
    @State private var dragValue: Double?

    var body: some View {
        if state.isPlaying {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                row(position: state.position(at: ctx.date))
            }
        } else {
            row(position: state.position)
        }
    }

    private func row(position: Double) -> some View {
        let duration = max(state.duration, 0.1)
        let shown = dragValue ?? min(position, duration)
        return HStack(spacing: 8) {
            Text(formatTime(shown))
                .frame(width: 44, alignment: .trailing)
            Slider(value: Binding(get: { shown }, set: { dragValue = $0 }),
                   in: 0...duration) { editing in
                if !editing, let v = dragValue {
                    player.seek(to: v)
                    dragValue = nil
                }
            }
            .controlSize(.mini)
            .disabled(state.path == nil)
            Text(formatTime(state.duration))
                .frame(width: 44, alignment: .leading)
        }
        .font(.caption)
        .monospacedDigit()
        .foregroundStyle(.secondary)
    }
}
