// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Makiniri's config file, `~/.config/makiniri/config.kdl`, in niri's
// own format. The layout model reads it (`makiniri-strip --config`, the
// one KDL reader, fuzzed there) and prints a line per setting; this
// turns those lines into values. What a niri config sets that Makiniri
// cannot is in `report`, line by line, never an error.
//
// Data: each setting the file names, nil where it names none, so the
// menu's choices stand for the rest; the rules by bundle ID; the
// report; and the error, when the file is not KDL.

import Foundation

/// How windows of one app open: niri's `window-rule`.
public struct WindowRule: Equatable, Sendable {
    /// `default-column-width`, as a share of the screen.
    public var width: Double?
    /// `open-floating true`.
    public var floating = false
    /// `open-maximized true`.
    public var maximized = false
    /// `open-on-workspace NAME`.
    public var workspace: String?

    public init(width: Double? = nil, floating: Bool = false, maximized: Bool = false, workspace: String? = nil) {
        self.width = width
        self.floating = floating
        self.maximized = maximized
        self.workspace = workspace
    }
}

/// A key chord and the command it runs: niri's `binds`.
public struct Bind: Equatable, Sendable {
    /// `Option+Command+H`.
    public var chord: String
    /// `focus-left`, or `workspace 2`.
    public var command: String
}

public struct ConfigFile: Equatable, Sendable {
    public var centring: Behaviour.Centring?
    public var centreSingle: Bool?
    public var focusFollowsMouse: Bool?
    public var warpPointer: Bool?
    public var gaps: Double?
    public var presets: [Double]?
    public var heights: [Double]?
    public var tabbed: Bool?
    public var backAndForth: Bool?
    /// niri's `animations`: false for `off`, and its `slowdown`.
    public var glide: Bool?
    public var slowdown: Double?
    public var defaultWidth: Double?
    /// By bundle ID; a later rule for an app adds to an earlier one.
    public var rules: [String: WindowRule] = [:]
    /// Named workspaces, in order.
    public var workspaces: [String] = []
    public var binds: [Bind] = []
    /// niri's `hot-corners`; empty for `off`.
    public var hotCorners: [Corner]?
    /// `LINE applied PATH` or `LINE ignored PATH: REASON`, per node.
    public var report: [String] = []
    /// Why the file could not be read, with its line.
    public var error: String?

    public init() {}

    /// `MAKINIRI_CONFIG`'s folder, else ~/.config/makiniri, as the width
    /// rules (`AppWidths`).
    public static func url(environment: [String: String] = ProcessInfo.processInfo.environment) -> URL {
        AppWidths.file(environment: environment).deletingLastPathComponent().appendingPathComponent("config.kdl")
    }

    /// The file at `url`, read by the layout model at `strip`; nil when
    /// there is no file.
    public static func read(_ url: URL, strip: URL) -> ConfigFile? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let process = Process()
        process.executableURL = strip
        process.arguments = ["--config", url.path]
        let out = Pipe()
        process.standardOutput = out
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return ConfigFile(error: "the layout model did not start") }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return parse(String(bytes: data, encoding: .utf8) ?? "")
    }

    init(error: String) {
        self.error = error
    }

    /// The model's lines: `set …`, `report …`, or `error …`.
    static func parse(_ text: String) -> ConfigFile {
        var config = ConfigFile()
        for line in text.split(separator: "\n").map(String.init) {
            let (kind, rest) = split(line)
            switch kind {
            case "set": config.set(rest)
            case "report": config.report.append(rest)
            default: config.error = rest
            }
        }
        return config
    }

    static func split(_ line: String) -> (String, String) {
        let parts = line.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        return (parts[0], parts.count > 1 ? parts[1] : "")
    }

    private mutating func set(_ setting: String) {
        let (name, value) = Self.split(setting)
        switch name {
        case "center-focused-column": centring = Behaviour.Centring(rawValue: value)
        case "always-center-single-column": centreSingle = value == "on"
        case "focus-follows-mouse": focusFollowsMouse = value == "on"
        case "warp-mouse-to-focus": warpPointer = value == "on"
        case "gaps": gaps = Double(value)
        case "preset-widths": presets = value.split(separator: " ").compactMap { Double($0) }
        case "preset-heights": heights = value.split(separator: " ").compactMap { Double($0) }
        case "default-width": defaultWidth = Double(value)
        default: add(name, value)
        }
    }

    /// The settings that name a workspace, a corner, a key or an app.
    private mutating func add(_ name: String, _ value: String) {
        switch name {
        case "default-column-display": tabbed = value == "tabbed"
        case "workspace-auto-back-and-forth": backAndForth = value == "on"
        case "animations": glide = false
        case "animations-slowdown": slowdown = Double(value)
        case "workspace": workspaces.append(value)
        case "hot-corners": hotCorners = value.split(separator: " ").compactMap { Corner(rawValue: String($0)) }
        case "bind":
            let (chord, command) = Self.split(value)
            binds.append(Bind(chord: chord, command: command))
        default: rule(value) // `rule`, the one setting left
        }
    }

    /// `APP width=0.5 floating=on maximized=on workspace=NAME`.
    private mutating func rule(_ words: String) {
        let (app, rest) = Self.split(words)
        var rule = rules[app] ?? WindowRule()
        for pair in rest.split(separator: " ") {
            let (key, value) = Self.split(pair.replacingOccurrences(of: "=", with: " "))
            switch key {
            case "width": rule.width = Double(value)
            case "floating": rule.floating = true
            case "maximized": rule.maximized = true
            default: rule.workspace = value // `workspace`, the one key left
            }
        }
        rules[app] = rule
    }

    /// Width rules in layers, each over the ones before it.
    public static func layered(_ layers: [String: Double]...) -> [String: Double] {
        var widths: [String: Double] = [:]
        for layer in layers {
            for (app, share) in layer { widths[app] = share }
        }
        return widths
    }

    /// The rules' widths, by bundle ID.
    public var widths: [String: Double] {
        rules.compactMapValues(\.width)
    }

    /// `behaviour` with what this file sets in place of the menu's choice.
    public func overlaid(on behaviour: Behaviour) -> Behaviour {
        var next = behaviour
        next.centring = centring ?? behaviour.centring
        next.centreSingle = centreSingle ?? behaviour.centreSingle
        next.focusFollowsMouse = focusFollowsMouse ?? behaviour.focusFollowsMouse
        next.warpPointer = warpPointer ?? behaviour.warpPointer
        next.gaps = gaps ?? behaviour.gaps
        next.presets = presets
        next.heights = heights
        next.tabbed = tabbed ?? false
        next.backAndForth = backAndForth ?? false
        next.slowdown = glide == false ? nil : slowdown ?? behaviour.slowdown
        next.defaultWidth = defaultWidth ?? behaviour.defaultWidth
        next.workspaces = workspaces
        next.rules = rules
        next.binds = binds
        next.hotCorners = hotCorners ?? behaviour.hotCorners
        return next
    }
}
