import AppKit
import LemonMusicShared

/// The menu bar icon. It only exists while the engine runs, which is only while
/// music is loaded or the app is open.
///
/// The menu's top item is a Control Center–style Now Playing panel (plain
/// AppKit, so the engine never loads SwiftUI). Its buttons don't close the menu.
final class StatusMenu: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private unowned let engine: Engine
    private var state = PlayerState()
    private let panel: NowPlayingPanel
    private var tick: Timer?

    init(engine: Engine) {
        self.engine = engine
        panel = NowPlayingPanel(engine: engine)
        super.init()
        item.button?.toolTip = "LemonMusic"

        let menu = NSMenu()
        menu.delegate = self
        let panelItem = NSMenuItem()
        panelItem.view = panel
        menu.addItem(panelItem)
        menu.addItem(.separator())
        add(menu, "Open LemonMusic", #selector(openApp), symbol: "macwindow")
        menu.addItem(.separator())
        add(menu, "Quit LemonMusic", #selector(quit), key: "q", symbol: "power")
        item.menu = menu
        setIcon(playing: false)
    }

    func update(_ s: PlayerState) {
        if s.isPlaying != state.isPlaying { setIcon(playing: s.isPlaying) }
        state = s
        if tick != nil { panel.show(s) } // only redraw while the menu is open
    }

    private func setIcon(playing: Bool) {
        let img = NSImage(systemSymbolName: playing ? "music.note" : "music.note.list",
                          accessibilityDescription: "LemonMusic")
        img?.isTemplate = true
        item.button?.image = img
    }

    // MARK: NSMenuDelegate: the progress bar ticks only while the menu is open.

    func menuWillOpen(_ menu: NSMenu) {
        panel.show(state)
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.panel.showPosition(self.state)
        }
        RunLoop.main.add(t, forMode: .common) // keeps firing while the menu tracks
        tick = t
    }

    func menuDidClose(_ menu: NSMenu) {
        tick?.invalidate()
        tick = nil
    }

    @discardableResult
    private func add(_ menu: NSMenu, _ title: String, _ action: Selector, key: String = "", symbol: String? = nil) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.target = self
        if let symbol { i.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
        menu.addItem(i)
        return i
    }

    @objc private func quit() { engine.quit(alsoApp: true) }

    /// LemonMusic.app/Contents/Helpers/LemonMusicPlayer.app → LemonMusic.app
    @objc private func openApp() {
        item.menu?.cancelTracking()
        let appURL = Bundle.main.bundleURL
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        if appURL.pathExtension == "app" {
            NSWorkspace.shared.openApplication(at: appURL, configuration: .init())
        } else if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: LemonMusicIDs.app) {
            NSWorkspace.shared.openApplication(at: url, configuration: .init())
        }
    }
}

// MARK: - Now Playing panel

/// Artwork + title, a scrubber with times, transport buttons and volume.
private final class NowPlayingPanel: NSView {
    private unowned let engine: Engine
    private var shownArtworkPath: String?
    private var scrubbing = false

