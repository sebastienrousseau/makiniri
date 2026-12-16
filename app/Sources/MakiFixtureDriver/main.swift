// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The fixture driver (F51): the only 0.0.1 code that changes a window,
// and only a fixture's. It finds the target's pid through the fixture's
// own socket, so it cannot be pointed at a real app.
//
//   maki-fixture-driver ping A
//   maki-fixture-driver move A 300 200
//   maki-fixture-driver close A

import ApplicationServices
import FixtureKit
import Foundation

enum MoveResult: CustomStringConvertible {
    case applied(CGPoint)
    case refused(AXError)
    case mismatch(requested: CGPoint, actual: CGPoint)
    case noWindow

    var description: String {
        switch self {
        case .applied(let p): "applied \(Int(p.x)) \(Int(p.y))"
        case .refused(let e): "refused AXError \(e.rawValue)"
        case .mismatch(let r, let a): "mismatch requested \(Int(r.x)) \(Int(r.y)) actual \(Int(a.x)) \(Int(a.y))"
        case .noWindow: "no window"
        }
    }

    var succeeded: Bool {
        if case .applied = self { return true }
        return false
    }
}

func firstWindow(pid: pid_t) -> AXUIElement? {
    var value: CFTypeRef?
    let app = AXUIElementCreateApplication(pid)
    guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value) == .success else { return nil }
    return (value as? [AXUIElement])?.first
}

func position(of window: AXUIElement) -> CGPoint? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &value) == .success,
          let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
    var point = CGPoint.zero
    // swiftlint:disable:next force_cast
    return AXValueGetValue(value as! AXValue, .cgPoint, &point) ? point : nil
}

func move(pid: pid_t, to target: CGPoint) -> MoveResult {
    guard let window = firstWindow(pid: pid) else { return .noWindow }
    var point = target
    guard let value = AXValueCreate(.cgPoint, &point) else { return .noWindow }
    let error = AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, value)
    guard error == .success else { return .refused(error) }
    let actual = position(of: window) ?? .zero
    return actual == target ? .applied(actual) : .mismatch(requested: target, actual: actual)
}

/// Press the close button of the fixture's first window.
func closeWindow(pid: pid_t) -> String {
    guard let window = firstWindow(pid: pid) else { return "no window" }
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(window, kAXCloseButtonAttribute as CFString, &value) == .success,
          let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return "no close button" }
    // swiftlint:disable:next force_cast
    let error = AXUIElementPerformAction(value as! AXUIElement, kAXPressAction as CFString)
    return error == .success ? "closed" : "refused AXError \(error.rawValue)"
}

func fixturePid(_ name: FixtureName) -> pid_t? {
    LineSocket.request("pid", to: name.socketPath).flatMap { pid_t($0) }
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("maki-fixture-driver: \(message)\n".utf8))
    exit(2)
}

let args = Array(CommandLine.arguments.dropFirst())
guard args.count >= 2, let name = FixtureName(rawValue: args[1]) else {
    fail("usage: maki-fixture-driver <ping|frame|close|move> <A|B> [x y]")
}
switch (args[0], args.count) {
case ("ping", 2):
    print(LineSocket.request("ping", to: name.socketPath) ?? "no fixture \(name.rawValue)")
case ("close", 2):
    guard let pid = fixturePid(name) else { fail("fixture \(name.rawValue) is not running") }
    print(closeWindow(pid: pid))
case ("frame", 2):
    print(LineSocket.request("frame", to: name.socketPath) ?? "no reply from fixture \(name.rawValue)")
case ("move", 4):
    guard let x = Double(args[2]), let y = Double(args[3]) else { fail("x and y must be numbers") }
    guard let pid = fixturePid(name) else { fail("fixture \(name.rawValue) is not running") }
    let result = move(pid: pid, to: CGPoint(x: x, y: y))
    print(result)
    exit(result.succeeded ? 0 : 1)
default:
    fail("usage: maki-fixture-driver <ping|frame|close|move> <A|B> [x y]")
}
