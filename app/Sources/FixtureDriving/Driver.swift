// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The fixture driver (F51): with the strip preview, the only 0.0.1 code
// that changes a window, and only a fixture's. It finds the target's pid
// through the fixture's own socket, so it cannot be pointed at a real app.
//
//   makiniri-fixture-driver ping A
//   makiniri-fixture-driver move A 300 200
//   makiniri-fixture-driver width A 500
//   makiniri-fixture-driver close A

import ApplicationServices
import FixtureKit
import Foundation

/// What a command printed and how the process should exit: 0 done, 1 a
/// move that did not land, 2 a usage or setup error (printed to stderr).
public struct Outcome: Equatable, Sendable {
    public let text: String
    public let status: Int32
}

public enum Driver {
    static let usage = "usage: makiniri-fixture-driver <ping|frame|close|move|width> <A|B|C|D> [x y | points]"
    /// How long one AX call to a fixture may take before it counts as
    /// refused, so a stalled fixture cannot hang the driver.
    static let timeout: Float = 0.25

    /// Run one command line (arguments without the program name).
    public static func run(_ args: [String]) -> Outcome {
        guard args.count >= 2, let name = FixtureName(rawValue: args[1]) else { return Outcome(text: usage, status: 2) }
        switch (args[0], args.count) {
        case ("ping", 2), ("frame", 2):
            let reply = LineSocket.request(args[0], to: name.socketPath)
            return Outcome(text: reply ?? "no fixture \(name.rawValue)", status: reply == nil ? 1 : 0)
        case ("close", 2):
            return withPid(name) { Outcome(text: closeWindow(pid: $0), status: 0) }
        case ("move", 4):
            guard let x = Double(args[2]), let y = Double(args[3]) else {
                return Outcome(text: "x and y must be numbers", status: 2)
            }
            return withPid(name) { pid in
                let result = move(pid: pid, to: CGPoint(x: x, y: y))
                return Outcome(text: result.description, status: result.succeeded ? 0 : 1)
            }
        case ("width", 3):
            guard let width = Double(args[2]) else { return Outcome(text: "width must be a number", status: 2) }
            return withPid(name) { pid in
                let result = resize(pid: pid, width: width)
                return Outcome(text: result.description, status: result.succeeded ? 0 : 1)
            }
        default:
            return Outcome(text: usage, status: 2)
        }
    }

    static func withPid(_ name: FixtureName, _ body: (pid_t) -> Outcome) -> Outcome {
        guard let pid = LineSocket.request("pid", to: name.socketPath).flatMap({ pid_t($0) }) else {
            return Outcome(text: "fixture \(name.rawValue) is not running", status: 2)
        }
        return body(pid)
    }

    static func firstWindow(pid: pid_t) -> AXUIElement? {
        var value: CFTypeRef?
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, timeout)
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value) == .success else {
            return nil
        }
        return (value as? [AXUIElement])?.first
    }

    static func move(pid: pid_t, to target: CGPoint) -> MoveResult {
        guard let window = firstWindow(pid: pid) else { return .noWindow }
        return move(window, to: target)
    }

    /// Set the window's position, then read back where it landed.
    static func move(_ window: AXUIElement, to target: CGPoint) -> MoveResult {
        var point = target
        let value = AXValueCreate(.cgPoint, &point)
        let error = AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, value as CFTypeRef)
        guard error == .success else { return .refused(error) }
        return landed(window, target)
    }

    static func resize(pid: pid_t, width: Double) -> ResizeResult {
        guard let window = firstWindow(pid: pid) else { return .noWindow }
        return resize(window, width: width)
    }

    /// Set the window's width, keeping its height, then read back the
    /// width it took.
    static func resize(_ window: AXUIElement, width: Double) -> ResizeResult {
        var size = CGSize(width: width, height: self.size(of: window)?.height ?? 0)
        let value = AXValueCreate(.cgSize, &size)
        let error = AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, value as CFTypeRef)
        guard error == .success else { return .refused(error) }
        return widthLanded(window, width)
    }

    static func widthLanded(_ window: AXUIElement, _ width: Double) -> ResizeResult {
        guard let actual = size(of: window)?.width else { return .noWindow }
        return actual == width ? .applied(actual) : .mismatch(requested: width, actual: actual)
    }

    static func size(of window: AXUIElement) -> CGSize? {
        var value: CFTypeRef?
        var size = CGSize.zero
        guard AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &value) == .success,
              // swiftlint:disable:next force_cast
              AXValueGetValue(value as! AXValue, .cgSize, &size) else { return nil }
        return size
    }

    static func landed(_ window: AXUIElement, _ target: CGPoint) -> MoveResult {
        guard let actual = position(of: window) else { return .noWindow }
        return actual == target ? .applied(actual) : .mismatch(requested: target, actual: actual)
    }

    static func position(of window: AXUIElement) -> CGPoint? {
        var value: CFTypeRef?
        var point = CGPoint.zero
        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &value) == .success,
              // swiftlint:disable:next force_cast
              AXValueGetValue(value as! AXValue, .cgPoint, &point) else { return nil }
        return point
    }

    /// Press the close button of the fixture's first window.
    static func closeWindow(pid: pid_t) -> String {
        guard let window = firstWindow(pid: pid) else { return "no window" }
        return press(closeButton(of: window))
    }

    static func closeButton(of window: AXUIElement) -> AXUIElement {
        var value: CFTypeRef?
        AXUIElementCopyAttributeValue(window, kAXCloseButtonAttribute as CFString, &value)
        // An element read that fails leaves the window itself, whose press
        // the fixture refuses: one path for both.
        // swiftlint:disable:next force_cast
        return value.map { $0 as! AXUIElement } ?? window
    }

    static func press(_ element: AXUIElement) -> String {
        let error = AXUIElementPerformAction(element, kAXPressAction as CFString)
        return error == .success ? "closed" : "refused AXError \(error.rawValue)"
    }
}

/// What a move did, read back from the window.
public enum MoveResult: Equatable, CustomStringConvertible {
    case applied(CGPoint)
    case refused(AXError)
    case mismatch(requested: CGPoint, actual: CGPoint)
    case noWindow

    public var description: String {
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

/// What a resize did, read back from the window's width.
public enum ResizeResult: Equatable, CustomStringConvertible {
    case applied(Double)
    case refused(AXError)
    case mismatch(requested: Double, actual: Double)
    case noWindow

    public var description: String {
        switch self {
        case .applied(let width): "applied \(Int(width))"
        case .refused(let e): "refused AXError \(e.rawValue)"
        case .mismatch(let r, let a): "mismatch requested \(Int(r)) actual \(Int(a))"
        case .noWindow: "no window"
        }
    }

    var succeeded: Bool {
        if case .applied = self { return true }
        return false
    }
}
