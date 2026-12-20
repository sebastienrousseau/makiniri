// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// niri's behaviour options, chosen in the menu and remembered across
// launches: where the view goes when the focus moves
// (`center-focused-column`, `always-center-single-column`), and how the
// pointer and the focus follow each other (`focus-follows-mouse`,
// `warp-mouse-to-focus`). The config file sets those too, and the
// gaps, the width presets and the default width, which only it sets.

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
    /// niri's `gaps`, in points.
    public var gaps = Behaviour.defaultGaps
    /// niri's `preset-column-widths`; nil for niri's own.
    public var presets: [Double]?
    /// niri's `preset-window-heights`; nil for niri's own.
    public var heights: [Double]?
    /// niri's `default-column-display tabbed`.
    public var tabbed = false
    /// niri's `workspace-auto-back-and-forth`.
    public var backAndForth = false
    /// niri's `animations`: the glide's slowdown, nil for `off`.
    public var slowdown: Double? = 1
    /// niri's `default-column-width`, for apps with no rule; nil for half.
    public var defaultWidth: Double?
    /// niri's named workspaces, top to bottom on the first display.
    public var workspaces: [String] = []
    /// niri's `window-rule` open options, by bundle ID.
    public var rules: [String: WindowRule] = [:]
    /// niri's `binds`, beside Makiniri's own keys.
    public var binds: [Bind] = []
    /// niri's `hot-corners`; top-left, as niri's default.
    public var hotCorners: [Corner] = [.topLeft]

    /// niri's default gap.
    public static let defaultGaps = 12.0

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
         "always-center-single-column \(centreSingle ? "on" : "off")",
         (["preset-widths"] + (presets ?? []).map { "\($0)" }).joined(separator: " "),
         (["preset-heights"] + (heights ?? []).map { "\($0)" }).joined(separator: " "),
         "default-column-display \(tabbed ? "tabbed" : "normal")",
         "workspace-auto-back-and-forth \(backAndForth ? "on" : "off")",
         (["workspace-names"] + workspaces).joined(separator: " ")]
    }

    /// What runs as each app's new window opens, focused: niri's
    /// `open-maximized` and `open-on-workspace`, the latter only for a
    /// workspace named (the model refuses any other, and a refusal would
    /// stop the refresh).
    var opening: [String: [String]] {
        rules.mapValues { rule in
            let workspace = rule.workspace.flatMap { workspaces.contains($0) ? "move-to-workspace \($0)" : nil }
            return (rule.maximized ? ["toggle-full-width"] : []) + [workspace].compactMap(\.self)
        }.filter { !$0.value.isEmpty }
    }

    static let centringKey = "centerFocusedColumn"
    static let singleKey = "alwaysCenterSingleColumn"
    static let followsKey = "focusFollowsMouse"
    static let warpKey = "warpMouseToFocus"
    static let gapsKey = "gaps"
    static let widthKey = "defaultColumnWidth"
    static let animateKey = "animations"
    static let cornerKey = "hotCorner"

    /// The options kept in `defaults`; niri's defaults where none are.
    public static func read(_ defaults: UserDefaults) -> Behaviour {
        let centring = defaults.string(forKey: centringKey).flatMap(Centring.init(rawValue:)) ?? .never
        var behaviour = Behaviour(centring: centring, centreSingle: defaults.bool(forKey: singleKey),
                                  focusFollowsMouse: defaults.bool(forKey: followsKey),
                                  warpPointer: defaults.bool(forKey: warpKey))
        behaviour.gaps = (defaults.object(forKey: gapsKey) as? Double).map { min(max($0, 0), 64) } ?? defaultGaps
        behaviour.defaultWidth = (defaults.object(forKey: widthKey) as? Double).flatMap { $0 > 0 && $0 <= 1 ? $0 : nil }
        behaviour.slowdown = defaults.object(forKey: animateKey) as? Bool == false ? nil : 1
        let corner = defaults.string(forKey: cornerKey) ?? Corner.topLeft.rawValue
        behaviour.hotCorners = [Corner(rawValue: corner)].compactMap(\.self)
        return behaviour
    }

    /// Keep these options in `defaults`.
    public func write(_ defaults: UserDefaults) {
        defaults.set(centring.rawValue, forKey: Self.centringKey)
        defaults.set(centreSingle, forKey: Self.singleKey)
        defaults.set(focusFollowsMouse, forKey: Self.followsKey)
        defaults.set(warpPointer, forKey: Self.warpKey)
        defaults.set(gaps, forKey: Self.gapsKey)
        defaults.set(defaultWidth ?? 0, forKey: Self.widthKey)
        defaults.set(slowdown != nil, forKey: Self.animateKey)
        defaults.set(hotCorners.first?.rawValue ?? "off", forKey: Self.cornerKey)
    }
}

extension TileSession {
    /// Follow `behaviour` from now on: the model's options, the pointer's,
    /// the default width, and the gaps (the displays laid out again when
    /// they change).
    func adopt(_ behaviour: Behaviour) {
        _ = tiler.run(behaviour.commands)
        pointer.follows = behaviour.focusFollowsMouse
        pointer.warps = behaviour.warpPointer
        tiler.defaultShare = behaviour.defaultWidth
        tiler.opening = behaviour.opening
        tiler.slowdown = behaviour.slowdown
        pointer.corners = behaviour.hotCorners
        pointer.onCorner = { [weak self] in self?.onOverview() }
        Hotkeys.bind(behaviour.binds) { [weak self] command in _ = self?.answer("action \(command)") }
        _ = tiler.floatApps(Set(behaviour.rules.filter(\.value.floating).keys), ruled: true)
        if tiler.gap != behaviour.gaps {
            tiler.gap = behaviour.gaps
            _ = tiler.rearrange(tiler.areas)
        }
    }
}
