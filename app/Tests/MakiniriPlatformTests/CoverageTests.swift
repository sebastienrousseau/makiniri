// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Where each app stands with the layout (plan P1.10): managed, floated by
// the person, or outside it with the reason in plain words. Read once,
// when the person opens the menu. Fixture windows only.

import AppKit
import FixtureKit
@testable import MakiniriHost
import MakiniriPlatform
@testable import Tiling
import Testing

@Suite struct CoverageTests {
    @Test func eachReadSaysWhereAnAppStands() {
        let read = { (access: Access, shown: Int, tileable: Int, floating: Bool) in
            Coverage.of(access: access, shown: shown, tileable: tileable, floating: floating)
        }
        #expect(read(.allowed, 2, 2, false) == .managed(windows: 2))
        #expect(read(.allowed, 2, 0, false) == .immovable)
        #expect(read(.allowed, 2, 2, true) == .floating)
        #expect(read(.allowed, 0, 0, false) == nil, "no window, nothing to say")
        #expect(read(.denied, 0, 0, true) == .denied, "a refusal is said even for a floated app")
        #expect(read(.unknown, 0, 0, false) == .notAnswering, "a timeout is never a refusal")
        #expect(read(.unavailable, 0, 0, false) == nil)
    }

    @Test func eachStandingReadsAsOnePlainLine() {
        let line = { (coverage: Coverage) in AppCoverage(name: "Mail", coverage: coverage).line }
        #expect(line(.managed(windows: 1)) == "Mail is managed (1 window)")
        #expect(line(.managed(windows: 3)) == "Mail is managed (3 windows)")
        #expect(line(.floating) == "Mail floats, as you chose")
        #expect(line(.immovable) == "Mail is outside this layout: its windows cannot be moved")
        #expect(line(.denied) == "Mail is outside this layout: macOS does not let Makiniri control it")
        #expect(line(.notAnswering) == "Mail is not answering; Makiniri will look again next time")
    }
}

extension WindowTests {
    @Test func theMenuNamesWhatIsManagedAndWhatIsNot() throws {
        let fixtures = try [FixtureName.a, .b].map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let pids = try [FixtureName.a, .b].map { name in
            try #require(Fixtures.request("pid", name).flatMap { pid_t($0) })
        }
        let names = zip(pids, ["A", "B"]).map { FoundWindow.name(of: $0, app: $1) }
        let host = HostDelegate(trust: { true }, strip: URL(fileURLWithPath: Binaries.strip),
                                options: TileOptions(pids: pids, state: Scratch.state()))
        let menu = host.makeMenu()
        host.menuNeedsUpdate(menu)
        #expect(host.tiling.coverage().isEmpty && host.appsItem.isHidden, "nothing is read before tiling")
        #expect(Fixtures.request("reject on", .b) == "reject on")
        host.toggleTiling()
        defer { host.tiling.stop() }
        let lines = host.tiling.coverage().map(\.line)
        #expect(lines == ["\(names[0]) is managed (1 window)",
                          "\(names[1]) is outside this layout: its windows cannot be moved"])
        host.menuNeedsUpdate(menu)
        #expect(!host.appsItem.isHidden && host.appsItem.submenu?.items.map(\.title) == lines)
        #expect(host.appsItem.submenu?.items.allSatisfy { !$0.isEnabled } == true, "said, not clicked")
        // A busy app is said to be busy, never refused.
        #expect(Fixtures.request("stall 1500", .a) == "stalling 1500")
        let busy = host.tiling.coverage().first?.line
        #expect(busy == "\(names[0]) is not answering; Makiniri will look again next time")
        try wait("A answers again", seconds: 5) { Fixtures.request("ping", .a) != nil }
    }

    @Test func losingControlOfAWindowIsSaidOnce() throws {
        let fixtures = try [FixtureName.a, .b].map { ($0, try Fixtures.launch($0)) }
        defer { fixtures.forEach { Fixtures.finish($0.0, $0.1) } }
        let pids = try [FixtureName.a, .b].map { name in
            try #require(Fixtures.request("pid", name).flatMap { pid_t($0) })
        }
        let host = HostDelegate(trust: { true }, strip: URL(fileURLWithPath: Binaries.strip),
                                options: TileOptions(pids: pids, state: Scratch.state()))
        let menu = host.makeMenu()
        host.toggleTiling()
        defer { host.tiling.stop() }
        #expect(host.tiling.windowCount == 2)
        // B's window stays on screen but stops taking moves.
        #expect(Fixtures.request("reject on", .b) == "reject on")
        host.tiling.tick()
        #expect(host.tiling.windowCount == 1, "it leaves the layout where it is")
        host.menuNeedsUpdate(menu)
        #expect(host.status.title == "Management paused for \(FoundWindow.name(of: pids[1], app: "B"))")
        #expect(host.tiling.takeNotice() == nil, "said once")
        // A window the person minimises leaves the layout without a notice.
        #expect(Fixtures.request("reject off", .b) == "reject off")
        host.tiling.tick()
        #expect(host.tiling.windowCount == 2)
        let minimised = try #require(AXWindows.windows(of: pids[0]).first)
        AXUIElementSetAttributeValue(minimised, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
        try wait("A is minimised", seconds: 5) { RealWindows.traits(of: minimised).minimized }
        host.tiling.tick()
        #expect(host.tiling.windowCount == 1 && host.tiling.takeNotice() == nil)
    }
}
