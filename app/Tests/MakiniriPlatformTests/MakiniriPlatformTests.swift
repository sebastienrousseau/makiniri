// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

import ApplicationServices
import FixtureKit
@testable import MakiniriPlatform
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
        AppCapability(pid: 11, name: "Vault", bundleID: "org.example.vault", access: .denied, windows: 2,
                      axError: -25211),
        AppCapability(pid: 12, name: "Fixture B", bundleID: "com.sebastienrousseau.makiniri.fixture.B",
                      access: .allowed, windows: 1, axError: 0),
    ]

    @Test func reportCountsEveryAccessState() {
        let text = Report.render(context, apps: apps, surfaces: [])
        #expect(text.contains("Summary: 2 allowed, 2 denied, 0 unknown, 0 unavailable"))
        #expect(text.contains("Accessibility granted to Makiniri: no"))
    }

    @Test func reportKeepsTheRawErrorAndNamesNoWindow() {
        let text = Report.render(context, apps: apps, surfaces: [])
        #expect(text.contains("-25211\tMail\tcom.apple.mail"))
        #expect(text.contains("Fixture B\tcom.sebastienrousseau.makiniri.fixture.B"))
    }

    @Test func reportNamesOnlyAppleAndMakiniriApps() {
        let text = Report.render(context, apps: apps, surfaces: [])
        #expect(!text.contains("Vault"))
        #expect(!text.contains("org.example.vault"))
        #expect(!text.contains("Fixture A"))
        #expect(text.contains("  denied      2\t-25211\t(other app)\t-"))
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
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("makiniri-test-\(getpid()).sock").path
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

@Suite struct EdgeTests {
    @Test func everySurfaceStateHasALabel() {
        let states: [SurfaceState] = [.absent, .unverified, .verified(build: "26B131"), .permissionLimited,
                                      .failed(reason: "x"), .userDisabled, .compiledOut]
        #expect(states.map(\.label) == ["absent", "present, unverified", "verified on 26B131", "permission-limited",
                                        "failed: x", "disabled by the user", "compiled out"])
    }

    @Test func stallsParseWithinTheirBound() {
        #expect(FixtureCommand.parse("stall 300") == .stall(milliseconds: 300))
        #expect(FixtureCommand.parse("stall 99999") == nil)
        #expect(FixtureCommand.parse("stall soon") == nil)
        #expect(FixtureCommand.parse("ping twice") == nil)
    }

    @Test func socketsRefuseBadPathsAndBadLines() {
        let long = "/tmp/" + String(repeating: "x", count: 200)
        #expect(LineSocket.listen(at: long) == nil)
        #expect(LineSocket.request("ping", to: "/nonexistent/maki.sock") == nil)
        var pair: [Int32] = [0, 0]
        socketpair(AF_UNIX, SOCK_STREAM, 0, &pair)
        defer { close(pair[0]) }
        LineSocket.write(pair[1], "\n")
        #expect(LineSocket.readLine(pair[0]) == "")
        _ = [UInt8]([0xFF, 0xFE]).withUnsafeBufferPointer { write(pair[1], $0.baseAddress, 2) }
        #expect(LineSocket.readLine(pair[0]) == nil)
        close(pair[1])
        #expect(LineSocket.readLine(pair[0]) == nil)
    }
}
