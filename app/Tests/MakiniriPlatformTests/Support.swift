// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// What the window tests share: the built executables, fixture apps
// launched from the test's own shell (which holds Accessibility: F57),
// and child processes whose output is read whole.

import AppKit
import ApplicationServices
import Darwin
import FixtureKit
import Foundation
import Testing
@testable import Tiling

enum Binaries {
    /// The package's build products: `MAKINIRI_BIN_DIR` (set by the gate,
    /// which builds them instrumented), else the folder the test bundle
    /// was built into, which holds them. Never `swift build
    /// --show-bin-path`: `swift test` holds the build lock and it waits.
    static let dir: URL = {
        if let dir = ProcessInfo.processInfo.environment["MAKINIRI_BIN_DIR"] {
            return URL(fileURLWithPath: dir)
        }
        let bundle = CommandLine.arguments.lazy
            .compactMap { arg in arg.range(of: ".xctest").map { arg[..<$0.lowerBound] } }.first
        return URL(fileURLWithPath: String(bundle ?? "") + ".xctest").deletingLastPathComponent()
    }()

    /// The Rust strip model: `MAKINIRI_STRIP`, else the repository's debug build.
    static let strip: String = ProcessInfo.processInfo.environment["MAKINIRI_STRIP"]
        ?? URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("target/debug/makiniri-strip").path

    static func path(_ name: String) -> String {
        dir.appendingPathComponent(name).path
    }
}

struct Child {
    let status: Int32
    let stdout: String
    let stderr: String

    /// Run to completion, reading both streams whole at once (so neither
    /// pipe fills while the other is read). A child still running after
    /// `seconds` is killed and gives status -2, naming itself in stderr.
    static func run(_ program: String, _ args: [String], cwd: URL? = nil, env: [String: String] = [:],
                    seconds: TimeInterval = 60) -> Child {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: program)
        process.arguments = args
        process.currentDirectoryURL = cwd
        process.environment = Scratch.environment.merging(env) { $1 }
        let out = Pipe()
        let err = Pipe()
        process.standardOutput = out
        process.standardError = err
        do {
            try process.run()
        } catch {
            return Child(status: -1, stdout: "", stderr: "\(program): \(error)")
        }
        let stdout = Drained(out), stderr = Drained(err)
        guard process.end(within: seconds) else {
            let name = ([URL(fileURLWithPath: program).lastPathComponent] + args).joined(separator: " ")
            return Child(status: -2, stdout: stdout.text, stderr: "timed out after \(Int(seconds)) s: \(name)")
        }
        return Child(status: process.terminationStatus, stdout: stdout.text, stderr: stderr.text)
    }

    static func text(_ data: Data) -> String {
        String(bytes: data, encoding: .utf8) ?? "(not UTF-8)"
    }
}

/// A pipe read to its end on a thread of its own.
final class Drained: @unchecked Sendable {
    private let done = DispatchSemaphore(value: 0)
    private var data = Data()

    init(_ pipe: Pipe) {
        Thread.detachNewThread { [self] in
            data = pipe.fileHandleForReading.readDataToEndOfFile()
            done.signal()
        }
    }

    /// What was read, once the writer closed the pipe (or after 5 s, if
    /// a grandchild still holds it open).
    var text: String {
        _ = done.wait(timeout: .now() + 5)
        return Child.text(data)
    }
}

extension Process {
    /// Wait up to `seconds` for the process to exit. Past that, kill it,
    /// wait for the kill to land and return false, so no test waits on a
    /// child for ever.
    @discardableResult
    func end(within seconds: TimeInterval = 10) -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while isRunning, Date() < deadline {
            usleep(20_000)
        }
        guard isRunning else { return true }
        kill(processIdentifier, SIGKILL)
        waitUntilExit()
        return false
    }
}

/// Where a test's recovery journal and tiling lock go: a new directory
/// each time, so no test reads the person's own journal or another
/// test's lock.
enum Scratch {
    /// A config file that is not there, so no test reads the person's.
    static func config() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("makiniri-config-\(UUID().uuidString).kdl")
    }

    static func state() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("makiniri-state-\(UUID().uuidString)")
    }

    /// This process's environment with a fresh `MAKINIRI_STATE`, and a
    /// `MAKINIRI_CONFIG` folder that is not there, for a Makiniri started
    /// from a test.
    static var environment: [String: String] {
        ProcessInfo.processInfo.environment.merging(["MAKINIRI_STATE": state().path,
                                                     "MAKINIRI_CONFIG": config().deletingPathExtension().path]) { $1 }
    }
}

