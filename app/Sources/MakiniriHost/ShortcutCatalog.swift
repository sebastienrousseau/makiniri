// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// How Settings' Shortcuts page groups and shows the actions: four groups,
// an icon for each action, and a line of explanation where the name alone
// does not say enough.

import Tiling

enum ShortcutGroup: String, CaseIterable {
    case move = "Move", workspaces = "Workspaces", size = "Size", windows = "Windows"

    /// The group's icon, an SF Symbol.
    var symbol: String {
        switch self {
        case .move: "arrow.left.and.right"
        case .workspaces: "square.stack.3d.up"
        case .size: "arrow.up.left.and.arrow.down.right"
        case .windows: "macwindow"
        }
    }

    /// The group's actions, in the key guide's order.
    var actions: [StripAction] {
        KeyGuide.order.filter { ShortcutCatalog.group($0) == self }
    }
}

enum ShortcutCatalog {
    /// An action's group.
    static func group(_ action: StripAction) -> ShortcutGroup {
        move.contains(action) ? .move : size.contains(action) ? .size
            : windows.contains(action) ? .windows : .workspaces
    }

    private static let move: [StripAction] = [
        .focusLeft, .focusRight, .focusUp, .focusDown, .moveLeft, .moveRight, .moveUp, .moveDown, .focusFirst,
        .focusLast, .moveFirst, .moveLast, .displayLeft, .displayRight, .toDisplayLeft, .toDisplayRight
    ]
    private static let size: [StripAction] = [
        .cycleWidth, .widthBack, .expandWidth, .fullWidth, .quarter, .half, .threeQuarters, .whole, .narrower,
        .wider, .cycleHeight, .resetHeights, .centerColumn, .centerVisible
    ]
    private static let windows: [StripAction] = [
        .stackLeft, .stackRight, .tabbed, .float, .floatFocus, .scratchpad, .undo, .keys, .quit
    ]

    /// The icon beside an action: by what it does, then its group's.
    static func symbol(_ action: StripAction) -> String {
        symbols[action] ?? group(action).symbol
    }

    private static let symbols: [StripAction: String] = [
        .focusLeft: "arrow.left", .focusRight: "arrow.right", .focusUp: "arrow.up", .focusDown: "arrow.down",
        .moveLeft: "arrow.left.square", .moveRight: "arrow.right.square", .moveUp: "arrow.up.square",
        .moveDown: "arrow.down.square", .focusFirst: "arrow.left.to.line", .focusLast: "arrow.right.to.line",
        .moveFirst: "arrow.left.to.line.square", .moveLast: "arrow.right.to.line.square",
        .displayLeft: "display", .displayRight: "display", .toDisplayLeft: "display.2", .toDisplayRight: "display.2",
        .workspaceUp: "chevron.up", .workspaceDown: "chevron.down", .workspacePrevious: "arrow.uturn.backward",
        .overview: "square.grid.2x2", .cycleWidth: "arrow.left.and.right",
        .fullWidth: "arrow.up.left.and.arrow.down.right",
        .centerColumn: "align.horizontal.center", .centerVisible: "align.horizontal.center",
        .cycleHeight: "arrow.up.and.down", .resetHeights: "equal", .stackLeft: "rectangle.stack",
        .stackRight: "rectangle.stack", .tabbed: "rectangle.topthird.inset.filled", .float: "macwindow.on.rectangle",
        .floatFocus: "macwindow.on.rectangle", .scratchpad: "tray", .undo: "arrow.uturn.backward.circle",
        .keys: "keyboard", .quit: "xmark.circle", .narrower: "minus", .wider: "plus"
    ]

    /// A line under the name, where the name alone does not say enough.
    static let details: [StripAction: String] = [
        .overview: "Shows the windows of every workspace; click one to go to it.",
        .stackLeft: "Puts the window in the column on its left, one above the other. Again takes it out.",
        .tabbed: "Shows the column's windows one at a time, full height, with tabs.",
        .float: "Takes the window out of the row, where it stays above, or puts it back.",
        .scratchpad: "Hides the window aside; the same keys bring it back.",
        .workspacePrevious: "Goes back to the workspace you were on before.",
        .quit: "Stops tiling and puts every window back where it was."
    ]
}
