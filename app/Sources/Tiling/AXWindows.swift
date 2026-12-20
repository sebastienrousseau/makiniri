// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Reading and writing windows through public Accessibility API, shared by
// the strip preview (fixtures only) and the tiler (real windows). No
// window title is ever read (AGENTS.md rule 5).

import AppKit
import ApplicationServices
import Synchronization

enum AXWindows {
    /// How long one Accessibility call may wait for an app that hangs.
    static let timeout: Float = 0.25

    /// The counts below, kept behind a lock: writes run on the executor's
    /// threads as well as the main one (P1.4).
    private struct Counts {
        var writes: [pid_t: Int] = [:]
        var timings: [pid_t: [LatencySample]] = [:]
        var moveTimings: [pid_t: [LatencySample]] = [:]
    }

    private static let counts = Mutex(Counts())

    /// Moves and resizes sent, taken or refused, by process: a window
    /// written again and again is a frame loop (a release-stopping
    /// condition), whatever the app makes of each write.
    static var writes: [pid_t: Int] { counts.withLock { $0.writes } }

    private static func count(_ element: AXUIElement) {
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        counts.withLock { $0.writes[pid, default: 0] += 1 }
    }

    /// How long each frame write took to be answered, by process: the
    /// move and resize together, from the call to the app's answer, and
    /// refused when either half was. At most `maxTimings` per process.
    /// `--tile --latency` prints them at the end (P0.2, on real apps).
    static var timings: [pid_t: [LatencySample]] { counts.withLock { $0.timings } }
    static let maxTimings = 10_000

    /// The same for moves alone (a scroll of the strip, a parking), kept
    /// apart: a move costs an app far less than a resize.
    static var moveTimings: [pid_t: [LatencySample]] { counts.withLock { $0.moveTimings } }

    /// Move, then resize, and say what happened: the first half not done
    /// decides. An app that did not answer the move, or a window gone, is
    /// not asked again for the size, so a busy app holds one write for
    /// one timeout.
    @discardableResult
    static func place(_ element: AXUIElement, at rect: CGRect) -> WriteResult {
        timed(element, moved: false) {
            let moved = WriteResult(move(element, to: rect.origin))
            let sized = moved.answered ? WriteResult(resize(element, to: rect.size)) : moved
            return moved == .done ? sized : moved
        }
    }

    /// Move only, timed like `place`: a window whose size stays is never
    /// sent a resize, which an app may answer with a whole relayout.
    @discardableResult
    static func shift(_ element: AXUIElement, to point: CGPoint) -> WriteResult {
        timed(element, moved: true) { WriteResult(move(element, to: point)) }
    }

    private static func timed(_ element: AXUIElement, moved: Bool, _ write: () -> WriteResult) -> WriteResult {
        let start = DispatchTime.now().uptimeNanoseconds
        let result = write()
        let took = DispatchTime.now().uptimeNanoseconds - start
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        note(LatencySample(outcome: result.outcome, returned: took, matched: result == .done ? took : nil), pid,
             moved: moved)
        return result
    }

    /// Keep one timed write, up to `maxTimings` for the process.
    static func note(_ sample: LatencySample, _ pid: pid_t, moved: Bool = false) {
        let kept: WritableKeyPath<Counts, [pid_t: [LatencySample]]> = moved ? \.moveTimings : \.timings
        counts.withLock { counts in
            guard counts[keyPath: kept][pid, default: []].count < maxTimings else { return }
            counts[keyPath: kept][pid, default: []].append(sample)
        }
    }

