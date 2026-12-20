// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The welcome's example strip (plan P1.10, Preview): five mock windows
// laid out by the real model on a display of their own, moved with
// Previous and Next or the arrow keys. It draws Makiniri's own view and
// touches no other app's window, so it needs no permission and asks for
// none.

import AppKit

/// The model's strip of mock windows: what the preview draws.
@MainActor
public final class MockStrip {
    /// The mock windows' apps, left to right as they open.
    static let apps = ["Notes", "Browser", "Terminal", "Mail", "Editor"]
    /// The mock display, in points: a 14-inch laptop's.
    static let display = CGRect(x: 0, y: 0, width: 1440, height: 900)
    private let engine: StripEngine
    /// The strip as last laid out; columns far off screen are parked, so
    /// not every window has a frame.
    private(set) var layout = TileLayout()
    /// Each framed window's app, in `layout.windows` order.
    private(set) var names: [String] = []

    private let apps: [String]

    /// Nil when the model cannot run or refuses the setup.
    public convenience init?(strip: URL) {
        self.init(strip: strip, apps: Self.apps)
    }

    /// `apps` names the mock windows; tests pass more, to park some.
    init?(strip: URL, apps: [String]) {
        guard let engine = StripEngine(executable: strip) else { return nil }
        self.engine = engine
        self.apps = apps
        let screen = Self.display
        let setup = ["viewport \(screen.minX) \(screen.minY) \(screen.width) \(screen.height) 12"]
            + apps.indices.map { "open \($0)" }
        for command in setup {
            guard case .success = engine.send(command) else { return nil }
        }
        perform(.focusFirst)
        perform(.focusRight)
    }

    /// One action on the mock strip; a refusal leaves it as it was.
    func perform(_ action: StripAction) {
        guard let command = action.command, case .success(let state) = engine.send(command) else { return }
        layout = TileLayout(windows: state.frames.map(\.rect),
                            focus: state.frames.firstIndex { $0.id == state.focus },
                            focusedApp: state.focus.map { apps[$0] }, column: state.column)
        names = state.frames.map { apps[$0.id] }
    }
}

/// The mock strip drawn small: each window a rounded rectangle with its
/// app's name, the focused one in the accent colour. Left and Right move
/// the focus; with Shift they move the column.
final class MockStripView: NSView {
    var layout = TileLayout()
    var names: [String] = []
    var act: ((StripAction) -> Void)?

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override func accessibilityValue() -> Any? { layout.position }

    override func keyDown(with event: NSEvent) {
        let shift = event.modifierFlags.contains(.shift)
        switch event.keyCode {
        case 123: act?(shift ? .moveLeft : .focusLeft)
        case 124: act?(shift ? .moveRight : .focusRight)
        default: super.keyDown(with: event)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let scale = bounds.width / MockStrip.display.width
        NSColor.windowBackgroundColor.blended(withFraction: 0.08, of: .labelColor)?.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8).fill()
        let label: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 11, weight: .medium),
                                                    .foregroundColor: NSColor.labelColor]
        for (index, frame) in layout.windows.enumerated() {
            let rect = CGRect(x: frame.minX * scale, y: frame.minY * scale,
                              width: frame.width * scale, height: frame.height * scale)
            (index == layout.focus ? NSColor.controlAccentColor : NSColor.controlBackgroundColor).setFill()
            NSBezierPath(roundedRect: rect, xRadius: 5, yRadius: 5).fill()
            if index == layout.focus {
                // The ring the strip draws round the focus: its shape says
                // which window it is, not only its colour.
                let ring = NSBezierPath(roundedRect: rect.insetBy(dx: -2, dy: -2), xRadius: 6, yRadius: 6)
                ring.lineWidth = 1.5
                NSColor.labelColor.setStroke()
                ring.stroke()
            }
            let name = NSAttributedString(string: names[index], attributes: label)
            name.draw(at: CGPoint(x: rect.midX - name.size().width / 2, y: rect.midY - name.size().height / 2))
        }
    }
}

/// The preview as the welcome shows it: the strip, then Previous, where
/// the focus is ("Browser · 2 of 5"), and Next. The model runs while the
/// panel is held.
@MainActor
public final class MockStripPanel: NSObject {
    let mock: MockStrip
    let view = MockStripView(frame: NSRect(x: 0, y: 0, width: 400, height: 250))
    let place = NSTextField(labelWithString: "")
    private(set) var previous = NSButton()
    private(set) var next = NSButton()
    /// What the welcome adds.
    public let content: NSStackView

    /// Nil when the model cannot run: the welcome then goes without it.
    public init?(strip: URL) {
        guard let mock = MockStrip(strip: strip) else { return nil }
        self.mock = mock
        content = NSStackView(views: [view])
        super.init()
        previous = NSButton(title: "Previous", target: self, action: #selector(focusLeft))
        next = NSButton(title: "Next", target: self, action: #selector(focusRight))
        content.orientation = .vertical
        content.alignment = .centerX
        content.addArrangedSubview(NSStackView(views: [previous, place, next]))
        view.setAccessibilityElement(true)
        view.setAccessibilityRole(.group)
        view.setAccessibilityLabel("Example strip")
        view.widthAnchor.constraint(equalToConstant: view.frame.width).isActive = true
        view.heightAnchor.constraint(equalToConstant: view.frame.height).isActive = true
        view.act = { [weak self] action in self?.perform(action) }
        show()
    }

    @objc func focusLeft() { perform(.focusLeft) }
    @objc func focusRight() { perform(.focusRight) }

    private func perform(_ action: StripAction) {
        mock.perform(action)
        show()
    }

    private func show() {
        view.layout = mock.layout
        view.names = mock.names
        view.needsDisplay = true
        place.stringValue = mock.layout.position
    }
}
