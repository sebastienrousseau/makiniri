// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The welcome's example strip (plan P1.10, Preview): mock windows laid
// out by the real model, moved by buttons and arrow keys, with no
// prompt and no other app's window touched.

import AppKit
import Foundation
import Testing
@testable import Tiling

@MainActor struct MockStripTests {
    static var strip: URL { URL(fileURLWithPath: Binaries.strip) }

    @Test func theModelLaysOutMockWindowsAndKeepsTheFocusInView() throws {
        let mock = try #require(MockStrip(strip: Self.strip))
        #expect(mock.layout.position == "Browser · 2 of 5")
        for _ in 0..<4 { mock.perform(.focusRight) }
        #expect(mock.layout.position == "Editor · 5 of 5", "the last column stops it")
        let focused = try #require(mock.layout.focusedFrame)
        #expect(MockStrip.display.contains(focused), "the strip scrolls the focus into view")
        mock.perform(.focusFirst)
        mock.perform(.moveRight)
        #expect(mock.layout.position == "Notes · 2 of 5", "a moved column keeps the focus")
        #expect(mock.names.count == mock.layout.windows.count)
        mock.perform(.quit) // no model command: nothing changes
        #expect(mock.layout.position == "Notes · 2 of 5")
    }

    /// Columns far off screen are parked and framed by no line, so a
    /// window's place among the frames is not its id.
    @Test func parkedColumnsLeaveTheFocusOnItsOwnFrame() throws {
        let apps = ["A", "B", "C", "D", "E", "F", "G"]
        let mock = try #require(MockStrip(strip: Self.strip, apps: apps))
        mock.perform(.focusLast)
        let focus = try #require(mock.layout.focus)
        #expect(mock.layout.windows.count < apps.count, "some are parked")
        #expect(mock.names[focus] == "G" && mock.layout.position == "G · 7 of 7")
    }

    @Test func noModelMeansNoPreview() {
        #expect(MockStrip(strip: URL(fileURLWithPath: "/nonexistent/makiniri-strip")) == nil)
        #expect(MockStrip(strip: URL(fileURLWithPath: "/usr/bin/true")) == nil, "a model that says nothing")
        #expect(MockStripPanel(strip: URL(fileURLWithPath: "/usr/bin/true")) == nil, "the welcome goes without it")
    }

    @Test func thePanelSaysWhereTheFocusIsAndMovesItByButtonOrKey() throws {
        let panel = try #require(MockStripPanel(strip: Self.strip))
        #expect(panel.place.stringValue == "Browser · 2 of 5")
        #expect(panel.view.accessibilityValue() as? String == "Browser · 2 of 5")
        #expect(panel.view.accessibilityLabel() == "Example strip" && panel.view.acceptsFirstResponder)
        panel.next.performClick(nil)
        #expect(panel.place.stringValue == "Terminal · 3 of 5")
        panel.previous.performClick(nil)
        panel.previous.performClick(nil)
        #expect(panel.place.stringValue == "Notes · 1 of 5")
        panel.view.keyDown(with: try Self.key(124))
        #expect(panel.place.stringValue == "Browser · 2 of 5", "Right")
        panel.view.keyDown(with: try Self.key(123, shift: true))
        #expect(panel.place.stringValue == "Browser · 1 of 5", "Shift-Left moves the column")
        panel.view.keyDown(with: try Self.key(124, shift: true))
        panel.view.keyDown(with: try Self.key(123))
        #expect(panel.place.stringValue == "Notes · 1 of 5", "Shift-Right, then Left")
        panel.view.keyDown(with: try Self.key(0)) // A: not the preview's
        #expect(panel.place.stringValue == "Notes · 1 of 5")
    }

    /// The focused window is drawn in the accent colour, the others not,
    /// and ringed: in grey alone, the ring still tells it apart.
    @Test func theFocusedWindowIsDrawnApart() throws {
        let panel = try #require(MockStripPanel(strip: Self.strip))
        let view = panel.view
        view.frame = NSRect(x: 0, y: 0, width: 360, height: 225)
        let rep = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: rep)
        let ratio = CGFloat(rep.pixelsWide) / rep.size.width // pixels a point
        let scale = view.bounds.width / MockStrip.display.width * ratio // pixels a model unit
        let color = { (rect: CGRect) -> NSColor? in
            // Above the name, inside the window.
            rep.colorAt(x: Int(rect.midX * scale), y: Int((rect.minY + rect.height * 0.2) * scale))
        }
        let focused = try #require(panel.mock.layout.focusedFrame.flatMap(color))
        let others = panel.mock.layout.windows.filter { $0 != panel.mock.layout.focusedFrame }
            .filter { MockStrip.display.contains($0) }.compactMap(color)
        #expect(!others.isEmpty && others.allSatisfy { $0 != focused })
        let grey = { (rect: CGRect) -> CGFloat in
            // Two points left of the window, where the ring runs, half way down.
            rep.colorAt(x: Int(rect.minX * scale - 2 * ratio), y: Int(rect.midY * scale))?
                .usingColorSpace(.genericGray)?.whiteComponent ?? -1
        }
        let ringed = try #require(panel.mock.layout.focusedFrame.map(grey))
        let plain = panel.mock.layout.windows.filter { $0 != panel.mock.layout.focusedFrame }
            .filter { MockStrip.display.contains($0) }.map(grey)
        #expect(!plain.isEmpty && plain.allSatisfy { abs($0 - ringed) > 0.3 }, "\(ringed) against \(plain)")
    }

    static func key(_ code: UInt16, shift: Bool = false) throws -> NSEvent {
        try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: shift ? [.shift] : [],
                                      timestamp: 0, windowNumber: 0, context: nil, characters: "",
                                      charactersIgnoringModifiers: "", isARepeat: false, keyCode: code))
    }
}