    /// Set the size only; what Accessibility answered.
    @discardableResult
    static func resize(_ element: AXUIElement, to size: CGSize) -> AXError {
        var size = size
        var answer = AXError.illegalArgument
        if let value = AXValueCreate(.cgSize, &size) {
            count(element)
            answer = AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, value)
        }
        return answer
    }

    /// The window at `point` (AX coordinates): the frontmost ordinary
    /// window there, asked of the app that owns it.
    static func window(at point: CGPoint) -> AXUIElement? {
        owner(at: point).flatMap { pid in
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app, timeout)
            var hit: AXUIElement?
            AXUIElementCopyElementAtPosition(app, Float(point.x), Float(point.y), &hit)
            // The hit is the window itself (its frame), or an element in it.
            return hit.flatMap { found in
                [found, element(copy(found, kAXWindowAttribute))].compactMap(\.self)
                    .first { copy($0, kAXRoleAttribute) as? String == kAXWindowRole }
            }.map(bounded)
        }
    }

    /// The app owning the frontmost ordinary (layer 0) window at `point`,
    /// never Makiniri, so its focus ring and key guide are not in the way.
    /// The window server gives owners and bounds without any grant; no
    /// title is read.
    static func owner(at point: CGPoint) -> pid_t? {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        return (list as? [[String: Any]]).flatMap { windows in
            windows.first { info in
                info[kCGWindowLayer as String] as? Int == 0
                    && info[kCGWindowOwnerPID as String] as? pid_t != getpid()
                    && (info[kCGWindowBounds as String] as? NSDictionary)
                        .flatMap { CGRect(dictionaryRepresentation: $0) }?.contains(point) == true
            }
        }.flatMap { $0[kCGWindowOwnerPID as String] as? pid_t }
    }

    /// Set a window's position only; what Accessibility answered.
    @discardableResult
    static func move(_ element: AXUIElement, to point: CGPoint) -> AXError {
        var origin = point
        var answer = AXError.illegalArgument
        if let position = AXValueCreate(.cgPoint, &origin) {
            count(element)
            answer = AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, position)
        }
        return answer
    }

    /// Raise the window, make it its app's main window, and bring the app
    /// forward, so keystrokes go to it. macOS refuses a background app
    /// that asks another to come forward (`activate()`, and Launch
    /// Services too once the person is using the front app), but lets an
    /// app hand activation over once it is active itself: Makiniri
    /// activates, then yields to the window's app.
    @MainActor
    static func raise(_ element: AXUIElement, pid: pid_t) {
        AXUIElementSetAttributeValue(element, kAXMainAttribute as CFString, kCFBooleanTrue)
        AXUIElementPerformAction(element, kAXRaiseAction as CFString)
        activate(pid)
    }

    /// Bring the app forward, as `raise` does once its window is raised:
    /// on the main thread, where AppKit allows it.
    @MainActor
    static func activate(_ pid: pid_t) {
        guard let app = NSRunningApplication(processIdentifier: pid) else { return }
        FrontApp.note(pid)
        NSApplication.shared.activate()
        app.activate(from: .current, options: [])
    }

    /// An app's windows, front to back, each bounded; none when it does
    /// not answer.
    static func windows(of pid: pid_t) -> [AXUIElement] {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, timeout)
        return (copy(app, kAXWindowsAttribute) as? [AXUIElement] ?? []).map(bounded)
    }

    /// The element with the timeout set on it. A timeout set on an app
    /// does not reach the windows read from it (F30): every handle is
    /// bounded where it is acquired, and again when it is acquired again.
    static func bounded(_ element: AXUIElement) -> AXUIElement {
        AXUIElementSetMessagingTimeout(element, timeout)
        return element
    }

    static func frame(of element: AXUIElement) -> CGRect? {
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard let position = value(copy(element, kAXPositionAttribute)), AXValueGetValue(position, .cgPoint, &origin),
              let extent = value(copy(element, kAXSizeAttribute)), AXValueGetValue(extent, .cgSize, &size) else {
            return nil
        }
        return CGRect(origin: origin, size: size)
    }

    /// The window that has keyboard focus, in whichever app is frontmost.
    /// The focused window of the app the person is using (FrontApp). The
    /// system-wide focused-application read fails now and then, and names
    /// Makiniri while its menu is open.
    static func focusedWindow() -> AXUIElement? {
        FrontApp.pid.flatMap { pid in
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app, timeout)
            return element(copy(app, kAXFocusedWindowAttribute)).map(bounded)
        }
    }

    static func copy(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        return value
    }

    /// A value read as an AXUIElement, checked by its Core Foundation type.
    static func element(_ value: CFTypeRef?) -> AXUIElement? {
        guard let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return unsafeDowncast(value, to: AXUIElement.self)
    }

    /// A value read as an AXValue, checked by its Core Foundation type.
    static func value(_ value: CFTypeRef?) -> AXValue? {
        guard let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        return unsafeDowncast(value, to: AXValue.self)
    }
}

/// What a write came to (plan P1.4, F29): each answer its own case, so a
/// busy app, a closed window and a refusal are never counted as one.
enum WriteResult: Equatable, CustomStringConvertible {
    /// The app took it. Whether the window went there is a read-back's
    /// question, judged by the model (F18).
    case done
    /// The app did not answer within the timeout: no evidence either way.
    case busy
    /// The window no longer exists.
    case gone
    /// The app answered no.
    case refused(AXError)

    init(_ error: AXError) {
        switch error {
        case .success: self = .done
        case .cannotComplete: self = .busy
        case .invalidUIElement: self = .gone
        default: self = .refused(error)
        }
    }

    /// Whether the app answered and the window is there to ask again.
    var answered: Bool { self != .busy && self != .gone }

    /// As the latency study counts it (P0.2): an app that did not answer
    /// timed out; any other answer but done refused.
    var outcome: LatencyOutcome {
        switch self {
        case .done: .success
        case .busy: .timeout
        case .gone, .refused: .refused
        }
    }

    var description: String {
        switch self {
        case .done: "done"
        case .busy: "busy"
        case .gone: "gone"
        case .refused(let error): "refused AXError \(error.rawValue)"
        }
    }
}