    private let artwork = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "Not Playing")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let scrubber = NSSlider(value: 0, minValue: 0, maxValue: 1, target: nil, action: nil)
    private let elapsed = NSTextField(labelWithString: "0:00")
    private let remaining = NSTextField(labelWithString: "-0:00")
    private let shuffleButton = NSButton()
    private let previousButton = NSButton()
    private let playButton = NSButton()
    private let nextButton = NSButton()
    private let repeatButton = NSButton()
    private let volume = NSSlider(value: 1, minValue: 0, maxValue: 1, target: nil, action: nil)

    static let width: CGFloat = 300

    init(engine: Engine) {
        self.engine = engine
        super.init(frame: NSRect(x: 0, y: 0, width: Self.width, height: 10))
        build()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func build() {
        // Artwork
        artwork.imageScaling = .scaleProportionallyUpOrDown
        artwork.wantsLayer = true
        artwork.layer?.cornerRadius = 8
        artwork.layer?.masksToBounds = true
        artwork.layer?.backgroundColor = NSColor.quaternaryLabelColor.cgColor
        artwork.contentTintColor = .secondaryLabelColor
        artwork.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            artwork.widthAnchor.constraint(equalToConstant: 56),
            artwork.heightAnchor.constraint(equalToConstant: 56),
        ])

        // Title + artist
        titleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        subtitleLabel.font = .systemFont(ofSize: 12)
        subtitleLabel.textColor = .secondaryLabelColor
        for l in [titleLabel, subtitleLabel] {
            l.lineBreakMode = .byTruncatingTail
            l.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }
        let text = NSStackView(views: [titleLabel, subtitleLabel])
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = 2

        let header = NSStackView(views: [artwork, text])
        header.spacing = 12
        header.alignment = .centerY

        // Scrubber + times
        scrubber.controlSize = .small
        scrubber.target = self
        scrubber.action = #selector(scrubbed(_:))
        scrubber.isContinuous = true
        for l in [elapsed, remaining] {
            l.font = .monospacedDigitSystemFont(ofSize: 10, weight: .regular)
            l.textColor = .secondaryLabelColor
        }
        let times = NSStackView(views: [elapsed, NSView(), remaining])
        times.distribution = .fill
        let progress = NSStackView(views: [scrubber, times])
        progress.orientation = .vertical
        progress.spacing = 0
        progress.alignment = .width

        // Transport
        style(shuffleButton, "shuffle", 13, #selector(shuffle), "Shuffle")
        style(previousButton, "backward.fill", 17, #selector(previous), "Previous")
        style(playButton, "play.fill", 26, #selector(playPause), "Play")
        style(nextButton, "forward.fill", 17, #selector(next), "Next")
        style(repeatButton, "repeat", 13, #selector(cycleRepeat), "Repeat")
        let transport = NSStackView(views: [shuffleButton, previousButton, playButton, nextButton, repeatButton])
        transport.spacing = 22
        transport.alignment = .centerY
        let transportRow = NSStackView(views: [NSView(), transport, NSView()])
        transportRow.distribution = .equalCentering

        // Volume
        volume.controlSize = .small
        volume.target = self
        volume.action = #selector(volumeChanged(_:))
        let quiet = NSImageView(image: NSImage(systemSymbolName: "speaker.fill", accessibilityDescription: nil)!)
        let loud = NSImageView(image: NSImage(systemSymbolName: "speaker.wave.3.fill", accessibilityDescription: nil)!)
        for v in [quiet, loud] { v.contentTintColor = .secondaryLabelColor }
        let volumeRow = NSStackView(views: [quiet, volume, loud])
        volumeRow.spacing = 8

        let stack = NSStackView(views: [header, progress, transportRow, volumeRow])
        stack.orientation = .vertical
        stack.alignment = .width
        stack.spacing = 10
        stack.setCustomSpacing(4, after: progress)
        stack.edgeInsets = NSEdgeInsets(top: 10, left: 14, bottom: 8, right: 14)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            widthAnchor.constraint(equalToConstant: Self.width),
        ])
        frame.size = fittingSize
    }

    private func style(_ b: NSButton, _ symbol: String, _ size: CGFloat, _ action: Selector, _ tip: String) {
        b.isBordered = false
        b.bezelStyle = .regularSquare
        b.imagePosition = .imageOnly
        b.toolTip = tip
        b.target = self
        b.action = action
        setSymbol(b, symbol, size)
    }

    private func setSymbol(_ b: NSButton, _ symbol: String, _ size: CGFloat) {
        let cfg = NSImage.SymbolConfiguration(pointSize: size, weight: .regular)
        b.image = NSImage(systemSymbolName: symbol, accessibilityDescription: b.toolTip)?
            .withSymbolConfiguration(cfg)
    }

    // MARK: Updates

    func show(_ s: PlayerState) {
        titleLabel.stringValue = s.title ?? "Not Playing"
        let sub = [s.artist, s.album].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " — ")
        subtitleLabel.stringValue = sub
        subtitleLabel.isHidden = sub.isEmpty

        if shownArtworkPath != s.path || artwork.image == nil {
            shownArtworkPath = s.path
            if let data = s.artwork, let img = NSImage(data: data) {
                artwork.image = img
                artwork.imageScaling = .scaleProportionallyUpOrDown
            } else {
                artwork.image = NSImage(systemSymbolName: "music.note", accessibilityDescription: nil)?
                    .withSymbolConfiguration(.init(pointSize: 22, weight: .regular))
                artwork.imageScaling = .scaleNone
            }
        }

        let hasTrack = s.path != nil
        setSymbol(playButton, s.isPlaying ? "pause.fill" : "play.fill", 26)
        playButton.toolTip = s.isPlaying ? "Pause" : "Play"
        shuffleButton.contentTintColor = s.shuffle ? .controlAccentColor : .secondaryLabelColor
        setSymbol(repeatButton, s.repeatMode == .one ? "repeat.1" : "repeat", 13)
        repeatButton.contentTintColor = s.repeatMode == .off ? .secondaryLabelColor : .controlAccentColor
        for b in [shuffleButton, previousButton, playButton, nextButton, repeatButton, scrubber] as [NSControl] {
            b.isEnabled = hasTrack
        }
        volume.doubleValue = s.volume
        showPosition(s)
    }

    func showPosition(_ s: PlayerState) {
        guard !scrubbing else { return }
        let duration = max(s.duration, 0.1)
        let pos = min(s.position(at: Date()), duration)
        scrubber.maxValue = duration
        scrubber.doubleValue = pos
        elapsed.stringValue = Self.time(pos)
        remaining.stringValue = "-" + Self.time(max(0, s.duration - pos))
    }

    static func time(_ t: Double) -> String {
        guard t.isFinite, t > 0 else { return "0:00" }
        let s = Int(t)
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
                         : String(format: "%d:%02d", s / 60, s % 60)
    }

    // MARK: Actions

    @objc private func scrubbed(_ sender: NSSlider) {
        let ended = NSApp.currentEvent?.type == .leftMouseUp
        scrubbing = !ended
        elapsed.stringValue = Self.time(sender.doubleValue)
        if ended { engine.seek(to: sender.doubleValue) }
    }

    @objc private func volumeChanged(_ sender: NSSlider) { engine.setVolume(sender.doubleValue) }
    @objc private func playPause() { engine.togglePlayPause() }
    @objc private func next() { engine.next() }
    @objc private func previous() { engine.previous() }
    @objc private func shuffle() { engine.setShuffle(!engine.state.shuffle) }
    @objc private func cycleRepeat() {
        let next: RepeatMode = switch engine.state.repeatMode {
        case .off: .all
        case .all: .one
        case .one: .off
        }
        engine.setRepeatMode(next)
    }
}
