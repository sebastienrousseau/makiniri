// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Mouse move and resize (D20): Option-Command-drag moves a window,
// Option-Command-Shift-drag resizes it. A tiled window's column moves
// along the strip or takes the width dragged; any other window moves or
// resizes freely. The event tap only decides, at once, whether a click
// is Makiniri's (Option-Command held); every AX call runs afterwards on
// the main run loop's next turn, so a slow app never holds up the mouse
// (F7). A tap
// macOS disables for a slow answer or for user input is enabled again.
//
// Data: `held` is whether the button went down with Option-Command;
// `drag` is the window under it, its frame and the pointer when the drag
// began, filled once the AX lookup has run; `latest` is the newest
// pointer, so a backlog of drag events costs one write.

import AppKit
import ApplicationServices

/// A mouse event's fields, read in the tap callback so no CGEvent
/// crosses to the main actor.
struct Click: Sendable {
    let type: CGEventType
    let point: CGPoint
    let flags: CGEventFlags

    init(_ type: CGEventType, _ event: CGEvent) {
        self.init(type, at: event.location, flags: event.flags)
    }

    init(_ type: CGEventType, at point: CGPoint, flags: CGEventFlags) {
        self.type = type
        self.point = point
        self.flags = flags
    }
}

/// One drag, from the button going down to it coming up.
struct Drag {
    /// The strip's left edge, as the pointer measures it: moved when the
    /// screen edge carries the column, so the pointer keeps holding it.
    var origin: CGFloat?
    let resize: Bool
    let element: AXUIElement
    /// The tiled window's model ID; nil for any other window.
    let id: Int?
    let start: CGPoint
    let frame: CGRect
}

@MainActor
final class Dragging {
    private let tiler: Tiler
    private let windowAt: (CGPoint) -> AXUIElement?
    private(set) var held = false
    private(set) var drag: Drag?
    private var latest = CGPoint.zero
    /// While a column is held at a screen edge: which way it travels, and
    /// the timer that moves it a place at a time.
    private(set) var edge = 0
    private var edgeTimer: Timer?
    static let edgeZone: CGFloat = 40
    static let edgeInterval: TimeInterval = 0.3

    init(tiler: Tiler, windowAt: @escaping (CGPoint) -> AXUIElement? = AXWindows.window(at:)) {
        self.tiler = tiler
        self.windowAt = windowAt
    }

    /// One mouse event from the tap: true when it is Makiniri's, and so
    /// kept from the app under the pointer.
    func handle(_ click: Click) -> Bool {
        let point = click.point
        if click.type == .leftMouseDown {
            held = click.flags.contains([.maskAlternate, .maskCommand])
            let resize = click.flags.contains(.maskShift)
            if held { later { $0.begin(at: point, resize: resize) } }
            return held
        }
        guard held else { return false }
        latest = point
        let ending = click.type == .leftMouseUp
        held = !ending
        later { $0.follow(to: point, ending: ending) }
        return true
    }

    /// On the main run loop's next turn, in order: after the tap has
    /// answered.
    private func later(_ work: @escaping @MainActor (Dragging) -> Void) {
        RunLoop.main.perform { MainActor.assumeIsolated { work(self) } }
    }

    private func begin(at point: CGPoint, resize: Bool) {
        latest = point
        drag = nil
        guard let element = windowAt(point), let frame = AXWindows.frame(of: element) else { return }
        drag = Drag(origin: tiler.columnSpans().first?.minX, resize: resize, element: element,
                    id: tiler.id(of: element), start: point, frame: frame)
    }

