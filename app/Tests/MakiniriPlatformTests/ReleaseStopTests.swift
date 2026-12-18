// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The release-stopping conditions of section 10, each tested on fixture
// windows: input to the wrong window, and content exposed by a window
// Makiniri hides. Where a keystroke goes is asked of the fixture apps
// themselves (`key`), never inferred from Makiniri's own model, and no
// event is posted.

import AppKit
import ApplicationServices
import FixtureKit
import Testing
@testable import Tiling

extension WindowTests {
    /// The fixture control: an app says it holds the keyboard, and where.
    @Test func aFixtureSaysWhetherItHoldsTheKeyboard() throws {
        #expect(FixtureCommand.parse("key") == .key && FixtureCommand.parse("key now") == nil)
        let pids = try [FixtureName.a, .b].map { try Fixtures.launchBundled($0) }
        defer { [FixtureName.a, .b].forEach(Fixtures.stop) }
        for (name, pid) in zip([FixtureName.a, .b], pids) {
            let window = try #require(AXWindows.windows(of: pid).first)
            AXWindows.raise(window, pid: pid)
            let frame = try #require(AXWindows.frame(of: window))
            try pump("\(name.rawValue) holds the keyboard", seconds: 5) {
                Fixtures.request("key", name) == Self.keyReply(frame)
            }
        }
        #expect(Fixtures.request("key", .a) == "inactive", "B took the keyboard from A")
    }

    /// After every action, exactly one app holds the keyboard, and its key
    /// window is the one Makiniri shows as focused.
    @Test func keystrokesGoToTheFocusedWindowAfterEveryAction() throws {
        let names = [FixtureName.a, .b, .c]
        let pids = try names.map { try Fixtures.launchBundled($0) }
        defer { names.forEach(Fixtures.stop) }
        #expect(Fixtures.request("window", .b) == "2") // two windows of one app
        try pump("B's second window", seconds: 5) { AXWindows.windows(of: pids[1]).count == 2 }
        let options = TileOptions(pids: pids, state: Scratch.state())
        let controller = TilingController(strip: URL(fileURLWithPath: Binaries.strip), options: options) { _ in }
        #expect(controller.start(trusted: true) == nil && controller.windowCount == 4)
        defer { controller.stop() }
        let tiler = try #require(controller.session?.tiler)
        let actions = ["focus-left", "focus-left", "focus-right", "move-left", "focus-first", "focus-last",
                       "center-column", "toggle-full-width", "move-right", "focus-left", "focus-left"]
        for action in actions {
            #expect(throws: Never.self) { try tiler.perform(action).get() }
            let focus = try #require(tiler.focus.flatMap { tiler.tiled[$0] })
            do {
                try pump("keys go to the focused window after \(action)", seconds: 3) {
                    let holders = Self.holders(names)
                    guard holders.count == 1, let holder = holders.first,
                          let shown = AXWindows.frame(of: focus.element) else { return false }
                    return pids[holder.index] == focus.pid && holder.reply == Self.keyReply(shown)
                }
            } catch {
                Issue.record("\(error): \(Self.holders(names).map(\.reply))")
            }
        }
    }

    /// A window Makiniri hides (another workspace, a hidden tab) shows no
    /// content on any display: at most a strip one point wide at its own
    /// top edge. macOS keeps 32 points of a window's height on screen and
    /// snaps one pushed more than a point past the right edge back to 40
    /// points shown (measured with the fixture driver on 27.2.1,
    /// 2026-12-18), so 1 by 32 points is the least any parking can leave.
    @Test func hiddenWindowsShowNoContent() throws {
        let names = [FixtureName.a, .b, .c]
        let fixtures = try names.map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let pids = try names.map { try #require(Fixtures.request("pid", $0).flatMap { pid_t($0) }) }
        let options = TileOptions(pids: pids, state: Scratch.state())
        let controller = TilingController(strip: URL(fileURLWithPath: Binaries.strip), options: options) { _ in }
        #expect(controller.start(trusted: true) == nil && controller.windowCount == 3)
        defer { controller.stop() }
        let tiler = try #require(controller.session?.tiler)
        let steps = [["move-to-workspace-down"], ["workspace-down"], ["workspace-up"],
                     ["focus-left", "consume-or-expel-right", "toggle-tabbed"]]
        for step in steps {
            for action in step { #expect(throws: Never.self) { try tiler.perform(action).get() } }
            try pump("the glide ends", seconds: 2) { tiler.motion?.isRunning != true }
            #expect(!tiler.parked.isEmpty, "\(step) hides a window")
            for id in tiler.parked {
                let window = try #require(tiler.tiled[id])
                let frame = try #require(AXWindows.frame(of: window.element))
                let shown = Self.screens.map { frame.intersection($0) }.filter { !$0.isNull }
                #expect(shown.allSatisfy { $0.width <= 1 && $0.height <= Self.keptHeight && $0.minY == frame.minY },
                        "\(step): a hidden window shows \(shown)")
            }
        }
    }

    /// The height macOS keeps on screen, whatever position is asked.
    static let keptHeight: CGFloat = 32

    /// Every display, in Accessibility's top-left coordinates.
    static var screens: [CGRect] {
        let top = NSScreen.screens.first?.frame.height ?? 0
        return NSScreen.screens.map { CGRect(x: $0.frame.minX, y: top - $0.frame.maxY,
                                             width: $0.frame.width, height: $0.frame.height) }
    }

    /// The reply a fixture gives when `frame` (Accessibility's top-left
    /// coordinates) is its key window, which it reports in AppKit's.
    static func keyReply(_ frame: CGRect) -> String {
        let top = NSScreen.screens.first?.frame.height ?? 0
        return "key \(Int(frame.minX)) \(Int(top - frame.maxY)) \(Int(frame.width)) \(Int(frame.height))"
    }

    /// The fixtures that say they hold the keyboard.
    static func holders(_ names: [FixtureName]) -> [(index: Int, reply: String)] {
        names.enumerated().compactMap { index, name in
            Fixtures.request("key", name).flatMap { $0.hasPrefix("key") ? (index, $0) : nil }
        }
    }
}
