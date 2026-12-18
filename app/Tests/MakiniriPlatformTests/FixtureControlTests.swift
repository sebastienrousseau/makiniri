// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Each fixture control passes its own self-test through the driver
// (plan P0.7, F48): rejected writes and width limits, set over the
// fixture's socket and seen from the driver's command line.

import FixtureKit
import Testing

@Suite(.serialized) @MainActor struct FixtureControlTests {
    @Test func controlsParseWithinTheirBounds() {
        #expect(FixtureCommand.parse("reject on") == .limit(.reject(true)))
        #expect(FixtureCommand.parse("reject off") == .limit(.reject(false)))
        #expect(FixtureCommand.parse("reject maybe") == nil && FixtureCommand.parse("reject") == nil)
        #expect(FixtureCommand.parse("maxwidth 500") == .limit(.maxWidth(points: 500)))
        #expect(FixtureCommand.parse("maxwidth 9000") == nil && FixtureCommand.parse("maxwidth wide") == nil)
    }

    @Test func aFixtureRejectingWritesIsRefused() throws {
        let driver = Binaries.path("makiniri-fixture-driver")
        let fixture = try Fixtures.launch(.d)
        defer { Fixtures.stop(.d); fixture.waitUntilExit() }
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
        defer { Fixtures.stop(.d); fixture.waitUntilExit() }
        #expect(Child.run(driver, ["width", "D", "x"]).stderr.contains("must be a number"))
        #expect(Fixtures.request("minwidth 300", .d) == "minwidth 300")
        #expect(Fixtures.request("maxwidth 500", .d) == "maxwidth 500")
        #expect(Child.run(driver, ["width", "D", "400"]).stdout == "applied 400\n")
        let wide = Child.run(driver, ["width", "D", "900"])
        #expect(wide.status == 1 && wide.stdout == "mismatch requested 900 actual 500\n")
        let narrow = Child.run(driver, ["width", "D", "100"])
        #expect(narrow.status == 1 && narrow.stdout == "mismatch requested 100 actual 300\n")
    }
}
