// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// niri's behaviour options, chosen in the menu and remembered across
// launches: where the view goes when the focus moves
// (`center-focused-column`, `always-center-single-column`), and how the
// pointer and the focus follow each other (`focus-follows-mouse`,
// `warp-mouse-to-focus`).

import Foundation

/// How the view follows the focus.
public struct Behaviour: Equatable, Sendable {
    /// niri's `center-focused-column`.
    public enum Centring: String, CaseIterable, Sendable {
        /// Move the view the least distance (niri's default).
        case never
        /// Keep the focused column in the middle.
        case always
        /// Centre a column that cannot show beside the one focused before.
        case onOverflow = "on-overflow"
    }

    public var centring: Centring = .never
    /// niri's `always-center-single-column`.
    public var centreSingle = false
    /// niri's `focus-follows-mouse`.
    public var focusFollowsMouse = false
    /// niri's `warp-mouse-to-focus`.
    public var warpPointer = false

    public init(centring: Centring = .never, centreSingle: Bool = false,
                focusFollowsMouse: Bool = false, warpPointer: Bool = false) {
        self.centring = centring
        self.centreSingle = centreSingle
        self.focusFollowsMouse = focusFollowsMouse
        self.warpPointer = warpPointer
    }

    /// The model's commands that set these options.
    var commands: [String] {
        ["center-focused-column \(centring.rawValue)",
         "always-center-single-column \(centreSingle ? "on" : "off")"]
    }

    static let centringKey = "centerFocusedColumn"
    static let singleKey = "alwaysCenterSingleColumn"
    static let followsKey = "focusFollowsMouse"
    static let warpKey = "warpMouseToFocus"

    /// The options kept in `defaults`; niri's defaults where none are.
    public static func read(_ defaults: UserDefaults) -> Behaviour {
        let centring = defaults.string(forKey: centringKey).flatMap(Centring.init(rawValue:)) ?? .never
        return Behaviour(centring: centring, centreSingle: defaults.bool(forKey: singleKey),
                         focusFollowsMouse: defaults.bool(forKey: followsKey),
                         warpPointer: defaults.bool(forKey: warpKey))
    }

    /// Keep these options in `defaults`.
    public func write(_ defaults: UserDefaults) {
        defaults.set(centring.rawValue, forKey: Self.centringKey)
        defaults.set(centreSingle, forKey: Self.singleKey)
        defaults.set(focusFollowsMouse, forKey: Self.followsKey)
        defaults.set(warpPointer, forKey: Self.warpKey)
    }
}
