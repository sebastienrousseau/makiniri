// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Each fixture control passes its own self-test through the driver
// (plan P0.7, F48): rejected writes and width limits, set over the
// fixture's socket and seen from the driver's command line.

import CoreGraphics
import FixtureKit
import Testing

@Suite(.serialized) @MainActor struct FixtureControlTests {
    @Test func controlsParseWithinTheirBounds() {
        #expect(FixtureCommand.parse("reject on") == .limit(.reject(true)))
        #expect(FixtureCommand.parse("reject off") == .limit(.reject(false)))
        #expect(FixtureCommand.parse("reject maybe") == nil && FixtureCommand.parse("reject") == nil)
        #expect(FixtureCommand.parse("maxwidth 500") == .limit(.maxWidth(points: 500)))
        #expect(FixtureCommand.parse("maxwidth 9000") == nil && FixtureCommand.parse("maxwidth wide") == nil)
        #expect(FixtureCommand.parse("late 400") == .limit(.late(milliseconds: 400)))
        #expect(FixtureCommand.parse("late 20000") == nil && FixtureCommand.parse("late soon") == nil)
        #expect(FixtureCommand.parse("step 50") == .limit(.step(points: 50)))
        #expect(FixtureCommand.parse("step 401") == nil)
        #expect(FixtureCommand.parse("nokey on") == .limit(.noKey(true)))
        #expect(FixtureCommand.parse("sheet off") == .show(.sheet(false)))
        #expect(FixtureCommand.parse("confidential on") == .show(.confidential(true)))
        #expect(FixtureCommand.parse("redraw") == .show(.redraw(after: 0)))
        #expect(FixtureCommand.parse("redraw 300") == .show(.redraw(after: 300)))
        #expect(FixtureCommand.parse("redraw now") == nil && FixtureCommand.parse("sheet maybe") == nil)
        #expect(FixtureCommand.parse("") == nil && FixtureCommand.parse("ping now please") == nil)
    }

    @Test func aSteppedFixtureTakesWholeStepsOnly() throws {
        let driver = Binaries.path("makiniri-fixture-driver")
        let fixture = try Fixtures.launch(.d)
        defer { Fixtures.finish(.d, fixture) }
        #expect(Child.run(driver, ["move", "D", "20", "100"]).stdout == "applied 20 100\n")
        #expect(Fixtures.request("step 50", .d) == "step 50")
        #expect(Child.run(driver, ["width", "D", "523"]).stdout == "mismatch requested 523 actual 500\n")
        // Its top edge stays where it was put.
        #expect(Child.run(driver, ["move", "D", "20", "100"]).stdout == "applied 20 100\n")
        #expect(Fixtures.request("step 0", .d) == "step 0")
        #expect(Child.run(driver, ["width", "D", "523"]).stdout == "applied 523\n")
    }

    @Test func aDelayedRedrawComesLater() throws {
        let fixture = try Fixtures.launch(.d)
        defer { Fixtures.finish(.d, fixture) }
        let before = try #require(Fixtures.request("generation", .d).flatMap(Int.init))
        #expect(Fixtures.request("redraw", .d) == String(before + 1))
        #expect(Fixtures.request("redraw 300", .d) == "redrawing 300")
        #expect(Fixtures.request("generation", .d) == String(before + 1))
        try pump("the late redraw", seconds: 3) { Fixtures.request("generation", .d) == String(before + 2) }
    }

    @Test func aConfidentialFixtureIsNotSharedWithOtherApps() throws {
        let fixture = try Fixtures.launch(.d)
        defer { Fixtures.finish(.d, fixture) }
        let pid = try #require(Fixtures.request("pid", .d).flatMap { pid_t($0) })
        // Read-only: other apps may capture it. Waited for, as the window
        // may not be on screen yet when the machine is busy.
        try pump("the window shared", seconds: 3) { Self.sharing(pid) == 1 }
        #expect(Fixtures.request("confidential on", .d) == "confidential on")
        try pump("the window kept from capture", seconds: 3) { Self.sharing(pid) == 0 }
        #expect(Fixtures.request("confidential off", .d) == "confidential off")
        try pump("the window shared again", seconds: 3) { Self.sharing(pid) == 1 }
    }