/// A running Makiniri.app may tile the fixture windows under a test.
struct MakiniriRunning: Error, CustomStringConvertible {
    var description: String { "Makiniri.app is running; quit it before running the window tests" }
}

enum Fixtures {
    /// Launch a fixture app and wait until its socket answers.
    static func launch(_ name: FixtureName) throws -> Process {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: "com.sebastienrousseau.makiniri")
        guard running.isEmpty else {
            throw MakiniriRunning()
        }
        stop(name)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: Binaries.path("MakiniriFixture\(name.rawValue)"))
        try process.run()
        try wait("fixture \(name.rawValue) answers") { LineSocket.request("ping", to: name.socketPath) != nil }
        return process
    }

    /// Ask a running fixture to quit, and wait for it to go.
    static func stop(_ name: FixtureName) {
        guard LineSocket.request("quit", to: name.socketPath) != nil else { return }
        try? wait("fixture \(name.rawValue) quits") { LineSocket.request("ping", to: name.socketPath) == nil }
    }

    /// Stop a fixture this test launched and see it gone; one that will
    /// not go is killed and the test fails, naming it.
    static func finish(_ name: FixtureName, _ process: Process) {
        stop(name)
        if !process.end() {
            Issue.record("fixture \(name.rawValue) did not quit within 10 s; killed")
        }
    }

    static func request(_ line: String, _ name: FixtureName) -> String? {
        LineSocket.request(line, to: name.socketPath)
    }

    /// Launch a fixture from an app bundle made for the test, through
    /// Launch Services, as a person's apps are launched, so it has a
    /// bundle ID as their apps do.
    static func launchBundled(_ name: FixtureName) throws -> pid_t {
        _ = try launch(name) // the same refusal while Makiniri.app runs
        stop(name)
        let executable = "MakiniriFixture\(name.rawValue)"
        let app = FileManager.default.temporaryDirectory
            .appendingPathComponent("makiniri-tests-\(getpid())/Fixture \(name.rawValue).app")
        let macos = app.appendingPathComponent("Contents/MacOS")
        try? FileManager.default.removeItem(at: app)
        try FileManager.default.createDirectory(at: macos, withIntermediateDirectories: true)
        try FileManager.default.copyItem(atPath: Binaries.path(executable),
                                         toPath: macos.appendingPathComponent(executable).path)
        let info: [String: String] = [
            "CFBundleExecutable": executable, "CFBundlePackageType": "APPL",
            "CFBundleIdentifier": "com.sebastienrousseau.makiniri.tests.fixture.\(name.rawValue)"
        ]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: app.appendingPathComponent("Contents/Info.plist"))
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        NSWorkspace.shared.openApplication(at: app, configuration: configuration)
        try pump("bundled fixture \(name.rawValue) answers") { request("ping", name) != nil }
        return try #require(request("pid", name).flatMap { pid_t($0) })
    }
}

/// Wait while the main run loop runs, so notifications and timers fire.
func pump(_ what: String, seconds: Double = 10, _ condition: () -> Bool) throws {
    let deadline = Date().addingTimeInterval(seconds)
    while !condition() {
        guard Date() < deadline else { throw Timeout(what: what) }
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))
    }
}

/// Wait until the tiler's queued writes are answered and their results
/// handed back (plan P1.4: frame writes leave the main thread), as a
/// person would see the windows a moment after a key.
@MainActor func drain(_ tiler: Tiler?) throws {
    try pump("the tiler's writes", seconds: 5) { tiler?.executor.isIdle != false }
    RunLoop.main.run(until: Date().addingTimeInterval(0.01))
}

struct Timeout: Error, CustomStringConvertible {
    let what: String
    var description: String { "timed out waiting until \(what)" }
}

/// Poll `condition` every 50 ms for up to `seconds`.
func wait(_ what: String, seconds: Double = 10, _ condition: () -> Bool) throws {
    let deadline = Date().addingTimeInterval(seconds)
    while !condition() {
        guard Date() < deadline else { throw Timeout(what: what) }
        usleep(50_000)
    }
}

/// Reading another app's UI the way a user's assistive tool does.
enum AXRead {
    static func element(_ parent: AXUIElement, _ attribute: String) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(parent, attribute as CFString, &value) == .success else { return nil }
        // swiftlint:disable:next force_cast
        return (value as! AXUIElement)
    }

    static func children(_ parent: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        AXUIElementCopyAttributeValue(parent, kAXChildrenAttribute as CFString, &value)
        return value as? [AXUIElement] ?? []
    }

    static func title(_ element: AXUIElement) -> String? {
        var value: CFTypeRef?
        AXUIElementCopyAttributeValue(element, kAXTitleAttribute as CFString, &value)
        return value as? String
    }
}
