// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Every screen measured, not looked at: nothing outside its margins,
// no text cut short.

import AppKit
import Testing
@testable import MakiniriHost
@testable import Tiling

/// What is wrong with a laid-out view tree, as lines to read.
@MainActor
enum LayoutAudit {
    static func faults(in root: NSView, margin: CGFloat) -> [String] {
        root.layoutSubtreeIfNeeded()
        let inside = root.bounds.insetBy(dx: margin - 0.5, dy: margin - 0.5)
        var faults: [String] = []
        var next = root.subviews
        while let view = next.popLast() {
            guard !view.isHidden, view.frame.width > 0 else { continue }
            let whole = view is NSControl || view is NSScrollView
            if !whole { next += view.subviews }
            guard view.subviews.isEmpty || whole else { continue }
            // Where it draws: a text field's frame has 2 points of padding.
            let frame = view.convert(view.alignmentRect(forFrame: view.bounds), to: root)
            let name = (view as? NSTextField)?.stringValue ?? String(describing: type(of: view))
            if !inside.contains(frame) { faults.append("\(name) at \(frame) is outside \(inside)") }
            if let text = view as? NSTextField, text.cell?.wraps == false,
               text.intrinsicContentSize.width > text.frame.width + 0.5 {
                faults.append("\(name) is cut: \(text.frame.width) < \(text.intrinsicContentSize.width)")
            }
        }
        return faults
    }
}

@MainActor struct HarmonyTests {
    /// The scale is the golden ratio's: each space about φ times the
    /// last, the title φ times the body, a split 38 to 62.
    @Test func theScaleIsGolden() {
        let phi = Golden.ratio
        #expect(abs(phi * phi - phi - 1) < 1e-12, "φ² = φ + 1")
        for (small, large) in zip(Golden.spaces, Golden.spaces.dropFirst()) where small >= 5 {
            #expect(abs(large / small - phi) < 0.05, "\(small) to \(large)")
        }
        #expect(abs(Golden.title / Golden.body - phi) < 0.01 && abs(Golden.display / Golden.title - phi) < 0.02)
        for whole in stride(from: CGFloat(100), through: 1000, by: 7) {
            let (minor, major) = Golden.split(whole)
            #expect(minor + major == whole && abs(major / minor - phi) < 1.5 / minor + 0.01)
        }
        for (minor, major) in [(CGFloat(153), CGFloat(180)), (40, 300), (200, 10)] {
            let whole = Golden.whole(fitting: minor, major)
            #expect(Golden.split(whole).minor >= minor && Golden.split(whole).major >= major)
            #expect(Golden.split(whole - 1).minor < minor || Golden.split(whole - 1).major < major, "the smallest")
        }
    }

    @Test func keysAreDrawnAsKeys() throws {
        #expect(KeyCaps.split("⌃⌥⌘← →") == ["⌃", "⌥", "⌘", "←", "→"])
        #expect(KeyCaps.split("⌥⌘ + swipe") == ["⌥", "⌘", "swipe"])
        #expect(KeyCaps.split("⌥⌘1…9") == ["⌥", "⌘", "1…9"] && KeyCaps.split("") == [])
        #expect(KeyCaps.width("R") == KeyCaps.height, "a letter's cap is square")
        #expect(KeyCaps.width("swipe") > KeyCaps.width("⌘") && KeyCaps.width("⌘") >= KeyCaps.height)
        let caps = ["⌥", "⌘", "R"]
        let image = KeyCaps.image(caps)
        #expect(image.size.width == caps.map(KeyCaps.width).reduce(0, +) + 2 * Golden.hairline)
        #expect(image.size.height == KeyCaps.height && image.accessibilityDescription == "⌥ ⌘ R")
        // Drawn, the caps are filled where they stand and clear between.
        let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(image.size.width),
                                                   pixelsHigh: Int(image.size.height), bitsPerSample: 8,
                                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        image.draw(in: NSRect(origin: .zero, size: image.size))
        NSGraphicsContext.restoreGraphicsState()
        let gap = Int(KeyCaps.width("⌥") + 1)
        #expect(bitmap.colorAt(x: 3, y: 10)?.alphaComponent ?? 0 > 0, "inside the first cap")
        #expect(bitmap.colorAt(x: gap, y: 10)?.alphaComponent == 0, "between caps")
    }

    /// The owner (2026-12-20): the guide had no margins; its list ran
    /// from the panel's left edge.
    @Test func theKeyGuideKeepsItsMargins() throws {
        let overlay = KeyOverlay()
        overlay.toggle()
        for expanded in [false, true] {
            #expect(overlay.expanded == expanded)
            let root = try #require(overlay.panel.contentView)
            #expect(LayoutAudit.faults(in: root, margin: Golden.margin) == [])
            overlay.toggle()
        }
        #expect(!overlay.isShown)
    }

    /// Every Settings page, every group of shortcuts, and the welcome.
    @Test func everyScreenKeepsItsMargins() throws {
        let host = HostDelegate(trust: { true }, defaults: try WindowTests.welcomed(), config: Scratch.config())
        host.showSettings()
        let tabs = try #require(host.settingsWindow?.contentViewController as? NSTabViewController)
        for item in tabs.tabViewItems {
            let page = try #require(item.viewController?.view)
            page.setFrameSize(page.fittingSize)
            #expect(LayoutAudit.faults(in: page, margin: Golden.margin) == [], "\(item.label)")
            #expect(page.frame.width == SettingsWindow.width + 2 * Golden.margin, "\(item.label): every page as wide")
        }
        #expect(SettingsWindow.names == 144 && SettingsWindow.column == 445, "610 split twice at φ, less a gap")
        for index in 0..<host.shortcuts.groups.segmentCount {
            host.shortcuts.groups.selectedSegment = index
            host.shortcuts.showGroup()
            let list = host.shortcuts.list
            list.setFrameSize(NSSize(width: SettingsWindow.width, height: list.fittingSize.height))
            #expect(LayoutAudit.faults(in: list, margin: Golden.row) == [], "group \(index)")
        }
        host.settingsWindow?.close()
        let welcome = WelcomeWindow.make(target: host, start: #selector(HostDelegate.closeWelcome),
                                         later: #selector(HostDelegate.closeWelcome), preview: nil)
        let root = try #require(welcome.contentView)
        #expect(LayoutAudit.faults(in: root, margin: Golden.margin) == [])
        welcome.close()
    }
}

@MainActor struct NoteTests {
    /// An empty note takes no room; it shows again once it says something.
    @Test func anEmptyNoteHides() {
        let note = SettingsWindow.note()
        #expect(note.isHidden)
        note.stringValue = "Checked."
        #expect(!note.isHidden && SettingsWindow.note("Said.").isHidden == false)
        note.stringValue = ""
        #expect(note.isHidden)
    }
}
