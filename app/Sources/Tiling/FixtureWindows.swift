// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The fixture windows the preview arranges. Only fixtures: each pid comes
// from the fixture's own socket, so the preview cannot touch a real app's
// windows (F51).

import AppKit
import ApplicationServices
import FixtureKit

struct FixtureWindow {
    let name: FixtureName
    let pid: pid_t
    let element: AXUIElement
    let original: CGRect
}

enum FixtureWindows {
    /// Every running fixture with a window, in name order.
    static func find() -> [FixtureWindow] {
        FixtureName.allCases.compactMap { name in
            guard let reply = LineSocket.request("pid", to: name.socketPath), let pid = pid_t(reply),
                  let element = AXWindows.windows(of: pid).first, let frame = AXWindows.frame(of: element) else {
                return nil
            }
            return FixtureWindow(name: name, pid: pid, element: element, original: frame)
        }
    }
}
