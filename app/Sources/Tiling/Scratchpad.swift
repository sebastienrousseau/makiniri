// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The scratchpad, as DMS and i3 keep one: a window put out of the strip
// and out of sight, brought up floating in the middle of the first
// display and focused when asked for, and put away again. One window at
// a time. Stop Tiling and Release All Windows put it back where it was
// before it went to the scratchpad.
//
// Data: the scratchpad window, its app, where it was before, and whether
// it shows; its frame is read from the window each time, as the person
// may have resized it while it showed.

import ApplicationServices

/// The scratchpad's window.
struct ScratchWindow {
    let element: AXUIElement
    let pid: pid_t
    /// Where it was before the scratchpad: where Stop Tiling puts it.
    let original: CGRect
    var shown: Bool
}

extension Tiler {
    /// Send the focused window to the scratchpad, out of the strip and
    /// out of sight; with a window there already, bring it up or put it
    /// away. A scratchpad window that has closed is forgotten first.
    func toggleScratchpad() {
        if let scratch, let frame = AXWindows.frame(of: scratch.element) {
            return scratch.shown ? hide(scratch, size: frame.size) : show(scratch, size: frame.size)
        }
        scratch = nil
        guard let element = focused(), let frame = AXWindows.frame(of: element) else { return }
        let held = id(of: element).flatMap { tiled[$0] }
        if held != nil { _ = toggleFloat() } // out of the strip, back where it was first seen
        var pid: pid_t = 0
        _ = AXUIElementGetPid(element, &pid) // an element always knows its app
        let window = ScratchWindow(element: element, pid: pid, original: held?.original ?? frame, shown: false)
        scratch = window
        hide(window, size: window.original.size)
    }

    /// Put the scratchpad window back where it was before, and forget it.
    func putScratchBack() {
        if let scratch { _ = AXWindows.place(scratch.element, at: scratch.original) }
        scratch = nil
    }

    private func hide(_ window: ScratchWindow, size: CGSize) {
        let origin = Self.corner(for: size, on: area, among: displays)
        executor.submit(AXJob(pid: window.pid, element: window.element, work: .move(origin), lane: .urgent))
        scratch?.shown = false
    }

    private func show(_ window: ScratchWindow, size: CGSize) {
        let middle = CGRect(x: area.midX - size.width / 2, y: area.midY - size.height / 2,
                            width: size.width, height: size.height)
        FrontApp.note(window.pid)
        raising = window.element
        executor.submit(AXJob(pid: window.pid, element: window.element, work: .place(middle), lane: .urgent))
        executor.submit(AXJob(pid: window.pid, element: window.element, work: .raise, lane: .urgent))
        scratch?.shown = true
    }
}