    /// The window server's sharing state of `pid`'s window: 0 none, 1
    /// read-only. Reading it captures nothing.
    static func sharing(_ pid: pid_t) -> Int? {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[CFString: Any]]
        return list?.first { ($0[kCGWindowOwnerPID] as? pid_t) == pid && ($0[kCGWindowLayer] as? Int) == 0 }
            .flatMap { $0[kCGWindowSharingState] as? Int }
    }

    @Test func aLateFixtureTakesItsFrameLater() throws {
        let driver = Binaries.path("makiniri-fixture-driver")
        let fixture = try Fixtures.launch(.d)
        defer { Fixtures.finish(.d, fixture) }
        #expect(Child.run(driver, ["move", "D", "20", "100"]).stdout == "applied 20 100\n")
        #expect(Child.run(driver, ["width", "D", "400"]).stdout == "applied 400\n")
        #expect(Fixtures.request("late 400", .d) == "late 400")
        // Asked, and not yet taken: the frame read back is the old one.
        #expect(Child.run(driver, ["width", "D", "500"]).stdout == "mismatch requested 500 actual 400\n")
        try pump("the late width", seconds: 3) {
            Fixtures.request("frame", .d)?.hasSuffix(" 500 \(height(.d))") == true
        }
        #expect(Fixtures.request("late 0", .d) == "late 0")
        #expect(Child.run(driver, ["width", "D", "450"]).stdout == "applied 450\n")
    }

    private func height(_ name: FixtureName) -> String {
        Fixtures.request("frame", name).flatMap { $0.split(separator: " ").last.map(String.init) } ?? ""
    }

    @Test func aFixtureRejectingWritesIsRefused() throws {
        let driver = Binaries.path("makiniri-fixture-driver")
        let fixture = try Fixtures.launch(.d)
        defer { Fixtures.finish(.d, fixture) }
        #expect(Child.run(driver, ["move", "D", "300", "200"]).stdout == "applied 300 200\n")
        #expect(Fixtures.request("reject on", .d) == "reject on")
        let before = Fixtures.request("frame", .d)
        let refused = Child.run(driver, ["move", "D", "340", "220"])
        #expect(refused.status == 1 && refused.stdout.hasPrefix("refused AXError"))
        let resized = Child.run(driver, ["width", "D", "500"])
        #expect(resized.status == 1 && resized.stdout.hasPrefix("refused AXError"))
        #expect(Fixtures.request("frame", .d) == before)
        #expect(Fixtures.request("reject off", .d) == "reject off")
        #expect(Child.run(driver, ["move", "D", "340", "220"]).stdout == "applied 340 220\n")
    }

    @Test func aFixtureHoldsItsWidthLimits() throws {
        let driver = Binaries.path("makiniri-fixture-driver")
        let fixture = try Fixtures.launch(.d)
        defer { Fixtures.finish(.d, fixture) }
        #expect(Child.run(driver, ["width", "D", "x"]).stderr.contains("must be a number"))
        // At the left edge and narrower than any screen, so only the
        // fixture's limits stop a resize: CI's runner (macOS 26.7.3) held
        // a 900-point width short of a 500-point limit from x = 540.
        #expect(Child.run(driver, ["move", "D", "20", "100"]).stdout == "applied 20 100\n")
        #expect(Fixtures.request("minwidth 200", .d) == "minwidth 200")
        #expect(Fixtures.request("maxwidth 300", .d) == "maxwidth 300")
        #expect(Child.run(driver, ["width", "D", "250"]).stdout == "applied 250\n")
        let wide = Child.run(driver, ["width", "D", "400"])
        #expect(wide.stdout == "mismatch requested 400 actual 300\n")
        #expect(wide.status == 1)
        let narrow = Child.run(driver, ["width", "D", "100"])
        #expect(narrow.stdout == "mismatch requested 100 actual 200\n")
        #expect(narrow.status == 1)
    }
}