    /// Apply the pointer's place; a point already overtaken is skipped,
    /// unless it ends the drag.
    private func follow(to point: CGPoint, ending: Bool) {
        defer { if ending { drag = nil; hold(0) } }
        guard let drag, ending || point == latest else { return }
        let delta = CGSize(width: point.x - drag.start.x, height: point.y - drag.start.y)
        switch (drag.resize, drag.id) {
        case (false, let id?):
            _ = drag.origin.map { tiler.reorder(id, toward: point.x - $0) }
            hold(Self.edge(of: point.x, in: tiler.screen(at: point)))
        case (true, let id?):
            _ = tiler.perform("width \(id) \(max(drag.frame.width + delta.width, 1))",
                              "height \(id) \(max(drag.frame.height + delta.height, 1))")
        case (false, nil):
            AXWindows.move(drag.element, to: CGPoint(x: drag.frame.minX + delta.width,
                                                     y: drag.frame.minY + delta.height))
        case (true, nil):
            AXWindows.resize(drag.element, to: CGSize(width: max(drag.frame.width + delta.width, 1),
                                                      height: max(drag.frame.height + delta.height, 1)))
        }
    }
}

extension Dragging {
    /// -1 within `edgeZone` of the area's left edge, 1 of its right, else 0.
    static func edge(of x: CGFloat, in area: CGRect) -> Int {
        (x > area.maxX - edgeZone ? 1 : 0) - (x < area.minX + edgeZone ? 1 : 0)
    }

    /// Start, turn or stop the column's travel along the strip.
    func hold(_ direction: Int) {
        guard direction != edge else { return }
        edge = direction
        edgeTimer?.invalidate()
        edgeTimer = nil
        guard direction != 0 else { return }
        travel()
        edgeTimer = Timer.scheduledTimer(withTimeInterval: Self.edgeInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.travel() }
        }
    }

    /// Move the held column a place toward the edge; the pointer then
    /// holds its middle, so the drag does not carry it back.
    private func travel() {
        if let id = drag?.id {
            _ = tiler.perform("focus \(id)", edge < 0 ? "move-left" : "move-right")
            drag?.origin = tiler.middle(of: id).map { latest.x - $0 }
        }
    }
}

/// The event tap for the left button: down, drag and up.
@MainActor
final class MouseTap {
    static let mask: CGEventMask = [CGEventType.leftMouseDown, .leftMouseDragged, .leftMouseUp]
        .reduce(0) { $0 | (1 << $1.rawValue) }
    /// The tap the callback serves; one per process.
    private(set) static var current: MouseTap?

    private let handler: (Click) -> Bool
    private let port: CFMachPort?
    private var source: CFRunLoopSource?
    private(set) var reenabled = 0

    /// Starts at once. `isActive` is false when macOS refused the tap.
    init(handler: @escaping (Click) -> Bool) {
        self.handler = handler
        port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                 eventsOfInterest: Self.mask, callback: Self.callback, userInfo: nil)
        source = port.flatMap { CFMachPortCreateRunLoopSource(nil, $0, 0) }
        source.map { CFRunLoopAddSource(CFRunLoopGetMain(), $0, .commonModes) }
        Self.current = self
    }

    var isActive: Bool { port.map { CGEvent.tapIsEnabled(tap: $0) } == true }

    func stop() {
        port.map { CGEvent.tapEnable(tap: $0, enable: false) }
        source.map { CFRunLoopRemoveSource(CFRunLoopGetMain(), $0, .commonModes) }
        source = nil
        if Self.current === self { Self.current = nil }
    }

    /// What the person sees when macOS refused the tap.
    static func warning(active: Bool) -> String {
        active ? "" : "warning: mouse move and resize need Accessibility for Makiniri\n"
    }

    func receive(_ click: Click) -> Bool {
        if click.type == .tapDisabledByTimeout || click.type == .tapDisabledByUserInput {
            port.map { CGEvent.tapEnable(tap: $0, enable: true) }
            reenabled += 1
            return false
        }
        return handler(click)
    }

    /// Runs on the main run loop, where the source is added.
    static let callback: CGEventTapCallBack = { _, type, event, _ in
        let click = Click(type, event)
        let consumed = MainActor.assumeIsolated { MouseTap.current?.receive(click) == true }
        return consumed ? nil : Unmanaged.passUnretained(event)
    }
}
