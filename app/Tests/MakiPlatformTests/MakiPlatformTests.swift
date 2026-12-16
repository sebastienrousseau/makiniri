// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

import ApplicationServices
import FixtureKit
@testable import MakiPlatform
import Testing

@Suite struct CapabilityTests {
    @Test func readableEmptyWindowListIsAccessNotFailure() {
        #expect(Capabilities.access(for: .success) == .allowed)
        #expect(Capabilities.access(for: .noValue) == .allowed)
    }

    @Test func refusalIsDeniedAndTimeoutIsUnknown() {
        #expect(Capabilities.access(for: .apiDisabled) == .denied)
        #expect(Capabilities.access(for: .cannotComplete) == .unknown)
        #expect(Capabilities.access(for: .failure) == .unknown)
    }

    @Test func nonAccessibleAppIsUnavailable() {
        #expect(Capabilities.access(for: .attributeUnsupported) == .unavailable)
        #expect(Capabilities.access(for: .notImplemented) == .unavailable)
    }
}

@Suite struct ReportTests {
    let context = ReportContext(osVersion: "27.2.1", appVersion: "0.0.1", trusted: false)
    let apps = [
        AppCapability(pid: 7, name: "Mail", bundleID: "com.apple.mail", access: .denied, windows: 0, axError: -25211),
        AppCapability(pid: 9, name: "Fixture A", bundleID: nil, access: .allowed, windows: 1, axError: 0),
    ]

    @Test func reportCountsEveryAccessState() {
        let text = Report.render(context, apps: apps, surfaces: [])
        #expect(text.contains("Summary: 1 allowed, 1 denied, 0 unknown, 0 unavailable"))
        #expect(text.contains("Accessibility granted to Makiniri: no"))
    }

    @Test func reportKeepsTheRawErrorAndNamesNoWindow() {
        let text = Report.render(context, apps: apps, surfaces: [])
        #expect(text.contains("-25211\tMail\tcom.apple.mail"))
        #expect(text.contains("Fixture A\t-"))
    }

    @Test func surfacesShowTheirBaseline() {
        let surface = PrivateSurfaces.all[0]
        let text = Report.render(context, apps: [], surfaces: [(surface, .compiledOut)])
        #expect(text.contains("_AXUIElementGetWindow: compiled out; without it: process-scoped AX identity"))
    }
}

@Suite struct PrivateSurfaceTests {
    @Test func inventoryLooksUpWithoutCallingAndCoversEverySurface() {
        let inventory = PrivateSurfaces.inventory()
        #expect(inventory.count == PrivateSurfaces.all.count)
        for (_, state) in inventory {
            #expect([SurfaceState.absent, .unverified, .compiledOut].contains(state))
        }
    }
}

@Suite struct FixtureProtocolTests {
    @Test func commandsParseAndUnknownIsRefused() {
        #expect(FixtureCommand.parse("ping\n") == .ping)
        #expect(FixtureCommand.parse(" frame ") == .frame)
        #expect(FixtureCommand.parse("rm -rf") == nil)
    }

    @Test func redrawStampsANewGeneration() {
        var state = FixtureState(name: .b)
        state.redraw()
        state.redraw()
        #expect(state.label == "Makiniri fixture B, generation 2")
    }

    @Test func socketRoundTripsOneLine() throws {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("maki-test-\(getpid()).sock").path
        let fd = try #require(LineSocket.listen(at: path))
        defer { close(fd); unlink(path) }
        let server = Thread {
            let client = accept(fd, nil, nil)
            let line = LineSocket.readLine(client) ?? ""
            LineSocket.write(client, "echo \(line)\n")
            close(client)
        }
        server.start()
        #expect(LineSocket.request("ping", to: path) == "echo ping")
    }
}
